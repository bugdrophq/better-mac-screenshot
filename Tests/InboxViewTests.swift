import SwiftUI
import Testing

@testable import BetterMacScreenshot

@MainActor
@Test("The empty inbox fits in a compact window")
func compactInbox() async {
    let store = InboxStore(directory: URL.temporaryDirectory.appending(path: UUID().uuidString))
    let model = InboxModel(store: store)
    await model.load()
    let view = NSHostingView(rootView: InboxView(model: model))
    let size = view.fittingSize
    #expect(size.width > 0 && size.width <= 480)
    #expect(size.height > 0 && size.height <= 320)
}

@Test("Inbox accessibility announces the number of comments", arguments: [0, 1, 2])
func inboxCommentCount(_ count: Int) {
    let capture = CaptureSummary(
        id: UUID(), date: .now, region: false, width: 640, height: 400,
        pinCount: count, revision: UUID()
    )
    #expect(capture.commentCountLabel == ["0 comments", "1 comment", "2 comments"][count])
}

@MainActor
@Test("An unavailable inbox can be retried without leaving the failure state behind")
func retryInbox() async throws {
    let url = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    try Data([1]).write(to: url)
    let model = InboxModel(store: InboxStore(directory: url))
    await model.load()
    #expect(model.loadFailed && !model.loaded && model.problem != nil)
    #expect(try Data(contentsOf: url) == Data([1]))
    try FileManager.default.removeItem(at: url)
    model.problem = nil
    await model.load()
    #expect(model.loaded && !model.loadFailed && model.problem == nil)
    #expect(model.snapshot.captures.isEmpty)
}

extension ReportReviewTests {
    @Test("A populated review fits the minimum window in both appearances", arguments: [false, true])
    func compactReview(dark: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let review = try #require(model.review)
        model.dark = dark
        model.reduce = true
        let preview = ReportReviewView(model: model, review: review)
            .environment(model as CaptureModel)
            .environment(\.colorScheme, dark ? .dark : .light)
        let host = NSHostingController(rootView: preview)
        let size = host.sizeThatFits(in: NSSize(width: 760, height: 510))
        #expect(size.width > 0 && size.width <= 760)
        #expect(size.height > 0 && size.height <= 510)
        #expect(model.palette.accent == (dark ? Palette.green : Palette.coral))
    }
}

extension InboxStoreTests {
    @MainActor
    @Test("A reused Edit action opens only the current single visible selection")
    func editCurrentSelection() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let first = try shot()
        let second = try shot(region: true)
        _ = try await store.save(first, editing: false, reportID: nil)
        _ = try await store.save(second, editing: false, reportID: nil)
        let (_, report) = try await store.startReport("One member", selection: [first.id])
        let model = InboxModel(store: store)
        await model.load()
        model.selection = [first.id]
        let edit = model.openSelection
        model.selection = [second.id]
        await edit()
        #expect(model.editing && model.draft.id == second.id)
        model.discard()

        for invalid: Set<UUID> in [[], [first.id, second.id], [UUID()]] {
            model.selection = invalid
            await edit()
            #expect(!model.editing)
        }
        model.browse(report)
        model.selection = [second.id]
        await edit()
        #expect(!model.editing)
        model.selection = [first.id]
        await edit()
        #expect(model.editing && model.draft.id == first.id)
    }
}

extension InboxStoreTests {
    @MainActor
    @Test("Opening a report row follows its identity through reordering and retains selection on discard")
    func editReportRow() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let first = try shot()
        let second = try shot(region: true)
        for item in [first, second] { _ = try await store.save(item, editing: false, reportID: nil) }
        let (_, report) = try await store.startReport("Both", selection: [first.id, second.id])
        let model = InboxModel(store: store)
        await model.load()
        model.browse(report)
        let original = try #require(model.filter)
        let target = try #require(model.visible.last)
        let other = try #require(model.visible.first)
        model.selection = [other.id]
        await model.editReportMember(target, in: report, fromPreview: true)
        #expect(!model.editing && model.selection == [other.id])

        let order = Array(original.members.reversed())
        await model.revise(original, members: order)
        await model.editReportMember(target, in: report)
        #expect(model.editing && model.draft.id == target.id)
        model.discard()
        #expect(model.selection == [target.id] && model.filter?.members == order)

        await model.editReportMember(target, in: report, fromPreview: true)
        try #require(model.editing && model.draft.id == target.id)
        model.draft.pins[0].note = "Updated"
        await model.save()
        let saved = try await store.open(target.id)
        #expect(saved.pins.first?.note == "Updated")
        #expect(try await store.open(other.id).revision == other.revision)
        #expect(model.selection == [target.id] && model.filter?.members == order)
        await model.editReportMember(target, in: report)
        #expect(!model.editing)
    }

    @MainActor
    @Test("A report Edit action cannot escape its report, a sheet, or removal")
    func staleReportEdit() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let shot = try shot()
        _ = try await store.save(shot, editing: false, reportID: nil)
        let (_, first) = try await store.startReport("First", selection: [shot.id])
        let (_, second) = try await store.startReport("Second", selection: [shot.id])
        let model = InboxModel(store: store)
        await model.load()
        let target = try #require(model.visible.first)
        model.browse(second)
        await model.editReportMember(target, in: first)
        #expect(!model.editing && model.selection.isEmpty)
        model.browse(first)
        model.reportSheet = .add
        await model.editReportMember(target, in: first)
        #expect(!model.editing && model.selection.isEmpty)
        model.reportSheet = nil
        await model.revise(try #require(model.filter), members: [])
        try #require(model.filter?.members.isEmpty == true)
        await model.editReportMember(target, in: first)
        #expect(!model.editing && model.selection.isEmpty)
    }
}
