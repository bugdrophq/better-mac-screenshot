import SwiftUI

enum Ink: Int, CaseIterable, Codable, Sendable {
    case coral = 0xBD3826
    case blue = 0x1763CE
    case green = 0x12814D
    case gold = 0xF39E12
    case graphite = 0x252526
    case white = 0xFFFFFF

    var color: Color { Color(rgb: rawValue) }

    var cgColor: CGColor {
        CGColor(
            srgbRed: CGFloat(rawValue >> 16 & 255) / 255,
            green: CGFloat(rawValue >> 8 & 255) / 255,
            blue: CGFloat(rawValue & 255) / 255, alpha: 1
        )
    }
}

extension Shot.Mark {
    mutating func appendSample(_ point: CGPoint, scale: CGFloat) {
        guard let last = points.last, point != last else { return }
        if points.count >= 2 {
            let previous = points[points.count - 2]
            let offset = CGSize(
                width: (previous.x + point.x - 2 * last.x) / 4,
                height: (previous.y + point.y - 2 * last.y) / 4)
            // Smooth small jitter without rounding off intentional corners or changing saved paths.
            if hypot(offset.width, offset.height) * scale <= 1.5 {
                points[points.count - 1] = CGPoint(x: last.x + offset.width, y: last.y + offset.height)
            }
        }
        points.append(point)
    }

    var bounds: CGRect {
        guard let first = points.first else { return .zero }
        if tool != .draw, let last = points.last {
            return CGRect(origin: first, size: last - first).standardized
        }
        return points.dropFirst().reduce(CGRect(origin: first, size: .zero)) {
            $0.union(CGRect(origin: $1, size: .zero))
        }
    }

    var handles: [CGPoint] {
        guard let start = points.first, let end = points.last else { return [] }
        if tool == .arrow { return [start, end] }
        let rect = bounds
        if tool == .draw && rect.size == .zero { return [] }
        let topLeft = rect.origin
        let bottomRight = CGPoint(x: rect.maxX, y: rect.maxY)
        return [topLeft, CGPoint(x: bottomRight.x, y: topLeft.y), bottomRight, CGPoint(x: topLeft.x, y: bottomRight.y)]
    }

    func path() -> CGPath {
        let path = CGMutablePath()
        guard let start = points.first, let end = points.last else { return path }
        switch tool {
        case .pin, .select: break
        case .box: path.addRect(CGRect(origin: start, size: end - start).standardized)
        case .draw:
            path.addLines(between: points)
            if points.count == 1 {
                path.addLine(to: CGPoint(x: start.x + 0.01, y: start.y))
            }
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

    func hit(_ point: CGPoint, padding: CGFloat) -> Bool {
        path().copy(
            strokingWithWidth: (thickness ?? 3) + 2 * padding, lineCap: .round,
            lineJoin: .round, miterLimit: 1
        ).contains(point)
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

    func resized(handle: Int, to end: CGPoint) -> [CGPoint] {
        if tool == .arrow {
            guard let start = points.first, let last = points.last else { return points }
            return handle == 0 ? [end, last] : [start, end]
        }
        let corners = handles
        guard corners.indices.contains(handle) else { return points }
        let anchor = corners[(handle + 2) % 4]
        if tool == .box { return [anchor, end] }
        let span = corners[handle] - anchor
        let change = end - anchor
        return points.map { point in
            let xPos = span.width == 0 ? point.x : anchor.x + (point.x - anchor.x) * change.width / span.width
            let yPos = span.height == 0 ? point.y : anchor.y + (point.y - anchor.y) * change.height / span.height
            return CGPoint(x: xPos, y: yPos)
        }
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
