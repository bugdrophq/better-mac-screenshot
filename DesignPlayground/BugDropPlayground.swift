import SwiftUI

@main
struct BugDropPlayground: App {
    var body: some Scene {
        Window("BugDrop Playground · Global Capture", id: "playground") {
            StudioView(enableShortcut: true)
        }
        .defaultSize(width: 1110, height: 780)
        .windowResizability(.contentMinSize)
    }
}
