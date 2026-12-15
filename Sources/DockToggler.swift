import AppKit

/// Decide qué hacer con cada clic en el Dock: cerrar la app del frente o volver a abrirla.
final class DockToggler {
    private let choreographer = WindowChoreographer()
    private lazy var tap = DockClickTap { [weak self] point, flags in
        self?.decide(at: point, flags: flags)
    }

    /// Devuelve false mientras falte el permiso de Accesibilidad.
    func start() -> Bool { tap.start() }

    func forget(_ app: NSRunningApplication) {
        choreographer.forget(app)
    }

    /// Al salir de DockToggle: que ninguna ventana se quede apartada en la esquina.
    func stop() {
        choreographer.restoreParkedWindows()
    }

    /// Se decide al presionar, antes de que el Dock haga nada.
    private func decide(at point: CGPoint, flags: CGEventFlags) -> (() -> Void)? {
        let modifiers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
        guard Preferences.enabled, flags.isDisjoint(with: modifiers),
              DockGeometry.mayBeDock(point, screens: Accessibility.displayBounds()),
              let app = Accessibility.dockApp(at: point) else { return nil }

        let windows = Accessibility.openWindows(of: app)
        var context = ClickDecision.Context()
        context.isOwnApp = app == .current
        context.isExcluded = Preferences.excluded.contains(app.bundleIdentifier ?? "")
        context.isBusy = choreographer.isBusy(app.processIdentifier)
        context.isActive = app.isActive
        context.isHidden = app.isHidden
        context.openWindows = windows.count
        if !context.isOwnApp, !context.isExcluded, !context.isBusy {
            context.canRestore = choreographer.canRestore(app, openWindows: windows)
        }
        context.hasUnreportedWindows = { Accessibility.hasVisibleWindows(app) }

        let decision = ClickDecision.decide(context)
        debugLog("clic en \(app.localizedName ?? "?"): activa=\(app.isActive) oculta=\(app.isHidden) abiertas=\(windows.count) → \(decision)")
        switch decision {
        case .pass: return nil
        case .ignore: return {}
        case .restore: return { [choreographer] in choreographer.restore(app) }
        case .hideApp: return { app.hide() }
        case .close:
            let action = Preferences.action
            return { [choreographer] in choreographer.close(app, windows: windows, action: action) }
        }
    }
}
