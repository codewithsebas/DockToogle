/// Qué hacer con un clic en el ícono del Dock de una app abierta. Sin efectos: se puede probar.
enum ClickDecision: Equatable {
    /// El clic llega al Dock como siempre.
    case pass
    /// Se retiene y no se hace nada (la app está en medio de una animación).
    case ignore
    /// Volver a mostrar lo que DockToggle cerró.
    case restore
    /// Cerrar la app que está al frente.
    case close
    /// Ocultar la app entera (no informa sus ventanas por Accesibilidad).
    case hideApp

    struct Context {
        var enabled = true
        var hasModifiers = false
        var isOwnApp = false
        var isExcluded = false
        var isBusy = false
        var canRestore = false
        var isActive = false
        var isHidden = false
        var openWindows = 0
        /// Solo se consulta si la app está al frente y no informa ventanas.
        var hasUnreportedWindows: () -> Bool = { false }
    }

    static func decide(_ context: Context) -> ClickDecision {
        guard context.enabled, !context.hasModifiers, !context.isOwnApp, !context.isExcluded else { return .pass }
        if context.isBusy { return .ignore }
        if context.canRestore { return .restore }
        guard context.isActive, !context.isHidden else { return .pass }
        if context.openWindows > 0 { return .close }
        // Apps de iPhone y iPad: pueden no decir qué ventanas tienen.
        return context.hasUnreportedWindows() ? .hideApp : .pass
    }
}
