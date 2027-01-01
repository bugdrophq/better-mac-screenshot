import SwiftUI

struct CaptureButton: View {
    let model: InboxModel
    private let shortcut = GlobalShortcut.shared

    var body: some View {
        Button(action: model.capture) {
            HStack(spacing: 10) {
                Label("Capture Screenshot", systemImage: "viewfinder")
                if model.welcome?.offers(.capture) == true && shortcut.active {
                    Text(shortcut.chord.display).monospaced()
                }
            }
        }
        .primaryAction(model.palette)
        .accessibilityLabel("Capture Screenshot")
        .accessibilityValue(
            FixtureSession.recordingDemo
                ? "⌃⌥⇧4"
                : shortcut.active ? shortcut.chord.display : shortcut.enabled ? "Shortcut unavailable" : "Shortcut off")
    }
}
