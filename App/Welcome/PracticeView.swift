import SwiftUI

struct PracticeView: View {
    @Bindable var session: PracticeSession
    let state: WelcomeState
    @Environment(CaptureModel.self) private var model
    @State private var start = Date.now
    private var access: ScreenAccess { model.live.access }

    var body: some View {
        Group {
            if session.editor.editing {
                editor
            } else if let saved = session.saved {
                if session.showingShelf {
                    ShelfPractice(shot: saved) { session.showingShelf = false }
                } else {
                    summary(saved)
                }
            } else {
                target
            }
        }
        .onChange(of: model.dark, initial: true) { session.editor.dark = model.dark }
        .alert("Sample unavailable", isPresented: $session.renderFailed) {
            Button("OK") {}
        } message: {
            Text("Try again or return to Welcome.")
        }
    }

    private var target: some View {
        VStack(spacing: 20) {
            Text("Select the sample window").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Button(action: session.begin) {
                SampleCheckout()
                    .clipShape(.rect(cornerRadius: 12))
                    .overlay { CaptureBoundary(radius: 12, start: start) }
                    .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .accessibilityLabel("Select checkout window")
            Button("Back to Welcome") { state.practice = nil }
                .keyboardShortcut(.cancelAction)
        }
    }

    private var editor: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Temporary sample", systemImage: "flask")
                if session.editor.tool == .pin, session.editor.draft.pins.isEmpty {
                    Text("Click a detail to leave a pin").foregroundStyle(model.palette.muted)
                }
            }
            .frame(height: 32)
            CaptureEditor(save: session.save, discard: { session.confirmDiscard = true }, practice: true)
                .environment(session.editor)
        }
        .alert("Discard sample edits?", isPresented: $session.confirmDiscard) {
            Button("Keep Editing", role: .cancel) {}
            Button("Discard", role: .destructive, action: session.discard)
        }
    }

    private func summary(_ shot: Shot) -> some View {
        VStack(spacing: 16) {
            Label("Sample saved for practice", systemImage: "checkmark.circle.fill")
                .font(.title2.bold()).foregroundStyle(model.palette.accent)
            Button(action: session.begin) {
                SampleThumbnail(shot: shot, width: 304, height: 192)
                    .shadow(color: .black.opacity(0.09), radius: 12, y: 5)
            }
            .buttonStyle(.plain).accessibilityLabel("Edit saved sample")
            if let comment = shot.pins.first?.note {
                Text(verbatim: comment).lineLimit(2).frame(maxWidth: 420)
            }
            HStack(spacing: 14) {
                Button("Try the shelf", systemImage: "tray") { session.showingShelf = true }
                    .primaryAction(model.palette)
                if access.granted {
                    Label("Capture enabled", systemImage: "checkmark")
                } else if access.requested {
                    AccessRecovery(access: access)
                } else {
                    Button("Enable capture") { access.requestAccess() }
                }
            }
            Button("Finish practice") { state.finish(skipping: false) }
            Text("Finishing clears this sample.").font(.callout).foregroundStyle(model.palette.muted)
        }
    }
}
