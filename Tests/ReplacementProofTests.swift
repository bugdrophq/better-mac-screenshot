import CoreGraphics
import Foundation
import SwiftData
import Testing

@testable import BetterMacScreenshot

/// Exercise the actual v1 schema on a disposable store. Never point at an installed library.
struct ReplacementProofTests {
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)

    private func container() throws -> ModelContainer {
        let schema = Schema([StoredCapture.self, CaptureContent.self, StoredReport.self])
        let config = ModelConfiguration(
            "Inbox", schema: schema, url: directory.appending(path: "Inbox.store"), cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [config])
    }

    private func capture() throws -> Shot {
        let width = 1024
        let bitmap = try #require(
            CGContext(
                data: nil, width: width, height: width, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ))
        let pixels = try #require(bitmap.data).assumingMemoryBound(to: UInt32.self)
        var seed: UInt32 = 42
        for offset in 0..<(width * width) {
            seed = 1_664_525 &* seed &+ 1_013_904_223
            pixels[offset] = seed
        }
        var shot = Shot.live(try #require(bitmap.makeImage()), region: true)
        shot.pins = [.init(position: CGPoint(x: 10, y: 20), note: "Before")]
        return shot
    }

    private func bytes() throws -> Data {
        let context = ModelContext(try container())
        return try #require(context.fetch(FetchDescriptor<StoredCapture>()).first?.content?.png)
    }

    private func externalCopies(of data: Data) throws -> [URL] {
        let files = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        var found: [URL] = []
        for case let file as URL in files {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            if try Data(contentsOf: file, options: .mappedIfSafe).range(of: data) != nil { found.append(file) }
        }
        return found
    }

    private func replace(_ shot: Shot, commit: Bool) throws -> Data {
        let context = ModelContext(try container())
        context.autosaveEnabled = false
        let item = try #require(context.fetch(FetchDescriptor<StoredCapture>()).first)
        let content = try #require(item.content)
        let png = try #require(StoredCapture(shot).content?.png)
        content.png = png
        try item.update(shot)
        if commit { try context.save() } else { context.rollback() }
        return png
    }

    @Test("Rollback and replacement keep the v1 reader consistent and retire the external source")
    func externalReplacement() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        var shot = try capture()
        let saved = try await InboxStore(directory: directory).save(shot, editing: false, reportID: nil)
        let original = try bytes()
        try #require(original.count > 1_048_576)
        try #require(!externalCopies(of: original).isEmpty)

        let black = try #require(
            CGContext(
                data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ))
        black.setFillColor(gray: 0, alpha: 1)
        black.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
        shot.image = black.makeImage()
        shot.pins.removeAll()
        _ = try replace(shot, commit: false)
        #expect(try bytes() == original)
        let rolledBack = try await InboxStore(directory: directory).open(shot.id)
        #expect(rolledBack.pins.first?.note == "Before")

        let sanitized = try replace(shot, commit: true)
        #expect(try bytes() == sanitized)
        #expect(try externalCopies(of: original).isEmpty)
        let reader = InboxStore(directory: directory)
        let reopened = try await reader.open(shot.id)
        let summary = try await reader.load().captures.first
        #expect(reopened.pins.isEmpty && summary?.pinCount == 0)
        #expect(summary?.revision != saved.captures.first?.revision)
        #expect(reopened.crop == shot.crop && reopened.desktopRegion)
    }
}

extension ReplacementProofTests {
    @Test("Permanent replacement retires the original blob and updates every link, without flattening marks")
    func permanent() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let source = try capture()
        _ = try await store.save(source, editing: false, reportID: nil)
        _ = try await store.startReport("First", selection: [source.id])
        let (before, _) = try await store.startReport("Second", selection: [source.id])
        let raw = try bytes()
        var draft = try await store.open(source.id)
        draft.masks = [.init(rect: CGRect(x: 0, y: 0, width: 100, height: 100))]
        draft.pins.removeAll()
        draft.marks = [.init(tool: .arrow, points: [CGPoint(x: 300, y: 90), CGPoint(x: 500, y: 90)])]
        let consent = RedactionConsent(draft, editing: true, destination: nil, reports: before.reports)
        #expect(consent.links.count == 2)
        await #expect(throws: InboxError.changed) { try await store.save(draft, editing: true, reportID: nil) }
        #expect(try bytes() == raw)
        let result = try await store.save(draft, editing: true, reportID: nil, consent: consent)
        #expect(result.reports == before.reports && result.captures.count == 1)
        #expect(result.captures.first?.revision != draft.revision)
        #expect(try externalCopies(of: raw).isEmpty)
        var reopened = try await InboxStore(directory: directory).open(source.id)
        #expect(reopened.masks.isEmpty && reopened.pins.isEmpty && reopened.marks == draft.marks)
        #expect(reopened.desktopRegion && reopened.crop == source.crop && reopened.capturedAt == draft.capturedAt)
        let sanitized = try bytes()
        reopened.marks.removeAll()
        _ = try await store.save(reopened, editing: true, reportID: nil)
        #expect(try bytes() == sanitized)
        let plan = try PixelRedactions(draft.masks.map(\.rect), size: draft.crop.size)
        _ = try plan.verifiedPNG(try await store.open(source.id))
    }
}
