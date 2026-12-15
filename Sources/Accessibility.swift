import AppKit
import ApplicationServices

/// Lectura del Dock y de las ventanas mediante la API de Accesibilidad.
enum Accessibility {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Muestra el aviso del sistema que lleva a Ajustes → Accesibilidad.
    static func requestPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// Evita quedarnos esperando a una app que no responde.
    static func configure() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.3)
    }

    static func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }

    /// App abierta cuyo ícono del Dock está en ese punto (origen arriba a la izquierda).
    static func dockApp(at point: CGPoint) -> NSRunningApplication? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
        let dockElement = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(dockElement, 0.1)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(dockElement, Float(point.x), Float(point.y), &hit) == .success,
              let hit,
              attribute(hit, kAXSubroleAttribute) as String? == "AXApplicationDockItem",
              let url: URL = attribute(hit, kAXURLAttribute) else { return nil }
        let path = url.resolvingSymlinksInPath().path
        let running = NSWorkspace.shared.runningApplications
        if let app = running.first(where: { $0.bundleURL?.resolvingSymlinksInPath().path == path }) { return app }
        // Las apps de iPhone y iPad corren desde otra ruta: se comparan por identificador.
        guard let id = Bundle(url: url)?.bundleIdentifier else { return nil }
        return running.first { $0.bundleIdentifier == id && $0.activationPolicy == .regular }
    }

    /// Ventanas de la app, minimizadas o no (sin contar, por ejemplo, el escritorio de Finder).
    static func windows(of app: NSRunningApplication) -> [AXUIElement] {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.15)
        let windows: [AXUIElement] = attribute(element, kAXWindowsAttribute) ?? []
        return windows.filter { attribute($0, kAXRoleAttribute) as String? == kAXWindowRole }
    }

    /// Ventanas de la app que no están minimizadas.
    static func openWindows(of app: NSRunningApplication) -> [AXUIElement] {
        windows(of: app).filter { isMinimized($0) == false }
    }

    static func isFullScreen(_ window: AXUIElement) -> Bool? {
        attribute(window, "AXFullScreen")
    }

    static func fingerprint(of window: AXUIElement) -> WindowFingerprint? {
        frame(of: window).map { WindowFingerprint(frame: $0, title: attribute(window, kAXTitleAttribute)) }
    }

    /// Algunas ventanas no se pueden minimizar (por ejemplo, la de bienvenida de Xcode).
    static func canMinimize(_ window: AXUIElement) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(window, kAXMinimizedAttribute as CFString, &settable) == .success
            && settable.boolValue
    }

    /// Para apps que no informan sus ventanas por Accesibilidad (las de iPhone y iPad):
    /// ¿tiene alguna ventana normal en pantalla?
    static func hasVisibleWindows(_ app: NSRunningApplication) -> Bool {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else { return false }
        return list.contains { info in
            guard info[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier,
                  info[kCGWindowLayer as String] as? Int == 0,
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return (bounds["Width"] ?? 0) > 100 && (bounds["Height"] ?? 0) > 100
        }
    }

    /// nil si la app no responde o el elemento no se puede minimizar.
    static func isMinimized(_ window: AXUIElement) -> Bool? {
        // Mientras la app anima no responde: mejor no esperarla.
        AXUIElementSetMessagingTimeout(window, 0.1)
        return attribute(window, kAXMinimizedAttribute)
    }

    static func position(of window: AXUIElement) -> CGPoint? {
        guard let value: AXValue = attribute(window, kAXPositionAttribute) else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value, .cgPoint, &point) ? point : nil
    }

    static func frame(of window: AXUIElement) -> CGRect? {
        guard let origin = position(of: window), let value: AXValue = attribute(window, kAXSizeAttribute) else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value, .cgSize, &size) ? CGRect(origin: origin, size: size) : nil
    }

    static func setPosition(_ point: CGPoint, of window: AXUIElement) {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return }
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    }

    /// Pantallas en coordenadas globales con origen arriba a la izquierda, como las de Accesibilidad.
    static func displayBounds() -> [CGRect] {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        return ids.prefix(Int(count)).map(CGDisplayBounds)
    }

    /// Ventana con el foco; si la app no lo dice, la primera de la lista, que es la de más arriba.
    static func frontWindow(of app: NSRunningApplication, among windows: [AXUIElement]) -> AXUIElement? {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        if let focused: AXUIElement = attribute(element, kAXFocusedWindowAttribute),
           windows.contains(focused) { return focused }
        return windows.first
    }

    /// Pone la app al frente. Desde macOS 14, `NSRunningApplication.activate()` se ignora si
    /// quien lo pide no es la app activa (como DockToggle, que trabaja en segundo plano).
    static func activate(_ app: NSRunningApplication) {
        if app.isHidden { app.unhide() }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        if AXUIElementSetAttributeValue(element, kAXFrontmostAttribute as CFString, kCFBooleanTrue) != .success {
            app.activate()
        }
    }

    /// La pone delante de las demás ventanas de su app.
    static func raise(_ window: AXUIElement) {
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
    }

    @discardableResult
    static func setMinimized(_ minimized: Bool, _ window: AXUIElement) -> AXError {
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, minimized as CFBoolean)
    }
}
