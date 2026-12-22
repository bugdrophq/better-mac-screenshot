import AppKit

// Finder positions the app on the left and the Applications link on the right.
let size = CGSize(width: 580, height: 340)
let image = NSImage(size: size)
image.lockFocus()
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
center("BugDrop", y: 266, size: 29, weight: .bold)
center("Drag BugDrop to Applications", y: 35, size: 16, weight: .medium)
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
image.unlockFocus()
guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
    let data = bitmap.representation(using: .png, properties: [:])
else { exit(1) }
try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
