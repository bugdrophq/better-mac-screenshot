import CoreGraphics
import Testing

@testable import BetterMacScreenshot

@Test("Fit and inverse projection preserve original pixels at a nonzero origin")
func imageTransform() {
    let image = CGSize(width: 2000, height: 1000)
    let scale = ImageTransform.fit(image: image, in: CGSize(width: 1000, height: 850))
    #expect(scale == 0.5)
    let transform = ImageTransform(origin: CGPoint(x: -50, y: 30), scale: scale)
    let point = CGPoint(x: 350.5, y: 722.25)
    #expect(transform.pixel(transform.display(point)) == point)
    #expect(transform.display(.zero) == transform.origin)
}

@Test("M1 styled and legacy paths keep their endpoints")
func markPaths() {
    let points = [CGPoint(x: 50, y: 40), CGPoint(x: 15, y: 10)]
    let box = Shot.Mark(tool: .box, points: points)
    #expect(box.path().boundingBox == CGRect(x: 15, y: 10, width: 35, height: 30))
    let styled = Shot.Mark(tool: .box, points: points, ink: .green, thickness: 5)
    #expect(styled.path().boundingBox == box.path().boundingBox)
}
