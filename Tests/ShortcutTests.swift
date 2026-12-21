import Foundation
import Testing

@testable import BetterMacScreenshot

struct ShortcutTests {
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
