import CoreGraphics
import Foundation

extension FeedbackLayout {
    var accent: CGColor { dark ? rgb(0x2CCB78) : Ink.coral.cgColor }
    private var ink: CGColor { rgb(dark ? 0xF3F1E7 : 0x31211D) }
    private var surface: CGColor { rgb(dark ? 0x2A362E : 0xFFFEFA) }

    private func rgb(_ value: Int, alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: alpha)
    }

    func background(in context: CGContext) {
        let bounds = CGRect(origin: .zero, size: canvas)
        context.setFillColor(dark ? rgb(0x202923) : Ink.white.cgColor)
        context.fill(bounds)
        if style == .card {
            let shades =
                dark
                ? [rgb(0x193C31), rgb(0x132D26), rgb(0x255140)]
                : [rgb(0xFFE2D8), rgb(0xFFF0E4), rgb(0xF6D3C8)]
            let gradient = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                colors: shades as CFArray, locations: nil)
            if let gradient {
                context.drawLinearGradient(
                    gradient, start: CGPoint(x: 0, y: bounds.height),
                    end: CGPoint(x: bounds.width, y: 0), options: [])
            }
            header(in: context)
            context.saveGState()
            shadow(in: context)
            context.setFillColor(surface)
            context.fill(flipped(source))
            context.restoreGState()
        }
        // Preserve transparent pixels in the screenshot, including window shadows.
        context.clear(flipped(source))
    }

    private func shadow(in context: CGContext) {
        context.setShadow(
            offset: CGSize(width: 0, height: -3 * scale), blur: 8 * scale,
            color: rgb(0, alpha: 0.14))
    }

    private func header(in context: CGContext) {
        let left = 30 * scale
        let row = CGRect(x: left, y: canvas.height - 78 * scale, width: canvas.width - 2 * left, height: 48 * scale)
        let pill = CGRect(x: row.maxX - 148 * scale, y: row.minY + 4 * scale, width: 148 * scale, height: 40 * scale)
        context.setFillColor(ink.copy(alpha: 0.07) ?? surface)
        context.addPath(CGPath(roundedRect: pill, cornerWidth: 20 * scale, cornerHeight: 20 * scale, transform: nil))
        context.fillPath()
        let count = items.count == 1 ? "1 comment" : "\(items.count) comments"
        FeedbackText.label(count, size: 17 * scale, color: ink, rect: pill, in: context)
        context.setFillColor(accent)
        context.fill(CGRect(x: left, y: row.minY + 10 * scale, width: 6 * scale, height: 28 * scale))
        let titleRect = CGRect(x: left + 18 * scale, y: row.minY, width: row.width - 180 * scale, height: row.height)
        FeedbackText.label(
            "Screenshot feedback", size: 28 * scale, color: ink, rect: titleRect,
            centered: false, in: context)
    }

    func drawComments(_ pins: [Shot.Pin], centers: [CGPoint], in context: CGContext) throws {
        connectors(centers, in: context)
        for item in items {
            try Task.checkCancellation()
            let rect = flipped(item.frame)
            let radius = (style == .card ? 17 : 12) * scale
            context.saveGState()
            if style == .card { shadow(in: context) }
            context.setFillColor(surface)
            context.setStrokeColor(accent.copy(alpha: style == .card ? 0.1 : 0.4) ?? accent)
            context.setLineWidth(1.4 * scale)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.drawPath(using: .fillStroke)
            context.restoreGState()
            let badge = CGRect(
                x: rect.minX + 14 * scale, y: rect.maxY - 43 * scale,
                width: 28 * scale, height: 28 * scale)
            context.setFillColor(accent)
            context.fillEllipse(in: badge)
            let number = String(item.number)
            let size = min(16, 36 / CGFloat(number.count)) * scale
            FeedbackText.label(
                number, size: size, color: dark ? rgb(0x112118) : Ink.white.cgColor,
                rect: badge, in: context)
            try FeedbackText.draw(pins[item.number - 1].note, scale: scale, color: ink, rect: rect, in: context)
        }
    }

    private func connectors(_ centers: [CGPoint], in context: CGContext) {
        let image = flipped(source)
        context.saveGState()
        context.setLineWidth(2 * scale)
        context.setStrokeColor(accent.copy(alpha: 0.85) ?? accent)
        for left in [true, false] {
            var last = CGFloat.infinity
            for item in items where (item.frame.midX < source.midX) == left {
                let center = centers[item.number - 1]
                let rect = flipped(item.frame)
                let edge = left ? image.minX : image.maxX
                let end = CGPoint(x: left ? rect.maxX : rect.minX, y: rect.midY)
                let horizontal = CGRect(
                    x: min(edge, center.x), y: center.y,
                    width: abs(edge - center.x), height: 0
                ).insetBy(dx: -20 * scale, dy: -20 * scale)
                guard center.y < last - 6 * scale, abs(center.y - end.y) < 155 * scale,
                    abs(edge - center.x) < 300 * scale,
                    !centers.contains(where: { $0 != center && horizontal.contains($0) })
                else { continue }
                last = center.y
                let distance = (left ? -22 : 22) * scale
                context.move(to: center)
                context.addLine(to: CGPoint(x: edge, y: center.y))
                context.addCurve(
                    to: end, control1: CGPoint(x: edge + distance, y: center.y),
                    control2: CGPoint(x: end.x - distance, y: end.y))
                context.strokePath()
            }
        }
        context.restoreGState()
    }
}
