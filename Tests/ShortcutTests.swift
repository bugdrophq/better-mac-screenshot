import AppKit
import Testing

@testable import BetterMacScreenshot

struct ShortcutTests {
    @MainActor
    @Test("Only auto-repeat of bare Return is filtered from the inbox Edit shortcut")
    func repeatingReturn() throws {
        func key(_ code: UInt16, repeating: Bool, flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
            try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                    windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
                    isARepeat: repeating, keyCode: code))
        }

        #expect(InboxApplication.repeatsEdit(try key(36, repeating: true)))
        #expect(!InboxApplication.repeatsEdit(try key(36, repeating: false)))
        #expect(!InboxApplication.repeatsEdit(try key(125, repeating: true)))
        for modifier: NSEvent.ModifierFlags in [.command, .control, .option, .shift] {
            #expect(!InboxApplication.repeatsEdit(try key(36, repeating: true, flags: modifier)))
        }
    }

    @Test("Capture and shelf shortcuts restore separately without losing disabled or legacy preferences")
    func independent() throws {
        let name = "ShortcutTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let capture = ShortcutPreferences(action: .capture, defaults: defaults)
        let shelf = ShortcutPreferences(action: .shelf, defaults: defaults)
        #expect(capture.chord.display == "⌃⇧4")
        #expect(shelf.chord.display == "⌃⇧5")
        let custom = try #require(CaptureChord.recorded(key: 1, modifiers: [.control, .shift], characters: "s"))
        defaults.set(try JSONEncoder().encode(custom), forKey: "playground.captureShortcut")
        capture.disable()
        shelf.save(.standard)
        #expect(capture.disabled && !shelf.disabled)
        #expect(capture.chord == custom)
        shelf.disable()
        capture.save(custom)
        #expect(!capture.disabled && shelf.disabled)
        let restored = ShortcutPreferences(action: .shelf, defaults: UserDefaults(suiteName: name))
        #expect(restored.disabled && restored.chord == .standard)
        #expect(custom.matches(CaptureChord(key: custom.key, flags: custom.flags, label: "Z")))
        #expect(!custom.matches(.standard))
        #expect(!CaptureChord.standard.matches(.shelf))
    }
}
