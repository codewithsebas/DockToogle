import AppKit

/// Cierra y abre las ventanas de una app.
///
/// Cerrar (Minimizar): todas las ventanas de la app van al ícono, empezando por la que estás usando.
/// Las que no se pueden minimizar se ocultan con la app, para que no quede ninguna a la vista.
/// Abrir: vuelven todas; la que estabas usando sale la última y queda delante. Ninguna queda
/// minimizada, así que se puede seguir alternando entre ellas (⌥S / ⌘`).
final class WindowChoreographer {
    private let queue = DispatchQueue(label: "DockToggle.choreographer", qos: .userInteractive)
    private let lock = NSLock()
    /// Una ventana que DockToggle minimizó. El número y el marco del servidor de ventanas permiten saber,
    /// sin preguntarle a la app, cuándo terminó de volver y si quedó delante.
    private struct ClosedWindow {
        let element: AXUIElement
        var windowID: CGWindowID?
        var frame: CGRect?
    }

    /// Ventanas que DockToggle minimizó, por app; la última es la más reciente.
    private var closed: [pid_t: [ClosedWindow]] = [:]
    private var busy: Set<pid_t> = []

    private let pollInterval: TimeInterval = 0.02
    private let maxWait: TimeInterval = 2.5
    /// Cuánto se vigila el orden tras mostrar la app (una app puede reordenar sus ventanas al activarse).
    private let orderWatch: TimeInterval = 0.3

    func isBusy(_ pid: pid_t) -> Bool {
        lock.withLock { busy.contains(pid) }
    }

    /// ¿Hay algo que DockToggle cerró y se puede volver a abrir? Si DockToggle se reinició, reconoce
    /// las ventanas por la huella guardada.
    func canRestore(_ app: NSRunningApplication, openWindows: [AXUIElement]) -> Bool {
        let pid = app.processIdentifier
        var windows = lock.withLock { closed[pid] ?? [] }
        if windows.isEmpty { windows = recoverFromStore(app).map { ClosedWindow(element: $0) } }
        // Las que ya no están minimizadas se restauraron por otro camino.
        windows = windows.filter { Accessibility.isMinimized($0.element) == true }
        lock.withLock { closed[pid] = windows.isEmpty ? nil : windows }
        if windows.isEmpty {
            if let id = app.bundleIdentifier { ClosedWindowStore.clear(id) }
            return false
        }
        return app.isHidden || openWindows.isEmpty
    }

    /// La app se cerró: sus ventanas ya no existen.
    func forget(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        lock.withLock {
            closed[pid] = nil
            busy.remove(pid)
        }
        if let id = app.bundleIdentifier { ClosedWindowStore.clear(id) }
    }


    func close(_ app: NSRunningApplication, windows: [AXUIElement], action: ToggleAction) {
        let name = app.localizedName ?? "?"
        guard action == .minimize else {
            app.hide()
            return
        }
        // A pantalla completa no se puede minimizar: se oculta la app entera.
        guard let front = Accessibility.frontWindow(of: app, among: windows),
              Accessibility.isFullScreen(front) != true else {
            debugLog("cerrar \(name): pantalla completa, se oculta la app")
            app.hide()
            return
        }
        // Todas las ventanas de la app, empezando por la que estás usando.
        let ordered = [front] + windows.filter { $0 != front }
        let minimizable = ordered.filter(Accessibility.canMinimize)
        guard !minimizable.isEmpty else {
            debugLog("cerrar \(name): ninguna ventana se puede minimizar, se oculta la app")
            app.hide()
            return
        }
        let pid = app.processIdentifier
        // Se guardan al revés: al abrir se restauran en este orden y la del frente sale la última, quedando delante.
        let records = minimizable.reversed().map { window -> ClosedWindow in
            guard window == front, let frame = Accessibility.frame(of: window) else { return ClosedWindow(element: window) }
            return ClosedWindow(element: window, windowID: WindowServer.frontWindowID(of: pid, matching: frame), frame: frame)
        }
        lock.withLock {
            closed[pid, default: []].removeAll { record in minimizable.contains(record.element) }
            closed[pid, default: []].append(contentsOf: records)
            busy.insert(pid)
        }
        debugLog("cerrar \(name): \(minimizable.count) de \(ordered.count) ventana(s) al ícono")

        queue.async { [self] in
            saveFingerprints(of: app)
            for window in minimizable {
                let result = Accessibility.setMinimized(true, window)
                debugLog("minimizar → \(result.rawValue)")
            }
            // La app las anima una tras otra: se da tiempo a cada una.
            let limit = maxWait * Double(minimizable.count)
            wait(until: { minimizable.allSatisfy { Accessibility.isMinimized($0) == true } }, limit: limit) { [self] in
                let failed = minimizable.filter { Accessibility.isMinimized($0) != true }
                failed.forEach { unrecord($0, of: app) }
                // Lo que no se pudo minimizar (sin botón de minimizar, o la app no respondió) se oculta con la app,
                // para que no quede ninguna ventana a la vista.
                let leftovers = ordered.count - minimizable.count + failed.count
                debugLog("cerradas \(minimizable.count - failed.count); quedaban \(leftovers) a la vista")
                if leftovers > 0 { app.hide() }
                finish(pid)
            }
        }
    }

    func restore(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        let windows: [ClosedWindow] = lock.withLock {
            guard let windows = closed.removeValue(forKey: pid), !windows.isEmpty else { return [] }
            busy.insert(pid)
            return windows
        }
        guard let front = windows.last else { return }
        if let id = app.bundleIdentifier { ClosedWindowStore.clear(id) }
        debugLog("abrir \(app.localizedName ?? "?"): \(windows.count) ventana(s)")

        queue.async { [self] in
            let frame = front.frame ?? Accessibility.frame(of: front.element)
            // Las más antiguas primero, para que la más reciente termine encima.
            for window in windows {
                let result = Accessibility.setMinimized(false, window.element)
                debugLog("restaurar → \(result.rawValue)")
            }
            // El final de la animación se lee en el servidor de ventanas: la app puede tardar en responder
            // por Accesibilidad mientras repinta, y esperarla dejaría la ventana quieta sin activar.
            let settled: () -> Bool = {
                if let id = front.windowID, let frame { return WindowServer.isSettled(id, of: pid, at: frame) }
                return Accessibility.isMinimized(front.element) == false
            }
            wait(until: settled) { [self] in
                // Antes de mostrar la app, la del frente pasa a ser su ventana principal: al activarse, la app
                // pone delante su ventana principal. Si se corrigiera después, la otra se vería un instante delante.
                Accessibility.raise(front.element)
                Accessibility.activate(app)
                keepInFront(front, of: app)
            }
        }
    }

    /// Comprueba en el servidor de ventanas que la del frente quede delante; solo si la app la tapó, la vuelve a subir.
    private func keepInFront(_ window: ClosedWindow, of app: NSRunningApplication, since start: Date = Date()) {
        let pid = app.processIdentifier
        guard let id = window.windowID else { return finish(pid) }
        if !WindowServer.isFront(id, of: pid), !WindowServer.onScreenWindows(of: pid).isEmpty {
            debugLog("otra ventana quedó delante: se vuelve a subir la del frente")
            Accessibility.raise(window.element)
        }
        guard Date().timeIntervalSince(start) < orderWatch else { return finish(pid) }
        queue.asyncAfter(deadline: .now() + pollInterval) { [self] in keepInFront(window, of: app, since: start) }
    }

    // MARK: - Detalles

    private func finish(_ pid: pid_t) {
        _ = lock.withLock { busy.remove(pid) }
    }


    private func unrecord(_ window: AXUIElement, of app: NSRunningApplication) {
        lock.withLock { closed[app.processIdentifier]?.removeAll { $0.element == window } }
        saveFingerprints(of: app)
    }

    private func saveFingerprints(of app: NSRunningApplication) {
        guard let id = app.bundleIdentifier else { return }
        let windows = lock.withLock { closed[app.processIdentifier] ?? [] }
        ClosedWindowStore.save(windows.compactMap { Accessibility.fingerprint(of: $0.element) }, for: id)
    }

    /// Tras un reinicio de DockToggle: busca entre las ventanas minimizadas las que coinciden con las huellas.
    private func recoverFromStore(_ app: NSRunningApplication) -> [AXUIElement] {
        guard let id = app.bundleIdentifier else { return [] }
        let prints = ClosedWindowStore.load(id)
        guard !prints.isEmpty else { return [] }
        let minimized = Accessibility.windows(of: app).filter { Accessibility.isMinimized($0) == true }
        let candidates = minimized.map { Accessibility.fingerprint(of: $0) ?? WindowFingerprint(frame: .null) }
        let found = WindowFingerprint.match(prints, in: candidates).compactMap { $0.map { minimized[$0] } }
        debugLog("recuperadas \(found.count) de \(prints.count) ventana(s) de \(app.localizedName ?? "?")")
        return found
    }

    /// Espera sin bloquear la cola: comprueba cada poco hasta que se cumpla o pase el tiempo máximo.
    private func wait(until condition: @escaping () -> Bool, limit: TimeInterval? = nil,
                      since start: Date = Date(), then next: @escaping () -> Void) {
        if condition() || Date().timeIntervalSince(start) > (limit ?? maxWait) { return next() }
        queue.asyncAfter(deadline: .now() + pollInterval) { [self] in
            wait(until: condition, limit: limit, since: start, then: next)
        }
    }
}
