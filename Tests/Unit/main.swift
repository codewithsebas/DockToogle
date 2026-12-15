import CoreGraphics
import Foundation

// Pruebas de la lógica pura de DockToggle. Uso: Tests/run.sh
var failures = 0, total = 0
func check(_ condition: @autoclosure () -> Bool, _ name: String, line: Int = #line) {
    total += 1
    if condition() { print("  ✓ \(name)") } else { failures += 1; print("  ✗ \(name) (línea \(line))") }
}

let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

print("DockGeometry.mayBeDock")
check(DockGeometry.mayBeDock(CGPoint(x: 700, y: 950), screens: [screen]), "abajo, sobre el Dock")
check(DockGeometry.mayBeDock(CGPoint(x: 20, y: 400), screens: [screen]), "Dock a la izquierda")
check(DockGeometry.mayBeDock(CGPoint(x: 1500, y: 400), screens: [screen]), "Dock a la derecha")
check(!DockGeometry.mayBeDock(CGPoint(x: 700, y: 300), screens: [screen]), "centro de la pantalla: no")
check(!DockGeometry.mayBeDock(CGPoint(x: 700, y: 950), screens: []), "sin pantallas: no")
check(DockGeometry.mayBeDock(CGPoint(x: 700, y: 982 - 150), screens: [screen]), "ícono ampliado al máximo (150 pt)")

print("DockGeometry.parkingSpot")
let spot = DockGeometry.parkingSpot(for: CGRect(x: 100, y: 100, width: 800, height: 600), screens: [screen])
check(spot.x > screen.maxX && spot.y > screen.maxY, "una pantalla: abajo a la derecha, fuera")
let rightScreen = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
let spot2 = DockGeometry.parkingSpot(for: CGRect(x: 100, y: 100, width: 800, height: 600), screens: [screen, rightScreen])
check(spot2.x < screen.minX, "otra pantalla a la derecha: se usa la izquierda")
let spot3 = DockGeometry.parkingSpot(for: CGRect(x: 1600, y: 100, width: 800, height: 600), screens: [screen, rightScreen])
check(spot3.x > rightScreen.maxX, "ventana en la segunda pantalla: sale por su derecha")

print("DockGeometry.isCovered")
let front = CGRect(x: 0, y: 33, width: 1512, height: 874)
check(DockGeometry.isCovered(front, by: front), "mismo marco: tapada")
check(DockGeometry.isCovered(CGRect(x: 1, y: 34, width: 1512, height: 874), by: front), "1 pt de diferencia: tapada")
check(!DockGeometry.isCovered(CGRect(x: 30, y: 60, width: 1512, height: 874), by: front), "desplazada: a la vista")
check(DockGeometry.isCovered(CGRect(x: 200, y: 200, width: 400, height: 300), by: front), "más pequeña y dentro: tapada")

print("ClickDecision")
typealias C = ClickDecision.Context
func decide(_ edit: (inout C) -> Void) -> ClickDecision { var c = C(); edit(&c); return ClickDecision.decide(c) }
check(decide { $0.isActive = true; $0.openWindows = 2 } == .close, "app al frente con ventanas: cerrar")
check(decide { $0.isActive = true; $0.openWindows = 1; $0.canRestore = true } == .restore, "hay algo cerrado: abrir")
check(decide { $0.isActive = false; $0.openWindows = 1 } == .pass, "app detrás: el Dock la trae")
check(decide { $0.isActive = true; $0.isHidden = true; $0.openWindows = 1 } == .pass, "oculta sin nada cerrado: el Dock la muestra")
check(decide { $0.isActive = true; $0.openWindows = 0 } == .pass, "sin ventanas: el Dock abre una")
check(decide { $0.isActive = true; $0.openWindows = 0; $0.hasUnreportedWindows = { true } } == .hideApp, "app de iPad: ocultar")
check(decide { $0.isActive = true; $0.openWindows = 1; $0.isBusy = true } == .ignore, "animando: se ignora")
check(decide { $0.isActive = true; $0.openWindows = 1; $0.enabled = false } == .pass, "en pausa: pasa")
check(decide { $0.isActive = true; $0.openWindows = 1; $0.hasModifiers = true } == .pass, "con ⌘/⌥/⌃/⇧: pasa")
check(decide { $0.isActive = true; $0.openWindows = 1; $0.isOwnApp = true } == .pass, "el propio DockToggle: pasa")
check(decide { $0.isActive = true; $0.openWindows = 1; $0.isExcluded = true; $0.isBusy = true } == .pass, "excluida (aunque esté animando): pasa")
var asked = false
_ = decide { $0.isActive = false; $0.hasUnreportedWindows = { asked = true; return true } }
check(!asked, "no consulta ventanas no informadas si la app no está al frente")

print("WindowFingerprint.match")
let a = WindowFingerprint(frame: CGRect(x: 0, y: 33, width: 1512, height: 874), title: "Perfil 1")
let b = WindowFingerprint(frame: CGRect(x: 0, y: 33, width: 1512, height: 874), title: "Perfil 2")
let c = WindowFingerprint(frame: CGRect(x: 300, y: 100, width: 800, height: 600), title: nil)
check(WindowFingerprint.match([a], in: [c, a]) == [1], "por marco")
check(WindowFingerprint.match([b], in: [a, b]) == [1], "mismo marco: decide el título")
check(WindowFingerprint.match([a, b], in: [b, a]) == [1, 0], "cada huella con una ventana distinta")
check(WindowFingerprint.match([c], in: [a, b]) == [nil], "sin coincidencia")
check(WindowFingerprint.match([a], in: [WindowFingerprint(frame: a.frame.offsetBy(dx: 1, dy: -1), title: "otro")]) == [0], "tolera 1 pt y título distinto (las pestañas cambian el título)")
let encoded = try! JSONEncoder().encode([a, c])
check((try? JSONDecoder().decode([WindowFingerprint].self, from: encoded)) == [a, c], "se guarda y se lee igual")

print("\n\(total - failures)/\(total) pruebas correctas")
exit(failures == 0 ? 0 : 1)
