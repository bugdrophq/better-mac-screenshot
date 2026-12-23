import AppKit
import ImageIO
import Testing

@testable import BetterMacScreenshot

struct FeedbackExportTests {
    private func sample(width: Int, height: Int) throws -> Shot {
        let buffer = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        var shot = Shot.live(try #require(buffer.makeImage()), region: true)
        let center = CGPoint(x: width / 2, y: height / 2)
        shot.pins = [.init(position: center, note: "Check the shipping charge")]
        return shot
    }

    @Test("Very thin marks-only exports retain the original 1.5-pixel white rim")
    func thinCrop() async throws {
        let shot = try sample(width: 200, height: 8)
        let png = try await PNGRenderer().render(shot, request: .marksOnly)
        #expect(png.layout == nil)
        let bitmap = try #require(NSBitmapImageRep(data: png.data))
        let edge = try #require(bitmap.colorAt(x: 97, y: 3))
        #expect(edge.greenComponent > 0.45)
    }

    @Test("Failure and retry write the exact flattened preview on a narrow capture", arguments: FeedbackStyle.allCases)
    func saveRetry(style: FeedbackStyle) async throws {
        let shot = try sample(width: 117, height: 740)
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Feedback.png")
        let edits = FeedbackEdits(title: "Checkout review", placement: .left)
        let request = PNGRenderer.Request.comments(style, dark: true, edits: edits)
        let png = try await PNGRenderer().render(shot, request: request)
        let layout = try #require(png.layout)
        #expect(layout.source.width == 117 && layout.source.height == 740)
        #expect(layout.items.count == 1)
        #expect(layout.items[0].frame.maxX < layout.source.minX)
        await #expect(throws: (any Error).self) { try await png.write(to: file) }
        try await png.write(to: file, createParent: true)
        let data = try Data(contentsOf: file)
        #expect(data == png.data)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        #expect(CGImageSourceGetCount(source) == 1)
        let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(decoded.width == png.image.width && decoded.height == png.image.height)
    }

    @Test("Card titles only affect cards. Blank notes do not add padding or share a title.")
    func titlePrivacy() async throws {
        var shot = try sample(width: 660, height: 460)
        let renderer = PNGRenderer()
        let edits = FeedbackEdits(title: "Checkout review")
        for style in FeedbackStyle.allCases {
            let initial = try await renderer.render(shot, request: .comments(style, dark: false))
            let custom = try await renderer.render(shot, request: .comments(style, dark: false, edits: edits))
            #expect((initial.data == custom.data) == (style == .clean))
        }
        shot.pins[0].note = " \t\n"
        let empty = try await renderer.render(shot, request: .comments(.card, dark: true, edits: edits))
        let plain = try await renderer.render(shot, request: .marksOnly)
        #expect(empty.data == plain.data)
        #expect(empty.layout == nil)
    }

    @Test("Reject oversized compositions before allocating a bitmap and allow a marks-only retry")
    func bounds() async throws {
        var shot = try sample(width: 3200, height: 120)
        shot.pins[0].note = String(repeating: "Long feedback\n", count: 400)
        let renderer = PNGRenderer()
        await #expect(throws: PNGRenderer.Failure.tooLarge) {
            try await renderer.render(shot, request: .comments(.card, dark: false))
        }
        let plain = try await renderer.render(shot, request: .marksOnly)
        #expect(plain.image.width == 3200 && plain.image.height == 120)
    }

    @Test("A cancelled export leaves no card result and does not affect the next request")
    func cancellation() async throws {
        let shot = try sample(width: 620, height: 450)
        let renderer = PNGRenderer()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await renderer.render(shot, request: .comments(.card, dark: false))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        let next = try await renderer.render(shot, request: .marksOnly)
        #expect(next.layout == nil)
    }
}
