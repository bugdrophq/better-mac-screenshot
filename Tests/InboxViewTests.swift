import SwiftUI
import Testing

@testable import BetterMacScreenshot

@MainActor
@Test("The empty inbox fits in a compact window")
func compactInbox() {
    let store = InboxStore(directory: URL.temporaryDirectory.appending(path: UUID().uuidString))
    let view = NSHostingView(rootView: InboxView(model: InboxModel(store: store)))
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
