import Foundation
import SwiftUI
import Testing

@testable import BetterMacScreenshot

@MainActor
struct ShelfTests {
    @Test("Shelf follows the chosen display and remains reachable after a display disconnects")
    func placement() {
        let left = CGRect(x: -1440, y: 80, width: 1440, height: 840)
        let main = CGRect(x: 0, y: 24, width: 1200, height: 880)
        let first = ShelfController.frame(in: left, origin: nil)
        #expect(first.midX == left.midX)
        #expect(left.contains(first))
        let moved = ShelfController.frame(in: main, origin: first.origin)
        #expect(main.contains(moved))
        let small = CGRect(x: 0, y: -200, width: 480, height: 180)
        #expect(small.contains(ShelfController.frame(in: small, origin: main.origin)))
    }

    @Test("A transfer blocks capture and shelf navigation until drag completion")
    func arbitration() {
        let model = InboxModel()
        var count = 0
        model.shelf.reveal = { count += 1 }
        model.sharing = true
        #expect(model.preventsCapture)
        model.shelf.showInbox()
        #expect(count == 0)
        model.shelf.finishDrag(false)
        #expect(!model.preventsCapture)
        model.shelf.showInbox()
        #expect(count == 1)
        model.confirmDelete = true
        model.shelf.showInbox()
        #expect(count == 1)
    }
}

extension ReportReviewTests {
    @Test("Pinned thumbnails render outside the inbox hosting hierarchy")
    func shelfRendering() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let item = try #require(model.snapshot.captures.first)
        let shot = try await model.store.open(item.id, thumbnail: true)
        #expect(!shot.pins.isEmpty)
        let view = ShelfArtwork(model: model, shot: shot).frame(width: 108, height: 64)
        let renderer = ImageRenderer(content: view)
        #expect(renderer.cgImage?.width == 108)
    }
}

extension ShelfTests {
    @Test("After-save visibility defaults on and persists independently of the shelf shortcut")
    func preference() throws {
        let name = "ShelfTest-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = ShelfSettings(defaults: defaults)
        #expect(settings.enabled)
        settings.enabled = false
        #expect(!ShelfSettings(defaults: defaults).enabled)
        #expect(!ShortcutPreferences(action: .shelf, defaults: defaults).disabled)
    }

    @Test("The thumbnail anchors inside the lower right corner of the target display")
    func corner() {
        let display = CGRect(x: -1720, y: -140, width: 1720, height: 1024)
        let frame = ShelfController.frame(in: display, origin: .zero, thumbnail: true)
        #expect(display.contains(frame))
        #expect(display.maxX - frame.maxX == 12)
        #expect(frame.minY - display.minY == 12)
    }
}

extension ShelfTests {
    @Test("A pinned shelf waits for the editor and sheet, then resumes only once")
    func resumeOnce() {
        var state = ShelfReturn()
        state.suspend(pinned: true, visible: true)
        let blocked = state.consume(pinned: true, hidden: false, blocked: true)
        #expect(!blocked && state.pending)
        let ready = state.consume(pinned: true, hidden: false, blocked: false)
        #expect(ready && !state.pending)
        let duplicate = state.consume(pinned: true, hidden: false, blocked: false)
        #expect(!duplicate)
    }

    @Test("Dismissing, unpinning or hiding the app prevents an unexpected shelf")
    func doNotRestore() {
        for (pinned, visible, hidden) in [(false, true, false), (true, false, false), (true, true, true)] {
            var state = ShelfReturn()
            state.suspend(pinned: pinned, visible: visible)
            let result = state.consume(pinned: pinned, hidden: hidden, blocked: false)
            #expect(!result && !state.pending)
        }
    }
}
