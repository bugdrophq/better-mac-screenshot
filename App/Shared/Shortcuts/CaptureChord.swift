import AppKit
import Carbon.HIToolbox

struct CaptureChord: Codable, Equatable {
    let key: UInt32
    let flags: UInt32
    let label: String

    #if FIXTURE_ONLY
        private static let defaultFlags = UInt32(controlKey | shiftKey | optionKey)
    #else
        private static let defaultFlags = UInt32(controlKey | shiftKey)
    #endif

    static let standard = CaptureChord(key: UInt32(kVK_ANSI_4), flags: defaultFlags, label: "4")

    static let shelf = CaptureChord(key: UInt32(kVK_ANSI_5), flags: defaultFlags, label: "5")

    func matches(_ other: CaptureChord) -> Bool { key == other.key && flags == other.flags }

    static func preferred(current: Data?, legacy: Data?, isCustom: Bool?) -> Self {
        guard isCustom != false, let data = current ?? legacy,
            let chord = try? JSONDecoder().decode(Self.self, from: data)
        else { return .standard }
        // Earlier builds persisted their default on launch. Only the newer key defaulted to Control-Shift-T.
        if isCustom == nil, current != nil, chord.key == UInt32(kVK_ANSI_T), chord.flags == standard.flags {
            return .standard
        }
        return chord
    }

    var display: String {
        var result = ""
        if flags & UInt32(controlKey) != 0 { result += "⌃" }
        if flags & UInt32(optionKey) != 0 { result += "⌥" }
        if flags & UInt32(shiftKey) != 0 { result += "⇧" }
        if flags & UInt32(cmdKey) != 0 { result += "⌘" }
        return result + label
    }

    static func recorded(key: UInt16, modifiers: NSEvent.ModifierFlags, characters: String?) -> Self? {
        guard modifiers.contains(.control) || modifiers.contains(.command),
            let characters, characters.count == 1, let character = characters.first,
            character.isLetter || character.isNumber
        else { return nil }
        var flags = 0
        if modifiers.contains(.control) { flags |= controlKey }
        if modifiers.contains(.option) { flags |= optionKey }
        if modifiers.contains(.shift) { flags |= shiftKey }
        if modifiers.contains(.command) { flags |= cmdKey }
        return Self(key: UInt32(key), flags: UInt32(flags), label: characters.uppercased())
    }
}
