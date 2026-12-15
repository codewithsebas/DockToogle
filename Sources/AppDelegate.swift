import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let toggler = DockToggler()
    private let statusWindow = StatusWindow()
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Dos copias interceptarían los mismos clics del Dock y se pisarían: la nueva le cede el paso a la que ya corre.
        if let running = otherInstance() {
            Accessibility.activate(running)
            NSApp.terminate(nil)
            return
        }
        NSApp.mainMenu = mainMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: "DockToggle")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appTerminated),
            name: NSWorkspace.didTerminateApplicationNotification, object: nil)

        Accessibility.configure()
        handleTerminationSignal()
        startToggler()
        // Al iniciar sesión arranca en silencio, salvo que falte el permiso.
        if !launchedAtLogin || !Accessibility.isTrusted { showStatus() }
    }

    /// Otra copia de DockToggle ya abierta. DOCKTOGGLE_ALLOW_SECOND=1 la permite (solo para probar una versión nueva).
    private func otherInstance() -> NSRunningApplication? {
        guard ProcessInfo.processInfo.environment["DOCKTOGGLE_ALLOW_SECOND"] == nil,
              let id = Bundle.main.bundleIdentifier else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).first { $0 != .current }
    }

    /// Sin el permiso de Accesibilidad no se pueden interceptar los clics: se reintenta hasta tenerlo.
    private func startToggler() {
        guard !toggler.start() else { return }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            if self?.toggler.start() != false { timer.invalidate() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        toggler.stop()
    }

    /// `pkill` (como hace install.sh) no pasa por applicationWillTerminate: se atiende la señal aquí.
    private var terminationSignal: DispatchSourceSignal?
    private func handleTerminationSignal() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        terminationSignal = source
    }

    /// Abrir la app cuando ya está corriendo.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showStatus()
        return false
    }

    private var launchedAtLogin: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == AEEventID(kAEOpenApplication)
            && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
                == OSType(keyAELaunchedAsLogInItem)
    }

    @objc private func showStatus() {
        statusWindow.show { [weak self] in self?.openPermission() }
    }

    @objc private func appTerminated(_ notification: Notification) {
        if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
            toggler.forget(app)
        }
    }

    /// Menú de la app cuando está al frente.
    private func mainMenu() -> NSMenu {
        let appMenu = NSMenu()
        appMenu.addItem(item("Mostrar ventana", #selector(showStatus), key: "0"))
        appMenu.addItem(NSMenuItem(title: "Cerrar ventana", action: #selector(NSWindow.performClose), keyEquivalent: "w"))
        appMenu.addItem(NSMenuItem(title: "Ocultar DockToggle", action: #selector(NSApplication.hide), keyEquivalent: "h"))
        appMenu.addItem(.separator())
        appMenu.addItem(item("Salir de DockToggle", #selector(quit), key: "q"))
        let root = NSMenuItem()
        root.submenu = appMenu
        let menu = NSMenu()
        menu.addItem(root)
        return menu
    }

    // MARK: - Menú (se arma cada vez que se abre)

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !Accessibility.isTrusted {
            menu.addItem(item("⚠️ Falta el permiso de Accesibilidad…", #selector(openPermission)))
            menu.addItem(.separator())
        }
        menu.addItem(item("Activado", #selector(toggleEnabled), checked: Preferences.enabled))
        menu.addItem(.separator())
        menu.addItem(item("Ocultar ventanas", #selector(useHide), checked: Preferences.action == .hide))
        menu.addItem(item("Minimizar ventanas", #selector(useMinimize), checked: Preferences.action == .minimize))
        menu.addItem(.separator())

        let excluded = NSMenuItem(title: "Excluir apps", action: nil, keyEquivalent: "")
        excluded.submenu = excludedMenu()
        menu.addItem(excluded)
        menu.addItem(item("Abrir al iniciar sesión", #selector(toggleLogin),
                          checked: LoginItem.isEnabled))
        menu.addItem(item("Mostrar ventana…", #selector(showStatus)))
        menu.addItem(.separator())
        menu.addItem(item("Salir de DockToggle", #selector(quit), key: "q"))
    }

    private func excludedMenu() -> NSMenu {
        let menu = NSMenu()
        let workspace = NSWorkspace.shared
        let running = workspace.runningApplications
            .filter { $0.activationPolicy == .regular && $0 != .current }
            .compactMap(\.bundleIdentifier)
        // Las excluidas aparecen aunque estén cerradas, para poder quitarlas.
        let entries = Set(running).union(Preferences.excluded).map { id -> (id: String, name: String, icon: NSImage?) in
            guard let url = workspace.urlForApplication(withBundleIdentifier: id) else { return (id, id, nil) }
            let name = FileManager.default.displayName(atPath: url.path)
            return (id, name, workspace.icon(forFile: url.path))
        }
        for entry in entries.sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) {
            let row = item(entry.name, #selector(toggleExcluded), checked: Preferences.excluded.contains(entry.id))
            row.representedObject = entry.id
            entry.icon?.size = NSSize(width: 16, height: 16)
            row.image = entry.icon
            menu.addItem(row)
        }
        return menu
    }

    private func item(_ title: String, _ action: Selector, checked: Bool = false, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.state = checked ? .on : .off
        return item
    }

    // MARK: - Acciones

    @objc private func openPermission() {
        Accessibility.requestPermission()
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
    }

    @objc private func toggleEnabled() { Preferences.enabled.toggle() }
    @objc private func useHide() { Preferences.action = .hide }
    @objc private func useMinimize() { Preferences.action = .minimize }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func toggleExcluded(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        Preferences.excluded.formSymmetricDifference([id])
    }

    @objc private func toggleLogin() { LoginItem.setEnabled(!LoginItem.isEnabled) }
}
