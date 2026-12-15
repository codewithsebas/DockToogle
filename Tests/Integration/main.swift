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

let expectedWindows = ["una": 1, "fija": 1, "tres": 3]

func launch(_ mode: String) -> NSRunningApplication {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: testApp)
    process.arguments = [mode]
    try! process.run()
    var app: NSRunningApplication?
    waitFor(5) {
        app = NSRunningApplication(processIdentifier: process.processIdentifier)
        return app.map { $0.bundleIdentifier != nil && Accessibility.windows(of: $0).count == expectedWindows[mode, default: 2] } ?? false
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

func titles(_ app: NSRunningApplication) -> [String] { ["FRENTE", "MEDIO", "ATRÁS"].filter { window($0, of: app) != nil } }

/// Ninguna ventana de la app a la vista: todas minimizadas, o la app oculta.
func checkNothingVisible(_ app: NSRunningApplication) {
    waitFor(2) { WindowServer.onScreenWindows(of: app.processIdentifier).isEmpty }
    check(WindowServer.onScreenWindows(of: app.processIdentifier).isEmpty, "no queda ninguna ventana a la vista")
}

scenario("1. Dos ventanas: cerrar las minimiza todas", mode: "tapadas") { app in
    let ch = WindowChoreographer()
    let front = window("FRENTE", of: app)!, back = window("ATRÁS", of: app)!
    let backOrigin = Accessibility.position(of: back)
    close(ch, app)
    check(Accessibility.isMinimized(front) == true, "«FRENTE» minimizada")
    check(Accessibility.isMinimized(back) == true, "«ATRÁS» minimizada (antes solo se ocultaba)")
    checkNothingVisible(app)
    check(ch.canRestore(app, openWindows: Accessibility.openWindows(of: app)), "el siguiente clic abre")
    restore(ch, app)
    checkOpen(app, front, back)
    check(Accessibility.position(of: back) == backOrigin, "«ATRÁS» vuelve a su sitio")
}

scenario("2. Tres ventanas", mode: "tres") { app in
    let ch = WindowChoreographer()
    let windows = titles(app).compactMap { window($0, of: app) }
    check(windows.count == 3, "la app de prueba tiene 3 ventanas")
    close(ch, app)
    check(windows.allSatisfy { Accessibility.isMinimized($0) == true }, "las 3 minimizadas")
    checkNothingVisible(app)
    restore(ch, app)
    check(windows.allSatisfy { Accessibility.isMinimized($0) == false }, "vuelven las 3, sin minimizar")
    let order = zOrder(of: app)
    check(order.first == "FRENTE", "«FRENTE» queda delante (orden: \(order.joined(separator: " > ")))")
}

scenario("3. Reinicio de DockToggle entre cerrar y abrir", mode: "tapadas") { app in
    let front = window("FRENTE", of: app)!, back = window("ATRÁS", of: app)!
    close(WindowChoreographer(), app)
    let afterRestart = WindowChoreographer()
    check(afterRestart.canRestore(app, openWindows: Accessibility.openWindows(of: app)),
          "tras el reinicio reconoce las ventanas minimizadas")
    restore(afterRestart, app)
    checkOpen(app, front, back)
}

scenario("4. Ventanas de distinto tamaño y posición", mode: "desplazadas") { app in
    let ch = WindowChoreographer()
    let front = window("FRENTE", of: app)!, back = window("ATRÁS", of: app)!
    let frames = [Accessibility.frame(of: front), Accessibility.frame(of: back)]
    close(ch, app)
    check(Accessibility.isMinimized(front) == true && Accessibility.isMinimized(back) == true, "las dos minimizadas")
    restore(ch, app)
    checkOpen(app, front, back)
    check([Accessibility.frame(of: front), Accessibility.frame(of: back)] == frames, "vuelven con su tamaño y posición")
}

scenario("5. Una sola ventana", mode: "una") { app in
    let ch = WindowChoreographer()
    let front = window("FRENTE", of: app)!
    close(ch, app)
    check(Accessibility.isMinimized(front) == true, "minimizada")
    check(!app.isHidden, "la app no se oculta (no hace falta)")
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

scenario("7. Una ventana se puede minimizar y otra no", mode: "mixta") { app in
    let ch = WindowChoreographer()
    let front = window("FRENTE", of: app)!, back = window("ATRÁS", of: app)!
    close(ch, app)
    check(Accessibility.isMinimized(front) == true, "«FRENTE» minimizada")
    waitFor(2) { app.isHidden }
    check(app.isHidden, "la que no se puede minimizar se oculta con la app")
    checkNothingVisible(app)
    check(ch.canRestore(app, openWindows: Accessibility.openWindows(of: app)), "el siguiente clic abre")
    restore(ch, app)
    checkOpen(app, front, back)
}

print("\n\(total - failures)/\(total) comprobaciones correctas")
exit(failures == 0 ? 0 : 1)
