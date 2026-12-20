import CoreGraphics

/// Translates between original, top-left image pixels and view points.
struct ImageTransform {
    let origin: CGPoint
    let scale: CGFloat

    static func fit(image: CGSize, in size: CGSize) -> CGFloat {
        max(0.0001, min(size.width / max(1, image.width), size.height / max(1, image.height)))
    }

    func display(_ point: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + point.x * scale, y: origin.y + point.y * scale)
    }

    func pixel(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - origin.x) / scale, y: (point.y - origin.y) / scale)
    }
}
