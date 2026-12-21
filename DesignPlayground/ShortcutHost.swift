import SwiftUI

/// NSApp.keyWindow is normally nil when a global shortcut arrives from another app.
struct ShortcutHost: NSViewRepresentable {
    let studio: Studio

    func makeNSView(context: Context) -> Anchor { Anchor() }

    func updateNSView(_ nsView: Anchor, context: Context) {
        GlobalShortcut.shared.studio = studio
    }

    final class Anchor: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window {
                GlobalShortcut.shared.host = window
                Task { @MainActor in GlobalShortcut.shared.start() }
            }
        }
    }
}
