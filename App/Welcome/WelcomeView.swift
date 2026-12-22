import SwiftUI

struct WelcomeView: View {
    let state: WelcomeState
    @Environment(CaptureModel.self) private var model

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "ladybug.fill").font(.largeTitle).foregroundStyle(model.palette.accent)
            Text("Welcome to BugDrop").font(.largeTitle.bold())
            Button("Continue") { state.finish(skipping: false) }
                .primaryAction(model.palette).keyboardShortcut(.defaultAction)
            Button("Skip for now") { state.finish(skipping: true) }.keyboardShortcut(.cancelAction)
        }
    }
}
