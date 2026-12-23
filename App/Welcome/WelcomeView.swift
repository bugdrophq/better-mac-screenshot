import SwiftUI

struct WelcomeView: View {
    let state: WelcomeState
    @Environment(CaptureModel.self) private var model
    private var access: ScreenAccess { model.live.access }
    private var needsSettings: Bool { !access.granted && access.requested }

    var body: some View {
        Group {
            if let practice = state.practice {
                PracticeView(session: practice, state: state)
            } else {
                welcome
            }
        }
        .onAppear { access.refresh() }
    }

    private var welcome: some View {
        VStack(spacing: 16) {
            WelcomeArtwork()
            VStack(spacing: 2) {
                Text(AppIdentity.productName).font(.largeTitle.bold())
                Text(AppIdentity.byline).font(.subheadline).foregroundStyle(model.palette.muted)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            status.foregroundStyle(model.palette.muted)
                .multilineTextAlignment(.center)
            HStack(spacing: 16) {
                if access.granted {
                    Button("Continue") { state.finish(skipping: false) }
                        .primaryAction(model.palette).keyboardShortcut(.defaultAction)
                } else if needsSettings {
                    AccessRecovery(access: access)
                } else {
                    Button("Enable capture", systemImage: "viewfinder") {
                        access.requestAccess()
                    }
                    .primaryAction(model.palette)
                }
                Button("Try a sample") { state.practice = PracticeSession() }
                    .buttonStyle(.plain)
            }
            Button("Skip for now") { state.finish(skipping: true) }
                .buttonStyle(.link).keyboardShortcut(.cancelAction)
        }
        .padding(20)
    }

    private var status: Text {
        if access.granted { return Text("Screen capture is enabled.") }
        if needsSettings {
            return Text("Enable \(AppIdentity.name) in Screen Recording. Reopen the app if macOS asks.")
        }
        return Text("Allow screen recording to capture a window or region.")
    }
}
