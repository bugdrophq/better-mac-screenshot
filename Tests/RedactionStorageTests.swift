import Foundation
import Synchronization
import Testing

@testable import BetterMacScreenshot

extension InboxStoreTests {
    @Test("A committed new capture survives failed readback and appends once after restart")
    func interruptedCommit() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let writer = InboxStore(directory: directory, readback: { _ in throw CocoaError(.fileReadCorruptFile) })
        let (initial, report) = try await writer.startReport("Collect", selection: [])
        var draft = try shot()
        draft.masks = [.init(rect: CGRect(x: 200, y: 50, width: 21, height: 30))]
        let consent = RedactionConsent(draft, editing: false, destination: report, reports: initial.reports)
        await #expect(throws: InboxError.unverified) {
            try await writer.save(draft, editing: false, reportID: report, consent: consent)
        }
        let marker = RedactionJournal.url(in: directory)
        let data = try Data(contentsOf: marker)
        #expect(data.range(of: Data("Move this label".utf8)) == nil)
        let reader = InboxStore(directory: directory)
        try #require(FileManager.default.fileExists(atPath: marker.path))
        let result = try await reader.loadForLaunch()
        #expect(result.snapshot.captures.first?.revision == draft.writeID)
        #expect(!FileManager.default.fileExists(atPath: marker.path))
        var altered = draft
        altered.masks.removeAll()
        await #expect(throws: InboxError.changed) {
            try await writer.save(altered, editing: false, reportID: report)
        }
        let retry = try await reader.save(draft, editing: false, reportID: report, consent: consent)
        #expect(retry.reports.first?.members == [draft.id] && retry.captures.count == 1)
        let clean = try await reader.open(draft.id)
        _ = try PixelRedactions(draft.masks.map(\.rect), size: draft.crop.size).verifiedPNG(clean)
    }

    @Test("An unreadable marker blocks both cached thumbnails and mutations until recovery")
    func unknownCommit() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let draft = try shot()
        _ = try await store.save(draft, editing: false, reportID: nil)
        _ = try await store.open(draft.id, thumbnail: true)
        try Data("broken".utf8).write(to: RedactionJournal.url(in: directory))
        await #expect(throws: InboxError.unverified) { try await store.open(draft.id, thumbnail: true) }
        await #expect(throws: InboxError.unverified) { try await store.delete([draft.id]) }
        await #expect(throws: InboxError.unverified) { try await InboxStore(directory: directory).loadForLaunch() }
    }

    @Test("A changed link, a conflict or a stale confirmation cannot authorize replacement")
    func staleConsent() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let source = try shot()
        _ = try await store.save(source, editing: false, reportID: nil)
        var draft = try await store.open(source.id)
        draft.masks = [.init(rect: draft.crop)]
        let blocked = RedactionConsent(draft, editing: true, destination: nil, reports: [])
        await #expect(throws: PixelRedactions.Failure.self) {
            try await store.save(draft, editing: true, reportID: nil, consent: blocked)
        }
        draft.pins.removeAll()
        draft.marks.removeAll()
        await #expect(throws: InboxError.changed) {
            try await store.save(draft, editing: true, reportID: nil, consent: blocked)
        }
        let consent = RedactionConsent(draft, editing: true, destination: nil, reports: [])
        _ = try await store.startReport("New link", selection: [draft.id])
        await #expect(throws: InboxError.changed) {
            try await store.save(draft, editing: true, reportID: nil, consent: consent)
        }
        #expect(try await store.open(source.id).revision == draft.revision)
        await #expect(throws: PixelRedactions.Failure.self) { try await PNGRenderer().prepareExport(draft) }
    }

    @MainActor
    @Test("File-only export uses a sanitized draft with no inbox, shelf or collection addition")
    func exportNew() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = InboxModel(store: InboxStore(directory: directory))
        await model.startReport("Collect")
        model.edit(try shot())
        model.draft.masks = [.init(rect: CGRect(x: 210, y: 12, width: 30, height: 10))]
        let renderer = PNGRenderer()
        let preview = try await renderer.prepareExport(model.draft)
        let plan = try PixelRedactions(model.draft.masks.map(\.rect), size: preview.crop.size)
        _ = try plan.verifiedPNG(preview)
        let file = directory.appending(path: "safe.png")
        let output = try await renderer.render(preview, request: .marksOnly)
        try await model.publish(preview) { try await output.write(to: file) }
        model.draft.masks.removeAll()
        await #expect(throws: CocoaError.self) {
            try await model.publish(preview) { Issue.record("Reused the wrong preview") }
        }
        model.discard()
        let result = try await model.store.load()
        #expect(result.captures.isEmpty && result.reports.first?.members.isEmpty == true)
        #expect(try Data(contentsOf: file) == output.data)
        #expect(!model.shelf.visible)
    }
}

extension InboxStoreTests {
    @MainActor
    @Test("A corrupt precommit marker locks a new draft until recovery, preserving its masks and source")
    func frozenRecovery() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = InboxModel(store: InboxStore(directory: directory))
        await model.startReport("Collect")
        model.edit(try shot())
        model.draft.masks = [.init(rect: CGRect(x: 200, y: 50, width: 20, height: 10))]
        let original = model.draft
        let marker = RedactionJournal.url(in: directory)
        try Data("broken".utf8).write(to: marker)
        await model.save(consent: model.consent)
        #expect(model.editing && model.verifyingSave && model.draft.masks == original.masks)
        #expect(model.draft.image === original.image)
        try FileManager.default.removeItem(at: marker)
        await model.checkRedactionSave()
        #expect(model.editing && !model.verifyingSave && model.draft.masks == original.masks)
        await model.save(consent: model.consent)
        #expect(!model.editing && model.active?.members == [original.id])
    }

    @MainActor
    @Test("Discard and quit warn about an unknown outcome after a committed replacement fails verification")
    func uncertainReplacement() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = try shot()
        let initial = InboxStore(directory: directory)
        _ = try await initial.save(original, editing: false, reportID: nil)
        let store = InboxStore(
            directory: directory,
            readback: { folder in
                try Data("broken".utf8).write(to: RedactionJournal.url(in: folder))
                throw CocoaError(.fileReadCorruptFile)
            })
        let model = InboxModel(store: store)
        await model.open(original.id)
        model.draft.masks = [.init(rect: CGRect(x: 200, y: 50, width: 20, height: 10))]
        #expect(model.discardMessage == "The saved original will remain unchanged.")
        await model.save(consent: model.consent)
        try #require(model.verifyingSave && model.reopening)
        #expect(model.discardMessage == "This discards only the open draft. The saved version is still unknown.")
    }

    @MainActor
    @Test("A verified committed write never reopens the original draft after a readback failure")
    func closeRecoveredDraft() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory, readback: { _ in throw CocoaError(.fileReadCorruptFile) })
        let model = InboxModel(store: store)
        model.edit(try shot())
        model.draft.masks = [.init(rect: CGRect(x: 200, y: 50, width: 20, height: 10))]
        let original = model.draft
        await model.save(consent: model.consent)
        #expect(!model.editing && model.draft.image == nil && !model.verifyingSave)
        let reopened = try await store.open(original.id)
        _ = try PixelRedactions(original.masks.map(\.rect), size: original.crop.size).verifiedPNG(reopened)
    }
}

extension InboxStoreTests {
    @Test("A verified rollback permits adjusting masks before retry")
    func rolledBackMaskChange() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let failures = Mutex(1)
        let store = InboxStore(
            directory: directory,
            write: { context in
                if failures.withLock({ count in
                    defer { count -= 1 }
                    return count > 0
                }) {
                    throw CocoaError(.fileWriteOutOfSpace)
                }
                try context.save()
            })
        var draft = try shot()
        draft.masks = [.init(rect: CGRect(x: 200, y: 50, width: 20, height: 10))]
        let consent = RedactionConsent(draft, editing: false, destination: nil, reports: [])
        await #expect(throws: InboxError.unverified) {
            try await store.save(draft, editing: false, reportID: nil, consent: consent)
        }
        #expect(try await store.load().captures.isEmpty)
        draft.masks[0].rect.size.width = 28
        let retry = RedactionConsent(draft, editing: false, destination: nil, reports: [])
        let saved = try await store.save(draft, editing: false, reportID: nil, consent: retry)
        #expect(saved.captures.count == 1)
    }
}
