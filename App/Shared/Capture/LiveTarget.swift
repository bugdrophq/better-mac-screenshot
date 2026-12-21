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

    func editorFrame(
        display: CGDirectDisplayID, quartz: CGRect, screen: CGRect, visible: CGRect, size: CGSize
    ) -> CGRect? {
        guard let outline = outline(on: display, frame: quartz) else { return nil }
        let local = outline.intersection(CGRect(origin: .zero, size: screen.size))
        guard !local.isEmpty else { return nil }
        let width = min(size.width, visible.width)
        let height = min(size.height, visible.height)
        let left = screen.minX + local.midX - width / 2
        let bottom = screen.maxY - local.midY - height / 2
        return CGRect(
            x: max(visible.minX, min(left, visible.maxX - width)),
            y: max(visible.minY, min(bottom, visible.maxY - height)),
            width: width, height: height
        )
    }

    static func drag(from start: CGPoint, to end: CGPoint, size: CGSize) -> CGRect? {
        let delta = CGSize(width: end.x - start.x, height: end.y - start.y)
        guard max(abs(delta.width), abs(delta.height)) >= 4 else { return nil }
        return CGRect(origin: start, size: delta).standardized.integral.intersection(
            CGRect(origin: .zero, size: size))
    }
}

/// A press can commit only the highlighted window. Once dragged, it can only select a region.
struct CapturePress {
    let display: CGDirectDisplayID
    let point: CGPoint
    let highlighted: LiveTarget?
    private var dragging = false

    init(display: CGDirectDisplayID, point: CGPoint, highlighted: LiveTarget?, current: LiveTarget?) {
        self.display = display
        self.point = point
        self.highlighted = highlighted == current ? highlighted : nil
    }

    mutating func selection(at location: CGPoint, size: CGSize, current: LiveTarget?) -> LiveTarget? {
        if let rect = LiveTarget.drag(from: point, to: location, size: size) {
            dragging = true
            return rect.isEmpty ? nil : .region(display, rect)
        }
        return !dragging && highlighted == current ? current : nil
    }
}
