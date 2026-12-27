import Foundation
import Synchronization
import Testing

@testable import BetterMacScreenshot

extension ReportReviewTests {
    @Test("Editing one member withdraws prepared PNG and PDF, retains accepted URLs and rejects late renderers")
    func withdrawPrepared() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let review = try #require(model.review)
        let item = try #require(model.visible.first)
        let files = TransferFiles(parent: directory)
        let pdf = try await PDFRenderer().render(review)
        let prepared = try await pdf.stage(in: model.store, files: files)
        let delivered = try await pdf.stage(in: model.store, files: files)
        try await files.finish(delivered, accepted: true)
        let png = try await model.store.dragPNG(item, files: files)
        let late = try await files.ticket([item.id])
        let draft = try await model.store.open(item)
        let result = try await model.store.save(draft, editing: true, reportID: nil, files: files)
        #expect(!pdf.matches(result))
        #expect(!FileManager.default.fileExists(atPath: png.path))
        #expect(!FileManager.default.fileExists(atPath: prepared.path))
        #expect(!files.claims.begin(prepared))
        #expect(try Data(contentsOf: delivered) == pdf.data)
        await #expect(throws: InboxError.changed) {
            try await files.stage(pdf.data, filename: pdf.filename, ticket: late)
        }
        await #expect(throws: InboxError.changed) { try await model.store.open(item, thumbnail: true) }
    }

    @Test(
        "An unfinished drag holds the guard until the accepted or refused outcome is recorded",
        arguments: [true, false])
    func delayedFinish(accepted: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let item = try #require(model.visible.first)
        model.closeReview()
        let files = TransferFiles(parent: directory)
        let url = try await model.store.dragPNG(item, files: files)
        let draft = try await model.store.open(item)
        try #require(files.claims.begin(url))
        model.sharing = true
        await DragCompletion.finish {
            await Task.yield()
            #expect(model.sharing && model.preventsCapture)
            await #expect(throws: InboxError.busy) {
                try await model.store.save(draft, editing: true, reportID: nil, files: files)
            }
            try await files.finish(url, accepted: accepted)
        } paused: {
            Issue.record("Unexpected error finishing the transfer")
        } ended: {
            #expect(FileManager.default.fileExists(atPath: url.path) == accepted)
            model.sharing = false
        }
        #expect(!model.preventsCapture)
        let restart = TransferFiles(parent: directory)
        try await restart.resumeCleanup()
        #expect(FileManager.default.fileExists(atPath: url.path) == accepted)
    }

    @Test("Restart removes unused files and a cleanup failure prevents a conflicting save")
    func failedRemoval() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let item = try #require(model.visible.first)
        let files = TransferFiles(parent: directory) { _ in throw CocoaError(.fileWriteNoPermission) }
        let url = try await model.store.dragPNG(item, files: files)
        let draft = try await model.store.open(item)
        await #expect(throws: CocoaError.self) {
            try await model.store.save(draft, editing: true, reportID: nil, files: files)
        }
        #expect(!files.claims.begin(url))
        #expect(try await model.store.open(item).revision == item.revision)
        try await TransferFiles(parent: directory).resumeCleanup()
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test("A panel result cannot be delivered after editing, discard or a second writer")
    func stalePanel() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        model.closeReview()
        let item = try #require(model.visible.first)
        await model.open(item.id)
        let rendered = model.draft
        let other = InboxStore(directory: directory)
        try await model.publish(rendered) {
            await #expect(throws: InboxError.busy) {
                try await other.save(rendered, editing: true, reportID: nil)
            }
        }
        model.draft.pins.removeAll()
        await #expect(throws: CocoaError.self) { try await model.publish(rendered) { Issue.record("Stale delivery") } }
        model.discard()
        await #expect(throws: CocoaError.self) { try await model.publish(rendered) { Issue.record("Stale delivery") } }
        await model.open(item.id)
        _ = try await other.save(rendered, editing: true, reportID: nil)
        await #expect(throws: InboxError.changed) {
            try await model.publish(model.draft) { Issue.record("Stale delivery") }
        }
    }

    @Test("A missing accepted directory cannot trap a drag or leave a live claim")
    func missingDirectory() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = TransferFiles(parent: directory)
        let id = UUID()
        let url = try await files.stage(Data([42]), filename: "qa.png", ticket: files.ticket([id]))
        try #require(files.claims.begin(url))
        try FileManager.default.removeItem(at: url.deletingLastPathComponent())
        try await files.finish(url, accepted: true)
        try await files.modifying([id]) {}
        #expect(!files.claims.begin(url))
    }

    @Test("A temporary finishing error leaves sharing paused until an explicit retry succeeds")
    func transientError() async throws {
        var attempts = 0
        var paused = false
        var ended = false
        await DragCompletion.finish {
            attempts += 1
            if attempts == 1 { throw CocoaError(.fileWriteNoPermission) }
            #expect(paused && !ended)
        } paused: {
            paused = true
        } ended: {
            ended = true
        }
        #expect(attempts == 2 && ended)
    }

    @Test("Recovery retries failed revocation without removing a live sibling")
    func recoverAbandoned() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let fail = Mutex(true)
        let files = TransferFiles(parent: directory) { url in
            if fail.withLock({ $0 }) { throw CocoaError(.fileWriteNoPermission) }
            try FileManager.default.removeItem(at: url)
        }
        let ticket = try await files.ticket([UUID()])
        let stale = try await files.stage(Data([23]), filename: "stale.png", ticket: ticket)
        let live = try await files.stage(Data([42]), filename: "live.png", ticket: ticket)
        await #expect(throws: CocoaError.self) { try await files.revoke(stale) }
        #expect(!files.claims.begin(stale))
        fail.withLock { $0 = false }
        try await files.resumeCleanup()
        #expect(!FileManager.default.fileExists(atPath: stale.path))
        #expect(try Data(contentsOf: live) == Data([42]))
    }
}
