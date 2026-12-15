import Foundation

/// Registro de depuración: solo se escribe si la app se abre con DOCKTOGGLE_DEBUG=1.
func debugLog(_ message: @autoclosure () -> String) {
    if ProcessInfo.processInfo.environment["DOCKTOGGLE_DEBUG"] != nil { NSLog("%@", message()) }
}
