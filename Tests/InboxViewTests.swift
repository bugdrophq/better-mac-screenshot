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
