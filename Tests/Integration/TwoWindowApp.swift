import AppKit

// App de prueba, según el modo:
//   tapadas      «ATRÁS» y «FRENTE» con el mismo marco
//   desplazadas  la de atrás asoma por un costado
//   tres         «ATRÁS», «MEDIO» y «FRENTE»
//   una          solo «FRENTE»
//   fija         solo «FRENTE», sin botón de minimizar
//   mixta        «ATRÁS» sin botón de minimizar y «FRENTE» normal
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
case "tres":
    windows.append(window("ATRÁS", base.offsetBy(dx: -120, dy: 60)))
    windows.append(window("MEDIO", base.offsetBy(dx: -60, dy: 30)))
    windows.append(window("FRENTE", base))
case "mixta":
    windows.append(window("ATRÁS", base.offsetBy(dx: -120, dy: 60), minimizable: false))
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
