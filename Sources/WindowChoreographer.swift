import AppKit

/// Ordena las animaciones para que solo se vea la ventana del frente.
///
/// Cerrar (Minimizar): las demás ventanas que la del frente tapa se apartan a una esquina fuera de la
/// pantalla, la del frente va al ícono, la app se oculta y las apartadas vuelven a su sitio sin verse.
/// Abrir: la del frente sale del ícono con la app todavía oculta; al terminar, la app se muestra
/// y las demás aparecen detrás, sin minimizar, para poder alternar entre ellas (⌥S / ⌘`).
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
    /// Ventanas apartadas ahora mismo y su posición original, para devolverlas pase lo que pase.
    private var parked: [pid_t: [(window: AXUIElement, origin: CGPoint)]] = [:]
    private var busy: Set<pid_t> = []

    private let pollInterval: TimeInterval = 0.02
    private let maxWait: TimeInterval = 2.5
    /// Si en este tiempo la ventana sigue diciendo que no está minimizada, la app no la va a minimizar.
    private let minimizeStartLimit: TimeInterval = 0.5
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

    /// Devuelve a su sitio las ventanas apartadas (al salir de DockToggle a mitad de una animación).
    func restoreParkedWindows() {
        let all = lock.withLock { () -> [(window: AXUIElement, origin: CGPoint)] in
            defer { parked.removeAll() }
            return parked.values.flatMap { $0 }
        }
        debugLog("saliendo: \(all.count) ventana(s) apartada(s) vuelven a su sitio")
        all.forEach { Accessibility.setPosition($0.origin, of: $0.window) }
    }

    func close(_ app: NSRunningApplication, windows: [AXUIElement], action: ToggleAction) {
        let name = app.localizedName ?? "?"
        guard action == .minimize else {
            app.hide()
            return
        }
        guard let front = Accessibility.frontWindow(of: app, among: windows),
              Accessibility.canMinimize(front),
              Accessibility.isFullScreen(front) != true else {
            // Ventanas que no se pueden minimizar (la bienvenida de Xcode) o a pantalla completa:
            // se oculta la app entera.
            debugLog("cerrar \(name): la ventana no se puede minimizar, se oculta la app")
            app.hide()
            return
        }
        let pid = app.processIdentifier
        let others = windows.filter { $0 != front }
        let frame = Accessibility.frame(of: front)
        let record = ClosedWindow(element: front, windowID: frame.flatMap { WindowServer.frontWindowID(of: pid, matching: $0) },
                                  frame: frame)
        lock.withLock {
            closed[pid, default: []].removeAll { $0.element == front }
            closed[pid, default: []].append(record)
            busy.insert(pid)
        }
        debugLog("cerrar \(name): \(others.count) ventana(s) detrás")

        queue.async { [self] in
            saveFingerprints(of: app)
            let frontFrame = frame
            let toPark: [(window: AXUIElement, origin: CGPoint)] = others.compactMap { window in
                guard let frontFrame, let frame = Accessibility.frame(of: window),
                      DockGeometry.isCovered(frame, by: frontFrame) else { return nil }
                return (window, frame.origin)
            }
            if let frontFrame, !toPark.isEmpty {
                lock.withLock { parked[pid] = toPark }
                let spot = DockGeometry.parkingSpot(for: frontFrame, screens: Accessibility.displayBounds())
                toPark.forEach { Accessibility.setPosition(spot, of: $0.window) }
            }
            let result = Accessibility.setMinimized(true, front)
            debugLog("minimizar → \(result.rawValue), \(toPark.count) apartada(s)")

            // Mientras anima, la app no responde (nil). Si sigue diciendo que no, no se va a minimizar.
            wait(until: { Accessibility.isMinimized(front) != false }, limit: minimizeStartLimit) { [self] in
                let minimizing = Accessibility.isMinimized(front) != false
                if !minimizing {
                    debugLog("no se minimizó: se oculta la app")
                    unrecord(front, of: app)
                }
                wait(until: { !minimizing || Accessibility.isMinimized(front) == true }) { [self] in
                    // Hay que ocultar la app si quedan ventanas suyas a la vista o apartadas.
                    guard !minimizing || !others.isEmpty else { return finish(pid) }
                    app.hide()
                    wait(until: { app.isHidden }) { [self] in
                        returnParked(pid)
                        finish(pid)
                    }
                }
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

    private func returnParked(_ pid: pid_t) {
        let windows = lock.withLock { parked.removeValue(forKey: pid) ?? [] }
        windows.forEach { Accessibility.setPosition($0.origin, of: $0.window) }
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
