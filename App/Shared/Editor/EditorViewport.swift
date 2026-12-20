import CoreGraphics

/// One transform for drawing, hit testing and editing. Coordinates start at the image's top left.
struct EditorViewport: Equatable {
    let image: CGSize
    var size: CGSize = .zero
    var backing: CGFloat = 1
    private var manual: CGFloat?
    private var offset = CGSize.zero

    init(image: CGSize) { self.image = image }

    var fitting: Bool { manual == nil }
    var scale: CGFloat {
        manual ?? ImageTransform.fit(image: image, in: CGSize(width: size.width - 40, height: size.height - 40))
    }

    var center: CGPoint { CGPoint(x: size.width / 2, y: size.height / 2) }
    var origin: CGPoint {
        CGPoint(
            x: center.x - image.width * scale / 2 + offset.width,
            y: center.y - image.height * scale / 2 + offset.height)
    }

    func display(_ point: CGPoint) -> CGPoint {
        ImageTransform(origin: origin, scale: scale).display(point)
    }

    func pixel(_ point: CGPoint) -> CGPoint {
        ImageTransform(origin: origin, scale: scale).pixel(point)
    }

    mutating func resize(_ size: CGSize, backing: CGFloat) {
        self.size = size
        self.backing = backing
        pan(.zero)
    }

    mutating func fit() {
        manual = nil
        offset = .zero
    }

    mutating func zoom(to value: CGFloat, around anchor: CGPoint? = nil) {
        let point = anchor ?? center
        let fixed = pixel(point)
        var fitView = self
        fitView.fit()
        manual = min(max(16 / backing, fitView.scale), max(min(0.1 / backing, fitView.scale), value))
        let moved = display(fixed)
        pan(CGSize(width: point.x - moved.x, height: point.y - moved.y))
    }

    mutating func pan(_ delta: CGSize) {
        let limitX = max(0, (image.width * scale - size.width) / 2 + 20)
        let limitY = max(0, (image.height * scale - size.height) / 2 + 20)
        offset.width = min(limitX, max(-limitX, offset.width + delta.width))
        offset.height = min(limitY, max(-limitY, offset.height + delta.height))
    }

    mutating func reveal(_ point: CGPoint) {
        let location = display(point)
        guard !CGRect(origin: .zero, size: size).insetBy(dx: 24, dy: 24).contains(location) else { return }
        pan(CGSize(width: center.x - location.x, height: center.y - location.y))
    }
}
