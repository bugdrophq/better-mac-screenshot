import AppKit
import Testing

@testable import BetterMacScreenshot

struct FeedbackLayoutTests {
    @Test("Callouts retain numbering and source pixels with two margins", arguments: FeedbackStyle.allCases)
    func twoSides(style: FeedbackStyle) async throws {
        let context = try #require(
            CGContext(
                data: nil, width: 700, height: 301, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(Ink.gold.cgColor)
        context.fill(CGRect(x: 2, y: 286, width: 12, height: 12))
        var shot = Shot.live(try #require(context.makeImage()), region: true)
        shot.pins = (0..<8).map { index in
            let point = CGPoint(x: index.isMultiple(of: 2) ? 550 : 90, y: 64 + index * 26)
            return Shot.Pin(position: point, note: String(repeating: "🪲 مرحبًا Test 商品\n", count: 4))
        }
        let layout = try FeedbackLayout(image: shot.crop.size, pins: shot.pins, style: style, dark: true)
        #expect(layout.source.midX == layout.canvas.width / 2)
        #expect(layout.canvas.height > shot.crop.height)
        #expect(layout.items.map(\.number).sorted() == Array(1...8))
        for item in layout.items {
            #expect(CGRect(origin: .zero, size: layout.canvas).contains(item.frame))
            #expect(!item.frame.intersects(layout.source))
            #expect(!layout.items.contains { $0.number != item.number && $0.frame.intersects(item.frame) })
        }
        let png = try await PNGRenderer().render(shot, request: .comments(style, dark: true))
        let bitmap = try #require(NSBitmapImageRep(data: png.data))
        let origin = layout.source.origin
        let pixel = try #require(bitmap.colorAt(x: Int(origin.x) + 6, y: Int(origin.y) + 8))
        #expect(pixel.redComponent > 0.8 && pixel.greenComponent > 0.4)
        #expect(bitmap.pixelsWide == Int(layout.canvas.width))
        #expect(bitmap.pixelsHigh == Int(layout.canvas.height))
    }
}
