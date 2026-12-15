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

}
