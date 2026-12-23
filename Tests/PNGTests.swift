import AppKit
import ImageIO
import Testing

@testable import BetterMacScreenshot

struct PNGTests {
    private func image() throws -> Shot {
        let buffer = try #require(
            CGContext(
                data: nil, width: 640, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        buffer.setFillColor(red: 0, green: 1, blue: 0, alpha: 1)
        buffer.fill(CGRect(x: 0, y: 300, width: 60, height: 100))
        let image = try #require(buffer.makeImage())
        var shot = Shot.live(image, region: true)
        shot.pins = [.init(position: CGPoint(x: 400, y: 74), note: "Check line breaks\nand tax")]
        let points = [CGPoint(x: 100, y: 90), CGPoint(x: 310, y: 170)]
        shot.marks = [.init(tool: .box, points: points, ink: .blue, thickness: 9)]
        return shot
    }

    @Test("Flattened output encodes the original dimensions, orientation, transparency and styled marks")
    func pixels() async throws {
        let shot = try image()
        let renderer = PNGRenderer()
        let plain = try await renderer.render(shot, request: .marksOnly)
        let withNotes = try await renderer.render(shot, request: .legend)
        #expect(plain.image.width == 640 && plain.image.height == 400)
        #expect(withNotes.image.width == 640 && withNotes.image.height > 400)
        for png in [plain, withNotes] {
            let bitmap = try #require(NSBitmapImageRep(data: png.data))
            #expect(bitmap.pixelsHigh == png.image.height)
            #expect(bitmap.colorAt(x: 25, y: 20)?.greenComponent ?? 0 > 0.9)
            #expect(bitmap.colorAt(x: 175, y: 90)?.blueComponent ?? 0 > 0.6)
            #expect(bitmap.colorAt(x: 175, y: 310)?.alphaComponent == 0)
            #expect(bitmap.colorAt(x: 410, y: 74)?.alphaComponent == 1)
        }
    }

    @Test("Two nearby corner pins remain visible with and without a legend", arguments: [false, true])
    func crowdedCorner(legend: Bool) async throws {
        var shot = try image()
        shot.pins = [.init(position: CGPoint(x: 4, y: 4), note: "One")]
        shot.pins.append(.init(position: CGPoint(x: 17, y: 17), note: "Two"))
        let png = try await PNGRenderer().render(shot, request: legend ? .legend : .marksOnly)
        let bitmap = try #require(NSBitmapImageRep(data: png.data))
        let leader = try #require(bitmap.colorAt(x: 4, y: 4))
        #expect(leader.redComponent > leader.greenComponent)
        for xPos in [28, 66] {
            let color = try #require(bitmap.colorAt(x: xPos, y: 18))
            #expect(color.redComponent > color.greenComponent)
        }
    }

    @Test("Blank pins are absent and failed writes preserve the rendered bytes for retry")
    func retry() async throws {
        var shot = try image()
        shot.pins[0].note = "   "
        let output = try await PNGRenderer().render(shot, request: .legend)
        #expect(output.image.height == 400)
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "test.png")
        await #expect(throws: (any Error).self) { try await output.write(to: file) }
        try await output.write(to: file, createParent: true)
        let data = try Data(contentsOf: file)
        #expect(output.data == data)
    }
}

extension PNGTests {
    @Test("A marks-only render ignores private text and keeps nonblank pins in source order")
    func privateText() async throws {
        var shot = try image()
        shot.pins.insert(.init(position: .zero, note: "  \n"), at: 0)
        shot.pins.append(.init(position: CGPoint(x: 320, y: 220), note: "Second"))
        #expect(shot.commentedPins.map(\.id) == shot.pins.dropFirst().map(\.id))
        let before = try await PNGRenderer().render(shot, request: .marksOnly)
        shot.pins[1].note = "Different private text"
        let after = try await PNGRenderer().render(shot, request: .marksOnly)
        #expect(before.data == after.data)
    }

    @Test("Freehand taps remain visible and individually selectable after encoding")
    func inkDot() async throws {
        var shot = try image()
        let point = CGPoint(x: 200, y: 250)
        let dot = Shot.Mark(tool: .draw, points: [point], ink: .blue, thickness: 9)
        shot.marks.append(dot)
        #expect(dot.hit(point, padding: 3))
        let png = try await PNGRenderer().render(shot, request: .marksOnly)
        let bitmap = try #require(NSBitmapImageRep(data: png.data))
        #expect(bitmap.colorAt(x: 200, y: 250)?.blueComponent ?? 0 > 0.6)
    }
}
