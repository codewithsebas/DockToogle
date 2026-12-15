// Dibuja el ícono y genera Icon/AppIcon.icns.  Uso: swift Icon/make-icon.swift
import AppKit

let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("DockToggle.iconset")

func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}

func withShadow(_ blur: CGFloat, _ offset: CGFloat, _ alpha: CGFloat, scale: CGFloat, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0x0A1040, alpha)
    shadow.shadowBlurRadius = blur * scale
    shadow.shadowOffset = NSSize(width: 0, height: -offset * scale)
    shadow.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

/// Lienzo de 1024 con el origen abajo a la izquierda. «Intercambio»: flechas en círculo alrededor de una ventana.
func draw(scale: CGFloat) {
    let base = rounded(100, 100, 824, 824, 185)
    withShadow(20, 10, 0.35, scale: scale) { color(0x00A86B).setFill(); base.fill() }
    NSGradient(starting: color(0x00A86B), ending: color(0x9BE15D))!.draw(in: base, angle: 90)

    // Ventana con su barra de título
    NSColor.white.setFill()
    rounded(392, 418, 240, 188, 36).fill()
    color(0x00A86B).setFill()
    rounded(392, 566, 240, 40, 20).fill()
    NSRect(x: 392, y: 566, width: 240, height: 20).fill()

    // Dos flechas en círculo
    NSColor.white.setStroke()
    NSColor.white.setFill()
    for (start, end) in [(25.0, 155.0), (205.0, 335.0)] {
        let arc = NSBezierPath()
        arc.appendArc(withCenter: NSPoint(x: 512, y: 512), radius: 270,
                      startAngle: CGFloat(start), endAngle: CGFloat(end))
        arc.lineWidth = 46
        arc.lineCapStyle = .round
        arc.stroke()

        let angle = CGFloat(end) * .pi / 180
        let tip = NSPoint(x: 512 + 270 * cos(angle), y: 512 + 270 * sin(angle))
        let forward = angle + .pi / 2
        let head = NSBezierPath()
        head.move(to: NSPoint(x: tip.x + 70 * cos(forward), y: tip.y + 70 * sin(forward)))
        head.line(to: NSPoint(x: tip.x + 60 * cos(angle), y: tip.y + 60 * sin(angle)))
        head.line(to: NSPoint(x: tip.x - 60 * cos(angle), y: tip.y - 60 * sin(angle)))
        head.close()
        head.fill()
    }
}

func png(_ size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = CGFloat(size) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
    draw(scale: scale)
    return rep.representation(using: .png, properties: [:])!
}

try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try png(size).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try png(size * 2).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", iconset.path, "-o", folder.appendingPathComponent("AppIcon.icns").path]
try tool.run()
tool.waitUntilExit()
exit(tool.terminationStatus)
