import AppKit
import Combine
import SwiftUI

/// Ventana que aparece al abrir la app: estado, permiso y ajustes básicos.
struct StatusView: View {
    let openPermission: () -> Void

    @State private var trusted = Accessibility.isTrusted
    @State private var enabled = Preferences.enabled
    @State private var action = Preferences.action
    @State private var login = LoginItem.isEnabled

    /// El permiso y el menú pueden cambiar estos valores con la ventana abierta.
    private let refresh = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var status: (icon: String, color: Color, title: String, detail: String) {
        if !trusted {
            return ("exclamationmark.triangle.fill", .orange, "Falta el permiso",
                    "Activa DockToggle en Accesibilidad para que pueda detectar los clics en el Dock.")
        }
        if !enabled {
            return ("pause.circle.fill", .secondary, "En pausa", "Los clics en el Dock funcionan como siempre.")
        }
        let detail = action == .minimize
            ? "Haz clic en el Dock sobre la app que tienes al frente: su ventana va al ícono y las demás se ocultan detrás. Otro clic la trae de vuelta."
            : "Haz clic en el Dock sobre la app que tienes al frente. Otro clic la trae de vuelta."
        return ("checkmark.circle.fill", .green, "Funcionando", detail)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: status.icon).font(.system(size: 28)).foregroundStyle(status.color)
                VStack(alignment: .leading, spacing: 4) {
                    Text(status.title).font(.headline)
                    Text(status.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if !trusted {
                Button("Abrir Accesibilidad", action: openPermission)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            Divider()
            Toggle("Activado", isOn: $enabled)
            Picker("Al hacer clic:", selection: $action) {
                Text("Ocultar").tag(ToggleAction.hide)
                Text("Minimizar").tag(ToggleAction.minimize)
            }
            .pickerStyle(.segmented)
            Toggle("Abrir al iniciar sesión", isOn: Binding(get: { login }, set: {
                LoginItem.setEnabled($0)
                login = LoginItem.isEnabled
            }))
            Divider()
            HStack {
                Text("Puedes cerrar esta ventana; la app sigue activa.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Salir") { NSApp.terminate(nil) }
            }
        }
        .padding(20)
        .frame(width: 400)
        .onChange(of: enabled) { Preferences.enabled = enabled }
        .onChange(of: action) { Preferences.action = action }
        .onReceive(refresh) { _ in
            trusted = Accessibility.isTrusted
            enabled = Preferences.enabled
            action = Preferences.action
            login = LoginItem.isEnabled
        }
    }
}

final class StatusWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func show(openPermission: @escaping () -> Void) {
        if window == nil {
            let new = NSWindow(contentViewController: NSHostingController(
                rootView: StatusView(openPermission: openPermission)))
            new.title = "DockToggle"
            new.styleMask = [.titled, .closable]
            new.isReleasedWhenClosed = false
            new.delegate = self
            new.center()
            window = new
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }

    /// Se descarta al cerrarla para que no quede actualizándose oculta.
    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}
