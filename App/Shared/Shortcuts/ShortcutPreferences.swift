import Foundation

struct ShortcutPreferences {
    enum Action {
        case capture, shelf

        var standard: CaptureChord { self == .capture ? .standard : .shelf }
        var name: String { self == .capture ? "Capture screenshot" : "Toggle shelf" }
    }

    let action: Action
    let defaults: UserDefaults?
    private var key: String { action == .capture ? "captureShortcut" : "shelfShortcut" }
    private var disabledKey: String { action == .capture ? "playground.shortcutDisabled" : "shelfShortcutDisabled" }
    var disabled: Bool { defaults?.bool(forKey: disabledKey) ?? false }

    var chord: CaptureChord {
        let current = defaults?.data(forKey: key)
        if action == .shelf {
            guard let current else { return .shelf }
            return (try? JSONDecoder().decode(CaptureChord.self, from: current)) ?? .shelf
        }
        return CaptureChord.preferred(
            current: current,
            legacy: defaults?.data(forKey: "playground.captureShortcut"),
            isCustom: defaults?.object(forKey: "captureShortcutIsCustom") as? Bool)
    }

    func save(_ chord: CaptureChord) {
        defaults?.set(try? JSONEncoder().encode(chord), forKey: key)
        if action == .capture { defaults?.set(chord != .standard, forKey: "captureShortcutIsCustom") }
        defaults?.set(false, forKey: disabledKey)
    }

    func disable() { defaults?.set(true, forKey: disabledKey) }
}
