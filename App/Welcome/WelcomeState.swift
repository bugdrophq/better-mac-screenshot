import AppKit
import Observation

@MainActor
@Observable
final class WelcomeState {
    private enum Progress: String {
        case pending, existing, skipped, started
    }

    private let preferences: UserDefaults
    private static let key = "welcome.v1.progress"
    private var progress: Progress
    var practice: PracticeSession?
    private(set) var showing = false
    private(set) var loading = true
    var blocksCommands: Bool { loading || showing }

    // Snapshot prior use before shortcut registration writes its default chords.
    init(preferences: UserDefaults) {
        self.preferences = preferences
        let captureKeys = ["captureShortcut", "captureShortcutIsCustom", "playground.captureShortcut"]
        let shelfKeys = ["shelfShortcut", "shelfShortcutDisabled", "showThumbnailAfterSave"]
        let priorKeys = captureKeys + shelfKeys + ["playground.shortcutDisabled"]
        if let value = preferences.string(forKey: Self.key) {
            progress = Progress(rawValue: value) ?? .existing
        } else {
            progress = priorKeys.contains { preferences.object(forKey: $0) != nil } ? .existing : .pending
            preferences.set(progress.rawValue, forKey: Self.key)
        }
    }

    func loaded(existingLibrary: Bool) {
        guard loading else { return }
        loading = false
        if existingLibrary && progress == .pending { record(.existing) }
        showing = progress == .pending
    }

    func replay() {
        guard !loading else { return }
        showing = true
    }

    func finish(skipping: Bool) {
        guard showing, practice?.editor.editing != true else { return }
        practice = nil
        if progress == .pending { record(skipping ? .skipped : .started) }
        showing = false
    }

    private func record(_ value: Progress) {
        progress = value
        preferences.set(value.rawValue, forKey: Self.key)
    }
}

extension InboxModel {
    var canReplayWelcome: Bool {
        welcome != nil && loaded && !preventsCapture && !live.busy && shelf.host?.attachedSheet == nil
    }

    func replayWelcome() {
        guard canReplayWelcome else { return }
        shelf.suspend()
        welcome?.replay()
    }
}
