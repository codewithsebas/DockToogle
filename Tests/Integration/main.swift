import AppKit

// Pruebas de integración: la lógica real de DockToggle (WindowChoreographer) contra ventanas reales.
// Necesita el permiso de Accesibilidad para quien lo ejecute. Uso: Tests/Integration/run.sh <app de prueba>
let testApp = CommandLine.arguments[1]
Accessibility.configure()
var failures = 0, total = 0

func check(_ condition: Bool, _ name: String) {
    total += 1
    if condition { print("  ✓ \(name)") } else { failures += 1; print("  ✗ \(name)") }
}

/// Espera sin bloquear (la lógica usa su propia cola) hasta que se cumpla o pase el tiempo.
@discardableResult
func waitFor(_ seconds: Double = 4, _ condition: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        if condition() { return true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    return condition()
}

func launch(_ mode: String) -> NSRunningApplication {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: testApp)
    process.arguments = [mode]
    try! process.run()
    var app: NSRunningApplication?
    waitFor(5) {
        app = NSRunningApplication(processIdentifier: process.processIdentifier)
        return app.map { $0.bundleIdentifier != nil && Accessibility.windows(of: $0).count == (["una", "fija"].contains(mode) ? 1 : 2) } ?? false
    }
    waitFor(1) { app?.isActive == true }
    return app!
}

func window(_ title: String, of app: NSRunningApplication) -> AXUIElement? {
    Accessibility.windows(of: app).first { Accessibility.attribute($0, kAXTitleAttribute) as String? == title }
}

func zOrder(of app: NSRunningApplication) -> [String] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.filter { $0[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier && $0[kCGWindowLayer as String] as? Int == 0 }
        .compactMap { $0[kCGWindowName as String] as? String }
}

func close(_ choreographer: WindowChoreographer, _ app: NSRunningApplication) {
    choreographer.close(app, windows: Accessibility.openWindows(of: app), action: .minimize)
    waitFor { !choreographer.isBusy(app.processIdentifier) }
}

func restore(_ choreographer: WindowChoreographer, _ app: NSRunningApplication) {
    choreographer.restore(app)
    waitFor { !choreographer.isBusy(app.processIdentifier) }
}

func checkOpen(_ app: NSRunningApplication, _ front: AXUIElement, _ back: AXUIElement?) {
    // macOS informa el cambio de «oculta» con unos milisegundos de retraso.
    waitFor(1) { !app.isHidden }
    check(!app.isHidden, "la app se ve")
    check(Accessibility.isMinimized(front) == false, "«FRENTE» abierta")
    if let back { check(Accessibility.isMinimized(back) == false, "«ATRÁS» abierta, sin minimizar") }
    let order = zOrder(of: app)
    check(order.first == "FRENTE", "«FRENTE» queda delante (orden: \(order.joined(separator: " > ")))")
    waitFor(1) { app.isActive }
    check(app.isActive, "la app queda activa")
}

func scenario(_ name: String, mode: String, _ body: (NSRunningApplication) -> Void) {
    print("\n\(name)")
    let app = launch(mode)
    body(app)
    app.terminate()
    waitFor(3) { app.isTerminated }
    if let id = app.bundleIdentifier { ClosedWindowStore.clear(id) }
}

scenario("1. Dos ventanas tapadas: cerrar y abrir", mode: "tapadas") { app in
    let ch = WindowChoreographer()
    let front = window("FRENTE", of: app)!, back = window("ATRÁS", of: app)!
    let backOrigin = Accessibility.position(of: back)
    ch.close(app, windows: Accessibility.openWindows(of: app), action: .minimize)
    waitFor(0.5) { (Accessibility.position(of: back)?.x ?? 0) > 1000 }
    let screens = Accessibility.displayBounds()
    check(screens.allSatisfy { !$0.insetBy(dx: 50, dy: 120).contains(Accessibility.position(of: back) ?? .zero) },
          "«ATRÁS» se aparta mientras «FRENTE» se minimiza")
    waitFor { !ch.isBusy(app.processIdentifier) }
    check(Accessibility.isMinimized(front) == true, "«FRENTE» minimizada")
    check(app.isHidden, "la app queda oculta")
    check(Accessibility.isMinimized(back) == false, "«ATRÁS» no se minimiza (sigue disponible para ⌥S)")
    check(Accessibility.position(of: back) == backOrigin, "«ATRÁS» vuelve a su sitio")
    check(ch.canRestore(app, openWindows: Accessibility.openWindows(of: app)), "el siguiente clic abre")
    restore(ch, app)
    checkOpen(app, front, back)
}

scenario("2. Reinicio de DockToggle entre cerrar y abrir", mode: "tapadas") { app in
    let front = window("FRENTE", of: app)!, back = window("ATRÁS", of: app)!
    close(WindowChoreographer(), app)
    let afterRestart = WindowChoreographer()
    check(afterRestart.canRestore(app, openWindows: Accessibility.openWindows(of: app)),
          "tras el reinicio reconoce la ventana minimizada")
    restore(afterRestart, app)
    checkOpen(app, front, back)
}

scenario("3. Cerrar dos veces sin abrir entremedio (⌘Tab)", mode: "tapadas") { app in
    let ch = WindowChoreographer()
    let front = window("FRENTE", of: app)!, back = window("ATRÁS", of: app)!
    close(ch, app)
    app.unhide()
    Accessibility.activate(app)
    waitFor { app.isActive && !app.isHidden }
    check(ch.canRestore(app, openWindows: Accessibility.openWindows(of: app)) == false,
          "con otra ventana a la vista, el clic vuelve a cerrar")
    close(ch, app)
    check(Accessibility.isMinimized(back) == true && Accessibility.isMinimized(front) == true, "las dos minimizadas")
    restore(ch, app)
    check(Accessibility.isMinimized(front) == false && Accessibility.isMinimized(back) == false,
          "abrir trae las dos (antes una se quedaba minimizada)")
}

scenario("4. Ventana de atrás a la vista: no salta a la esquina", mode: "desplazadas") { app in
    let ch = WindowChoreographer()
    let front = window("FRENTE", of: app)!, back = window("ATRÁS", of: app)!
    let backOrigin = Accessibility.position(of: back)
    ch.close(app, windows: Accessibility.openWindows(of: app), action: .minimize)
    var moved = false
    let end = Date().addingTimeInterval(0.6)
    while Date() < end {
        // Mientras anima, la app no responde y la posición no se puede leer (nil): eso no es moverse.
        if let position = Accessibility.position(of: back), position != backOrigin { moved = true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }
    check(!moved, "«ATRÁS» no se mueve")
    waitFor { !ch.isBusy(app.processIdentifier) }
    check(app.isHidden, "la app queda oculta al terminar")
    restore(ch, app)
    checkOpen(app, front, back)
}

scenario("5. Una sola ventana", mode: "una") { app in
    let ch = WindowChoreographer()
    let front = window("FRENTE", of: app)!
    close(ch, app)
    check(Accessibility.isMinimized(front) == true, "minimizada")
    check(!app.isHidden, "la app no se oculta (no hace falta)")
    check(ch.canRestore(app, openWindows: Accessibility.openWindows(of: app)), "el siguiente clic abre")
    restore(ch, app)
    check(Accessibility.isMinimized(front) == false, "vuelve")
}

scenario("6. Ventana sin botón de minimizar", mode: "fija") { app in
    let ch = WindowChoreographer()
    let front = window("FRENTE", of: app)!
    ch.close(app, windows: Accessibility.openWindows(of: app), action: .minimize)
    waitFor(2) { app.isHidden }
    check(app.isHidden, "se oculta la app entera")
    check(Accessibility.isMinimized(front) == false, "la ventana no se minimiza")
    check(!ch.canRestore(app, openWindows: Accessibility.openWindows(of: app)), "abrir lo hace el Dock (mostrar la app)")
}

scenario("7. Salir de DockToggle a mitad de la animación", mode: "tapadas") { app in
    let ch = WindowChoreographer()
    let back = window("ATRÁS", of: app)!
    let backOrigin = Accessibility.position(of: back)
    ch.close(app, windows: Accessibility.openWindows(of: app), action: .minimize)
    waitFor(0.5) { Accessibility.position(of: back) != backOrigin }
    ch.restoreParkedWindows()
    check(Accessibility.position(of: back) == backOrigin, "«ATRÁS» vuelve a su sitio al salir")
    waitFor { !ch.isBusy(app.processIdentifier) }
}

print("\n\(total - failures)/\(total) comprobaciones correctas")
exit(failures == 0 ? 0 : 1)
