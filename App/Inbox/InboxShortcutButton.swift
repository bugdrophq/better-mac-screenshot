import SwiftUI

struct InboxShortcutButton: View {
    @State private var shortcutVisible = false

    var body: some View {
        let binding = GlobalShortcut.shelf
        let shortcut = GlobalShortcut.shared
        let shortcutStatus = shortcut.active ? shortcut.chord.display : shortcut.enabled ? "Unavailable" : "Off"
        let shelfStatus = binding.active ? binding.chord.display : binding.enabled ? "Unavailable" : "Off"
        return Button {
            shortcutVisible.toggle()
        } label: {
            Label(
                (shortcut.enabled && !shortcut.active)
                    || (GlobalShortcut.shelf.enabled && !GlobalShortcut.shelf.active)
                    ? "Shortcut unavailable" : shortcut.active ? shortcut.chord.display : "Shortcut",
                systemImage: "keyboard"
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Change shortcuts")
        .accessibilityValue("Capture \(shortcutStatus), shelf \(shelfStatus)")
        .help("Change shortcuts")
        .popover(isPresented: $shortcutVisible) { ShortcutControl().padding(20) }
    }
}
