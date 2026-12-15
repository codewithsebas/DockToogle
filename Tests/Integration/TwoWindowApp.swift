import AppKit

// App de prueba: «ATRÁS» y «FRENTE», según el modo:
//   tapadas      dos ventanas con el mismo marco
//   desplazadas  la de atrás asoma por un costado
//   una          solo «FRENTE»
//   fija         solo «FRENTE», sin botón de minimizar
let mode = CommandLine.arguments.dropFirst().first ?? "tapadas"
let app = NSApplication.shared
app.setActivationPolicy(.regular)

func window(_ title: String, _ rect: NSRect, minimizable: Bool = true) -> NSWindow {
    var style: NSWindow.StyleMask = [.titled, .closable, .resizable]
    if minimizable { style.insert(.miniaturizable) }
    let window = NSWindow(contentRect: rect, styleMask: style, backing: .buffered, defer: false)
    window.title = title
    window.isReleasedWhenClosed = false
    window.makeKeyAndOrderFront(nil)
    return window
}

let base = NSRect(x: 300, y: 250, width: 600, height: 380)
var windows: [NSWindow] = []
switch mode {
case "desplazadas":
    windows.append(window("ATRÁS", base.offsetBy(dx: -120, dy: 60)))
    windows.append(window("FRENTE", base))
case "una":
    windows.append(window("FRENTE", base))
case "fija":
    windows.append(window("FRENTE", base, minimizable: false))
default:
    windows.append(window("ATRÁS", base))
    windows.append(window("FRENTE", base))
}
app.activate()
// Se cierra sola por si la prueba se interrumpe.
DispatchQueue.main.asyncAfter(deadline: .now() + 120) { exit(0) }
app.run()
