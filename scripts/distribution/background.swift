import AppKit

// Finder positions the app on the left and the Applications link on the right.
let size = CGSize(width: 580, height: 340)
// Keep the 580 × 340 Finder layout independent of the build Mac's display scale.
guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { exit(1) }
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
NSColor(srgbRed: 0.987, green: 0.968, blue: 0.93, alpha: 1).setFill()
NSRect(origin: .zero, size: size).fill()
let coral = NSColor(srgbRed: 0.74, green: 0.22, blue: 0.15, alpha: 1)
let ink = NSColor(srgbRed: 0.20, green: 0.14, blue: 0.11, alpha: 1)
func center(_ string: String, y: CGFloat, size: CGFloat, weight: NSFont.Weight) {
    let label = NSAttributedString(
        string: string,
        attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: ink,
        ])
    label.draw(at: CGPoint(x: (580 - label.size().width) / 2, y: y))
}
center("Better Screenshot", y: 276, size: 29, weight: .bold)
center("by BugDrop", y: 256, size: 14, weight: .medium)
center("Drag Better Screenshot to Applications", y: 35, size: 16, weight: .medium)
let arrow = NSBezierPath()
arrow.move(to: CGPoint(x: 259, y: 177))
arrow.line(to: CGPoint(x: 321, y: 177))
arrow.move(to: CGPoint(x: 304, y: 194))
arrow.line(to: CGPoint(x: 321, y: 177))
arrow.line(to: CGPoint(x: 304, y: 160))
arrow.lineWidth = 5
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
coral.setStroke()
arrow.stroke()
NSGraphicsContext.restoreGraphicsState()
guard let data = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
