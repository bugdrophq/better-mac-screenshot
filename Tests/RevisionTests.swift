import Foundation
import Testing

@testable import BetterMacScreenshot

extension InboxStoreTests {
    @Test("Two independent editors cannot overwrite one another or resurrect a deletion")
    func revisions() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = InboxStore(directory: directory)
        let second = InboxStore(directory: directory)
        let source = try shot()
        let initial = try await first.save(source, editing: false, reportID: nil)
        var stale = try await first.open(source.id)
        var edit = try await second.open(source.id)
        #expect(stale.revision == initial.captures.first?.revision)
        edit.pins[0].note = "Newest"
        let result = try await second.save(edit, editing: true, reportID: nil)
        #expect(result.captures.first?.revision != stale.revision)
        stale.pins.removeAll()
        await #expect(throws: InboxError.changed) {
            try await first.save(stale, editing: true, reportID: nil)
        }
        await #expect(throws: InboxError.changed) {
            try await first.save(source, editing: true, reportID: nil)
        }
        let current = try await first.open(source.id)
        #expect(current.pins == edit.pins)
        _ = try await second.delete([source.id])
        await #expect(throws: InboxError.missing) {
            try await first.save(current, editing: true, reportID: nil)
        }
        await #expect(throws: InboxError.changed) {
            try await first.save(current, editing: false, reportID: nil)
        }
        #expect(try await first.load().captures.isEmpty)
    }

    @Test("An exact retry acknowledges one commit and a changed retry never upserts")
    func lostAcknowledgement() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = InboxStore(directory: directory)
        let (_, report) = try await first.startReport("One", selection: [])
        var draft = try shot()
        let committed = try await first.save(draft, editing: false, reportID: report)
        let second = InboxStore(directory: directory)
        let again = try await second.save(draft, editing: false, reportID: report)
        #expect(again.captures.count == 1 && again.reports.first?.members == [draft.id])
        #expect(again.captures.first?.revision == committed.captures.first?.revision)
        draft.pins.removeAll()
        await #expect(throws: InboxError.changed) {
            try await second.save(draft, editing: false, reportID: report)
        }
        var edit = try await second.open(draft.id)
        edit.marks.removeAll()
        let saved = try await second.save(edit, editing: true, reportID: nil)
        let retry = try await first.save(edit, editing: true, reportID: nil)
        #expect(retry.captures.first?.revision == saved.captures.first?.revision)
        #expect(retry.reports == committed.reports)
        #expect(try await first.open(draft.id).pins.count == 1)
    }

    @Test("A competing writer fails before mutation, then retries safely")
    func competingWriter() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let draft = try shot()
        let lock = try LibraryLock(directory)
        await #expect(throws: InboxError.busy) {
            try await store.save(draft, editing: false, reportID: nil)
        }
        await #expect(throws: InboxError.busy) {
            try await store.startReport("Blocked", selection: [])
        }
        lock.release()
        let initial = try await store.loadForLaunch()
        #expect(!initial.existingLibrary)
        let result = try await store.save(draft, editing: false, reportID: nil)
        #expect(result.captures.count == 1 && result.reports.isEmpty)
    }

    @MainActor
    @Test("A failed readback refreshes the inbox but cannot recreate a subsequently deleted draft")
    func deletedDuringRetry() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = InboxStore(directory: directory, readback: { _ in throw CocoaError(.fileReadCorruptFile) })
        let second = InboxStore(directory: directory)
        let model = InboxModel(store: first)
        let draft = try shot()
        await model.startReport("Collection")
        model.edit(draft)
        await model.save()
        #expect(model.problem == InboxError.unverified.localizedDescription)
        #expect(model.editing && model.snapshot.captures.first?.id == draft.id)
        #expect(model.active?.members == [draft.id])
        _ = try await second.delete([draft.id])
        model.problem = nil
        await model.save()
        #expect(model.problem == InboxError.changed.localizedDescription)
        model.discard()
        #expect(model.snapshot.captures.isEmpty && model.active?.members.isEmpty == true)
        let result = try await second.load()
        #expect(result.captures.isEmpty && result.reports.first?.members.isEmpty == true)
    }

    @MainActor
    @Test("A deleted collection clears its destination before an explicit retry")
    func deletedDestination() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = InboxModel(store: InboxStore(directory: directory))
        await model.startReport("Collection")
        let active = try #require(model.active)
        let draft = try shot()
        model.edit(draft)
        _ = try await InboxStore(directory: directory).deleteReport(active)
        await model.save()
        #expect(model.problem != nil && model.editing)
        #expect(model.activeID == nil && model.filterID == nil && model.snapshot.captures.isEmpty)
        model.problem = nil
        await model.save()
        #expect(!model.editing && model.snapshot.captures.first?.id == draft.id)
        #expect(model.snapshot.reports.isEmpty)
    }
}
