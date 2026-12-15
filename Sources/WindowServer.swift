import CoreGraphics

/// Lo que de verdad está en pantalla, según el servidor de ventanas. A diferencia de Accesibilidad,
/// no le pregunta nada a la app, así que responde aunque la app esté ocupada animando o repintando.
enum WindowServer {
    struct Window: Equatable {
        let id: CGWindowID
        let frame: CGRect
    }

    /// Ventanas normales de la app en pantalla, de delante hacia atrás.
    static func onScreenWindows(of pid: pid_t) -> [Window] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard info[kCGWindowOwnerPID as String] as? pid_t == pid,
                  info[kCGWindowLayer as String] as? Int == 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionaryLike,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  frame.width > 50, frame.height > 50 else { return nil }
            return Window(id: id, frame: frame)
        }
    }

    /// La ventana de delante de la app con ese marco (para reconocerla luego aunque otra tenga el mismo marco).
    static func frontWindowID(of pid: pid_t, matching frame: CGRect) -> CGWindowID? {
        onScreenWindows(of: pid).first { $0.frame.isAlmostEqual(to: frame) }?.id
    }

    /// ¿Esa ventana ya está en pantalla con su marco final (terminó de salir del Dock)?
    static func isSettled(_ id: CGWindowID, of pid: pid_t, at frame: CGRect) -> Bool {
        onScreenWindows(of: pid).contains { $0.id == id && $0.frame.isAlmostEqual(to: frame) }
    }

    /// ¿Es la ventana de delante de su app?
    static func isFront(_ id: CGWindowID, of pid: pid_t) -> Bool {
        onScreenWindows(of: pid).first?.id == id
    }
}

typealias NSDictionaryLike = [String: Any]

extension CGRect {
    func isAlmostEqual(to other: CGRect, tolerance: CGFloat = 2) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
    }
}
