import Foundation
import Testing

@testable import BetterMacScreenshot

struct FeedbackEditsTests {
    @Test("Only the preferred comment style persists in the isolated defaults")
    @MainActor func preference() throws {
        let name = FixtureSession.name(for: UUID())
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = FeedbackPreferences(defaults: defaults)
        #expect(preferences.style == .card)
        preferences.style = .clean
        #expect(FeedbackPreferences(defaults: defaults).style == .clean)
        #expect(FeedbackPreferences(defaults: nil).style == .card)
        #expect(defaults.persistentDomain(forName: name)?.count == 1)
    }

    @Test("Reorder and switch margins without renumbering or moving pins")
    func move() throws {
        let pins = (0..<3).map { Shot.Pin(position: CGPoint(x: 430, y: 95 + $0 * 115), note: "Note \($0)") }
        var edits = FeedbackEdits()
        edits.title = "Review"
        func layout(_ edits: FeedbackEdits) throws -> FeedbackLayout {
            try FeedbackLayout(
                image: CGSize(width: 520, height: 426), pins: pins, style: .card, dark: false, edits: edits)
        }
        let first = try layout(edits)
        edits.reorder(first.items[1], earlier: true, in: first)
        let second = try layout(edits)
        #expect(second.items.map(\.number) == [2, 1, 3])
        let item = second.items[0]
        edits.move(item, to: CGPoint(x: 0, y: 120), in: second)
        let moved = try layout(edits)
        #expect(moved.items[0].id == pins[1].id)
        #expect(moved.items[0].frame.maxX < moved.source.minX)
        edits.placement = .left
        #expect(edits.moves.isEmpty)
        let left = try layout(edits)
        #expect(left.items.allSatisfy { $0.frame.maxX < left.source.minX })
        edits.reset()
        #expect(edits.title == "Review")
        #expect(try layout(edits).items.map(\.frame) == first.items.map(\.frame))
    }
}
