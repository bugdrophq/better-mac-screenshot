import SwiftUI

struct ShortcutControl: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if FixtureSession.recordingDemo {
                Text("Demo keys work in this window only.")
                Text("⌃⌥⇧4 Screenshot    ⌃⌥⇧5 Shelf    ⌃⌥⇧6 Recording")
            } else {
                ShortcutRow(shortcut: .shared)
                #if !PLAYGROUND
                    Divider()
                    ShortcutRow(shortcut: .shelf)
                    Divider()
                    ThumbnailSetting()
                #endif
            }
        }
        .frame(minWidth: 280)
    }
}

private struct ShortcutRow: View {
    let shortcut: GlobalShortcut

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(shortcut.action.name)
                Spacer()
                Button(shortcut.recording ? "Press keys…" : shortcut.active ? shortcut.chord.display : "Set shortcut") {
                    shortcut.recording.toggle()
                }
                .accessibilityLabel("Change shortcut for \(shortcut.action.name)")
                .accessibilityValue(shortcut.active ? shortcut.chord.display : "Off")
                .help("Record a new global shortcut")
                Menu("Options", systemImage: "ellipsis.circle") {
                    Button("Restore \(shortcut.action.standard.display)") { shortcut.apply(shortcut.action.standard) }
                    if shortcut.enabled {
                        Button("Disable Shortcut") { shortcut.disable() }
                    }
                    if !shortcut.active {
                        Button("Enable \(shortcut.chord.display)") { shortcut.apply(shortcut.chord) }
                    }
                }
                .menuStyle(.borderlessButton)
                .labelStyle(.iconOnly)
                .fixedSize()
            }
            if shortcut.recording {
                Text("Use Control or Command with a letter or number. Esc cancels.")
                    .foregroundStyle(.secondary)
                    .background(Recorder(shortcut: shortcut))
            } else if let problem = shortcut.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
            }
        }
        .onDisappear { shortcut.recording = false }
    }

}

// Read one key combination only while this control is the first responder.
private struct Recorder: NSViewRepresentable {
    let shortcut: GlobalShortcut
    func makeNSView(context: Context) -> Input {
        let view = Input()
        view.shortcut = shortcut
        return view
    }
    func updateNSView(_ nsView: Input, context: Context) {}

    final class Input: NSView {
        weak var shortcut: GlobalShortcut?
        override var acceptsFirstResponder: Bool { true }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            Task { @MainActor [weak self] in
                guard let self, shortcut?.recording == true else { return }
                window?.makeFirstResponder(self)
            }
        }

        override func resignFirstResponder() -> Bool {
            shortcut?.recording = false
            return true
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard window?.firstResponder === self, shortcut?.recording == true else { return false }
            keyDown(with: event)
            return true
        }

        override func keyDown(with event: NSEvent) {
            guard !event.isARepeat else { return }
            if event.keyCode == 53 {
                shortcut?.recording = false
                return
            }
            let chord = CaptureChord.recorded(
                key: event.keyCode, modifiers: event.modifierFlags,
                characters: event.characters(byApplyingModifiers: []))
            guard let chord else {
                NSSound.beep()
                return
            }
            shortcut?.apply(chord)
        }
    }
}
