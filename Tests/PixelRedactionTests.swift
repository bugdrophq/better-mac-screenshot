import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import BetterMacScreenshot

struct PixelRedactionTests {
    let size = CGSize(width: 640, height: 360)
    let first = CGRect(x: 300, y: 120, width: 80, height: 60)
    let second = CGRect(x: 350, y: 150, width: 60, height: 50)

    func sample(_ value: CGFloat) throws -> Shot {
        let context = try PNGRenderer.bitmap(width: 640, height: 360)
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(origin: .zero, size: size))
        context.setFillColor(red: value, green: 0, blue: 0.5, alpha: 1)
        context.fill(CGRect(x: 300, y: 180, width: 80, height: 60))
        context.clear(CGRect(x: 312, y: 201, width: 4, height: 4))
        context.setBlendMode(.copy)
        context.setFillColor(red: 1, green: 0, blue: 0.5, alpha: 0.25)
        context.fill(CGRect(x: 351, y: 207, width: 8, height: 2))
        context.clear(CGRect(x: 0, y: 0, width: 2, height: 2))
        return Shot.live(try #require(context.makeImage()), region: true)
    }

    func pixels(_ image: CGImage) throws -> [UInt8] {
        let context = try PNGRenderer.bitmap(width: image.width, height: image.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let bytes = try #require(context.data)
        return Array(UnsafeRawBufferPointer(start: bytes, count: context.bytesPerRow * context.height))
    }

    @Test("A mask replaces only covered source samples, including alpha, before export")
    func replacement() async throws {
        let shot = try sample(1)
        let original = try pixels(#require(shot.image))
        for (areas, count) in [([first], 4800), ([first, second], 6900)] {
            let preview = try await PNGRenderer().render(shot, request: .marksOnly, redactions: areas)
            let source = try #require(CGImageSourceCreateWithData(preview.data as CFData, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            let output = try pixels(image)
            var expected = original
            var replaced = 0
            for row in 0..<360 {
                for column in 0..<640 {
                    let inside = (300..<380).contains(column) && (120..<180).contains(row)
                    let extra = (350..<410).contains(column) && (150..<200).contains(row)
                    if inside || (areas.count == 2 && extra) {
                        let offset = 4 * (row * 640 + column)
                        expected.replaceSubrange(offset..<(offset + 4), with: [0, 0, 0, 255])
                        replaced += 1
                    }
                }
            }
            #expect(replaced == count)
            #expect(output.elementsEqual(expected))
        }
        #expect(try pixels(#require(shot.image)).elementsEqual(original))
    }

    @Test("Different secrets produce the same pixels under marks, displaced badges and both comment styles")
    func twins() async throws {
        var left = try sample(0)
        left.pins = [.init(position: CGPoint(x: 299, y: 140), note: "Hello 世界")]
        left.marks = [.init(tool: .draw, points: [CGPoint(x: 12, y: 12)], ink: .blue)]
        var right = left
        right.image = try sample(1).image
        let renderer = PNGRenderer()
        let control = try await renderer.render(left, request: .marksOnly)
        #expect(try await renderer.render(right, request: .marksOnly).data != control.data)
        let styles: [PNGRenderer.Request] = [.marksOnly, .comments(.card, dark: false), .comments(.clean, dark: true)]
        for style in styles {
            let one = try await renderer.render(left, request: style, redactions: [first])
            let two = try await renderer.render(right, request: style, redactions: [first])
            #expect(one.data == two.data)
        }
    }

    @Test("Reverse drags round outward and invalid masks fail closed")
    func bounds() throws {
        let drag = CGRect(x: 16.1, y: 7.9, width: -18, height: -3.5)
        let normalized = try PixelRedactions([drag], size: size)
        #expect(normalized.areas == [CGRect(x: 0, y: 4, width: 17, height: 4)])
        for rect in [CGRect.zero, .null, CGRect(x: 800, y: 1, width: 1, height: 1)] {
            #expect(throws: PixelRedactions.Failure.self) { try PixelRedactions([rect], size: size) }
        }
        #expect(throws: PNGRenderer.Failure.self) {
            try PixelRedactions([first], size: CGSize(width: 100_001, height: 1_000))
        }
    }

    @Test("Arrow wing and cap count even outside endpoint bounds. A near miss stays clear")
    func arrow() throws {
        let mark = Shot.Mark(
            tool: .arrow, points: [CGPoint(x: 100, y: 150), CGPoint(x: 320, y: 150)], thickness: 5)
        var shot = try sample(0)
        shot.marks = [mark]
        for area in [first, CGRect(x: 302, y: 139, width: 5, height: 5), CGRect(x: 97, y: 150, width: 1, height: 1)] {
            let mask = try PixelRedactions([area, area], size: size)
            #expect(try mask.conflicts(in: shot) == [mark.id])
            #expect(throws: PixelRedactions.Failure.self) { try mask.replacing(shot) }
        }
        let miss = CGRect(x: 210, y: 153, width: 1, height: 1)
        #expect(try !mark.paints(in: [miss]))
        shot.marks[0].thickness = 10
        #expect(try shot.marks[0].paints(in: [miss]))
    }

    @Test("A hollow box encloses safely, but touching outlines, legacy dots and covered pin anchors conflict")
    func hollow() throws {
        var shot = try sample(0)
        let outline = Shot.Mark(tool: .box, points: [CGPoint(x: 280, y: 110), CGPoint(x: 395, y: 220)])
        let dot = Shot.Mark(tool: .draw, points: [CGPoint(x: 300, y: 120)])
        let pin = Shot.Pin(position: first.origin, note: "Covered")
        shot.marks = [outline, dot]
        shot.pins = [pin, .init(position: CGPoint(x: 380, y: 130), note: "Outside")]
        let mask = try PixelRedactions([first], size: size)
        #expect(try mask.conflicts(in: shot) == [dot.id, pin.id])
        shot.marks[0].points[0].x = 300
        #expect(try mask.conflicts(in: shot) == [outline.id, dot.id, pin.id])
    }

    @Test("Outer edge pin targets belong to the last image pixel")
    func edgeTargets() throws {
        var shot = try sample(0)
        shot.pins = [CGPoint(x: 640, y: 12), CGPoint(x: 120, y: 360), CGPoint(x: 640, y: 360)].map {
            Shot.Pin(position: $0, note: "Edge")
        }
        let mask = try PixelRedactions([CGRect(origin: .zero, size: size)], size: size)
        #expect(try mask.conflicts(in: shot) == Set(shot.pins.map(\.id)))
    }

    @Test("A thousand seeded viewport and stroke cases agree with full-image samples", arguments: [0.0, 0.25])
    func randomized(offsetBy: CGFloat) throws {
        var seed: UInt64 = 0xD00D
        func number(_ limit: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            return Int(seed >> 32) % limit
        }
        var view = EditorViewport(image: CGSize(width: 64, height: 64))
        for iteration in 0..<1000 {
            view.resize(CGSize(width: number(500) + 100, height: 310), backing: iteration.isMultiple(of: 2) ? 1 : 2)
            view.zoom(to: CGFloat(number(500) + 5) / 100)
            view.pan(CGSize(width: number(32), height: -number(24)))
            let point = CGPoint(x: CGFloat(number(63)) + offsetBy, y: CGFloat(number(63)) + 2 * offsetBy)
            let mapped = view.pixel(view.display(point))
            #expect(hypot(mapped.x - point.x, mapped.y - point.y) < 0.00001)
            let mark = Shot.Mark(
                tool: [.arrow, .box, .draw][number(3)], points: [point, CGPoint(x: number(63), y: number(63))],
                thickness: CGFloat(number(12) + 1))
            let context = try PNGRenderer.bitmap(width: 64, height: 64)
            context.translateBy(x: 0, y: 64)
            context.scaleBy(x: 1, y: -1)
            mark.draw(in: context, scale: 1)
            let bytes = try #require(context.data)
            let xPos = number(64)
            let yPos = number(64)
            let area = CGRect(x: xPos, y: yPos, width: 1, height: 1)
            let offset = yPos * context.bytesPerRow + xPos * 4 + 3
            let visible = bytes.load(fromByteOffset: offset, as: UInt8.self) > 0
            #expect(try mark.paints(in: [area]) == visible, "Case \(iteration)")
        }
    }
}

extension InboxStoreTests {
    @Test("A warm thumbnail reader cannot return an older revision after a second writer saves")
    func thumbnailReader() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let writer = InboxStore(directory: directory)
        let initial = try await store.save(shot(), editing: false, reportID: nil)
        let item = try #require(initial.captures.first)
        _ = try await store.open(item, thumbnail: true)
        var edit = try await writer.open(item)
        edit.pins.removeAll()
        let updated = try await writer.save(edit, editing: true, reportID: nil)
        let latest = try #require(updated.captures.first)
        await #expect(throws: InboxError.changed) { try await store.open(item, thumbnail: true) }
        #expect(try await store.open(latest, thumbnail: true).pins.isEmpty)
    }
}
