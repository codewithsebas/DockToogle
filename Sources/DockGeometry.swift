import CoreGraphics

/// Cálculos de pantalla sin efectos: se pueden probar sin Accesibilidad.
/// Coordenadas globales con origen arriba a la izquierda, como las de Accesibilidad.
enum DockGeometry {
    /// El Dock solo puede estar abajo, a la izquierda o a la derecha. Con el tamaño y la ampliación
    /// máximos (128 pt) un ícono no pasa de unos 150 pt desde el borde, así que 220 deja margen.
    static let dockBand: CGFloat = 220

    /// Descarta rápido los clics lejos de los bordes donde puede estar el Dock.
    static func mayBeDock(_ point: CGPoint, screens: [CGRect]) -> Bool {
        screens.contains { screen in
            screen.contains(point)
                && (point.y > screen.maxY - dockBand || point.x < screen.minX + dockBand
                    || point.x > screen.maxX - dockBand)
        }
    }

    /// Punto fuera de la pantalla de esa ventana. macOS deja visible solo una esquina mínima
    /// (unos 40 × 100 pt); se usa la de abajo a la derecha salvo que ahí haya otra pantalla.
    static func parkingSpot(for frame: CGRect, screens: [CGRect]) -> CGPoint {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let screen = screens.first { $0.contains(center) } ?? screens.first ?? frame
        let far: CGFloat = 10_000
        let right = CGRect(x: screen.maxX, y: screen.minY, width: far, height: far)
        let useLeft = screens.contains { $0 != screen && $0.intersects(right) }
        return CGPoint(x: useLeft ? screen.minX - far : screen.maxX + far, y: screen.maxY + far)
    }

    /// Solo se apartan las ventanas que la del frente tapa por completo: moverlas no se ve.
    static func isCovered(_ frame: CGRect, by front: CGRect) -> Bool {
        front.insetBy(dx: -2, dy: -2).contains(frame)
    }
}
