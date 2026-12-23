import SwiftUI

@main
struct BetterMacScreenshotApp: App {
    @NSApplicationDelegateAdaptor(InboxApplication.self) private var application

    var body: some Scene {
        MenuBarExtra(AppIdentity.name, systemImage: "viewfinder") {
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
            Button("Quit \(AppIdentity.name)") { NSApp.terminate(nil) }
        }
        Settings {
            VStack(alignment: .leading, spacing: 16) {
                ShortcutControl()
                Divider()
                FeedbackStylePicker(style: Bindable(FeedbackPreferences.shared).style)
            }
            .padding(24).frame(width: 400)
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About \(AppIdentity.name)") {
                    let byline = NSAttributedString(string: AppIdentity.byline)
                    NSApp.orderFrontStandardAboutPanel(
                        options: [.applicationName: AppIdentity.name, .credits: byline])
                }
                Divider()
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
