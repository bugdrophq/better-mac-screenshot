import CoreGraphics

/// Window bounds use global Quartz points. Regions use display-local, top-left points.
enum LiveTarget: Equatable {
    case window(CGWindowID, CGRect)
    case region(CGDirectDisplayID, CGRect)

    var isRegion: Bool {
        if case .region = self { return true }
        return false
    }

    func outline(on display: CGDirectDisplayID, frame: CGRect) -> CGRect? {
        switch self {
        case .window(_, let bounds):
            guard bounds.intersects(frame) else { return nil }
            return bounds.offsetBy(dx: -frame.minX, dy: -frame.minY)
        case .region(let owner, let rect):
            return display == owner ? rect : nil
        }
    }

    static func drag(from start: CGPoint, to end: CGPoint, size: CGSize) -> CGRect? {
        let delta = CGSize(width: end.x - start.x, height: end.y - start.y)
        guard max(abs(delta.width), abs(delta.height)) >= 4 else { return nil }
        return CGRect(origin: start, size: delta).standardized.integral.intersection(
            CGRect(origin: .zero, size: size))
    }
}
