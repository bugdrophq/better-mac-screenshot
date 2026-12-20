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
