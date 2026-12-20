import CoreGraphics
import Testing

@testable import BetterMacScreenshot

@Test("Zoom keeps the pixel under the pointer and pan remains reversible after resizing")
func zoomAndPan() {
    var viewport = EditorViewport(image: CGSize(width: 3000, height: 1800))
    viewport.resize(CGSize(width: 800, height: 500), backing: 2)
    let cursor = CGPoint(x: 460, y: 250)
    let pixel = viewport.pixel(cursor)
    viewport.zoom(to: 1 / viewport.backing, around: cursor)
    #expect(viewport.scale == 0.5)
    #expect(abs(viewport.pixel(cursor).x - pixel.x) < 0.0001)
    viewport.pan(CGSize(width: -88, height: 30))
    let center = viewport.pixel(viewport.center)
    viewport.resize(CGSize(width: 540, height: 420), backing: 2)
    #expect(viewport.pixel(viewport.center) == center)
    #expect(viewport.pixel(viewport.display(.zero)) == .zero)
    viewport.fit()
    #expect(viewport.fitting)
    #expect(viewport.origin.x >= 19.99)
}
