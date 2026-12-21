import SwiftUI

struct ShortcutControl: View {
    private let shortcut = GlobalShortcut.shared

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Global shortcut").foregroundStyle(.secondary)
                Button(shortcut.recording ? "Press keys…" : shortcut.active ? shortcut.chord.display : "Set shortcut") {
                    shortcut.recording.toggle()
                }
                .accessibilityLabel("Change capture shortcut")
                .accessibilityValue(shortcut.active ? shortcut.chord.display : "Off")
                .help("Record a new global shortcut")
                Menu("Options", systemImage: "ellipsis.circle") {
                    Button("Restore \(CaptureChord.standard.display)") { shortcut.apply(.standard) }
                    if shortcut.active {
                        Button("Disable Shortcut") { shortcut.disable() }
                    } else {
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
                    .background(Recorder())
            } else if let problem = shortcut.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
            }
        }
        .onDisappear { shortcut.recording = false }
    }

}

// Read one key combination only while this control is the first responder.
private struct Recorder: NSViewRepresentable {
    func makeNSView(context: Context) -> Input { Input() }
    func updateNSView(_ nsView: Input, context: Context) {}

    final class Input: NSView {
        override var acceptsFirstResponder: Bool { true }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            Task { @MainActor [weak self] in
                guard let self, GlobalShortcut.shared.recording else { return }
                window?.makeFirstResponder(self)
            }
        }

        override func resignFirstResponder() -> Bool {
            GlobalShortcut.shared.recording = false
            return true
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard window?.firstResponder === self, GlobalShortcut.shared.recording else { return false }
            keyDown(with: event)
            return true
        }

        override func keyDown(with event: NSEvent) {
            guard !event.isARepeat else { return }
            if event.keyCode == 53 {
                GlobalShortcut.shared.recording = false
                return
            }
            let chord = CaptureChord.recorded(
                key: event.keyCode, modifiers: event.modifierFlags,
                characters: event.characters(byApplyingModifiers: []))
            guard let chord else {
                NSSound.beep()
                return
            }
            GlobalShortcut.shared.apply(chord)
        }
    }
}
