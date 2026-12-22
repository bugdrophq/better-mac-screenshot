import SwiftUI

@main
struct BetterMacScreenshotApp: App {
    @NSApplicationDelegateAdaptor(InboxApplication.self) private var application

    var body: some Scene {
        MenuBarExtra("Better Mac Screenshot", systemImage: "viewfinder") {
            Button("Capture Screenshot", systemImage: "camera") { application.capture() }
                .disabled(application.model.preventsCapture || application.model.live.busy)
            Button("Start Report", systemImage: "doc.badge.plus") { application.startReport() }
                .disabled(application.model.preventsCapture || application.model.live.busy)
            Button(application.model.shelf.visible ? "Hide Shelf" : "Show Shelf", systemImage: "tray.full") {
                application.model.shelf.toggle()
            }
            .disabled(application.model.preventsCapture || application.model.live.busy)
            Divider()
            Button(application.model.editing ? "Show Editor" : "Show Inbox") { application.show() }
            Divider()
            Button("Show Welcome") { application.showWelcome() }
                .disabled(!application.model.canReplayWelcome)
            Button("Quit Better Mac Screenshot") { NSApp.terminate(nil) }
        }
        Settings {
            ShortcutControl().padding(24).frame(minWidth: 360)
        }
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Show Welcome") { application.showWelcome() }
                    .disabled(!application.model.canReplayWelcome)
            }
            CommandGroup(after: .newItem) {
                Button("Show Inbox") { application.show() }.keyboardShortcut("i")
                Button("Capture Screenshot") { application.capture() }.keyboardShortcut("n")
                    .disabled(application.model.preventsCapture || application.model.live.busy)
            }
        }
    }
}
