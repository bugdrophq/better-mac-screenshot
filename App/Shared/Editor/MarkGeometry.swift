import SwiftUI

enum Ink: Int, CaseIterable, Codable, Sendable {
    case coral = 0xBD3826
    case blue = 0x1763CE
    case green = 0x12814D
    case gold = 0xF39E12
    case graphite = 0x252526
    case white = 0xFFFFFF

    var cgColor: CGColor {
        CGColor(
            srgbRed: CGFloat(rawValue >> 16 & 255) / 255,
            green: CGFloat(rawValue >> 8 & 255) / 255,
            blue: CGFloat(rawValue & 255) / 255, alpha: 1
        )
    }
}

extension Shot.Mark {
    func path() -> CGPath {
        let path = CGMutablePath()
        guard let start = points.first, let end = points.last else { return path }
        switch tool {
        case .pin: break
        case .box: path.addRect(CGRect(origin: start, size: end - start).standardized)
        case .draw: path.addLines(between: points)
        case .arrow:
            path.move(to: start)
            path.addLine(to: end)
            let angle = atan2(end.y - start.y, end.x - start.x)
            let length = min(hypot(end.x - start.x, end.y - start.y) * 0.55, max(12, (thickness ?? 3) * 4))
            for delta in [-0.48, 0.48] {
                path.move(to: end)
                path.addLine(
                    to: CGPoint(x: end.x - length * cos(angle + delta), y: end.y - length * sin(angle + delta)))
            }
        }
        return path
    }

    func draw(in context: CGContext, scale: CGFloat) {
        context.saveGState()
        context.scaleBy(x: scale, y: scale)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setStrokeColor((ink ?? .coral).cgColor)
        context.setLineWidth(max(1 / scale, thickness ?? 3))
        context.addPath(path())
        context.strokePath()
        context.restoreGState()
    }

}

extension CGPoint {
    static func - (lhs: Self, rhs: Self) -> CGSize {
        CGSize(width: lhs.x - rhs.x, height: lhs.y - rhs.y)
    }

    func clamped(to rect: CGRect) -> Self {
        Self(x: min(rect.maxX, max(rect.minX, x)), y: min(rect.maxY, max(rect.minY, y)))
    }
}
