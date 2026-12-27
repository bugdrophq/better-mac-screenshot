import SwiftUI

/// Mount with the identity of the source revision. Never make a drag wait for rendering.
struct FileDrag: View {
    let label: String
    let prepare: @MainActor () async throws -> URL
    var valid: @MainActor () -> Bool = { true }
    var clicked: @MainActor () -> Void = {}
    var started: @MainActor () -> Void = {}
    var ended: @MainActor (Bool) -> Void = { _ in }
    @State private var ready: URL?
    @State private var failure: String?
    @State private var attempt = 0
    @State private var active = false
    @State private var paused = false

    var body: some View {
        Group {
            if let url = ready {
                NativeDrag(
                    url: url, label: label, valid: valid, clicked: clicked,
                    began: {
                        active = true
                        started()
                    },
                    paused: { paused = true },
                    ended: { accepted in
                        paused = false
                        ready = nil
                        active = false
                        ended(accepted)
                        attempt += 1
                    })
            } else if let failure {
                Button("Retry", systemImage: "arrow.clockwise") { attempt += 1 }
                    .help(failure)
                    .accessibilityHint(failure)
                    .background(.regularMaterial, in: .capsule)
            } else {
                ProgressView().controlSize(.small).accessibilityLabel("Preparing attachment")
                    .padding(4).background(.regularMaterial, in: .circle)
            }
        }
        .overlay {
            if paused {
                Image(systemName: "exclamationmark.triangle.fill")
                    .accessibilityLabel("Retrying attachment cleanup. Sharing paused.")
                    .help("Retrying attachment cleanup. Sharing paused.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: attempt) { await load() }
        .onDisappear {
            if !active, let ready { Task { await TransferFiles.shared.abandon(ready) } }
            ready = nil
        }
    }

    private func load() async {
        guard ready == nil else { return }
        failure = nil
        do {
            let url = try await prepare()
            if Task.isCancelled {
                await TransferFiles.shared.abandon(url)
            } else {
                ready = url
            }
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}

private struct NativeDrag: NSViewRepresentable {
    let url: URL
    let label: String
    let valid: @MainActor () -> Bool
    let clicked: @MainActor () -> Void
    let began: @MainActor () -> Void
    let paused: @MainActor () -> Void
    let ended: @MainActor (Bool) -> Void

    func makeNSView(context: Context) -> Source { Source() }

    func updateNSView(_ view: Source, context: Context) {
        view.actions = self
        view.toolTip = label
        view.setAccessibilityLabel(label)
    }

    @MainActor
    final class Source: NSView, NSDraggingSource {
        var actions: NativeDrag?
        private var origin: NSPoint?
        private var active: NativeDrag?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            origin = event.locationInWindow
        }

        override func mouseUp(with event: NSEvent) {
            guard origin != nil else { return }
            origin = nil
            actions?.clicked()
        }

        override func mouseDragged(with event: NSEvent) {
            guard let origin, let actions, active == nil else { return }
            let delta = event.locationInWindow
            guard hypot(delta.x - origin.x, delta.y - origin.y) >= 3 else { return }
            self.origin = nil
            guard actions.valid() else { return }
            guard TransferFiles.shared.claims.begin(actions.url) else {
                actions.ended(false)
                return
            }
            active = actions
            let item = NSDraggingItem(pasteboardWriter: actions.url as NSURL)
            let icon = NSWorkspace.shared.icon(forFile: actions.url.path)
            let point = convert(delta, from: nil)
            item.setDraggingFrame(CGRect(x: point.x - 26, y: point.y - 26, width: 52, height: 52), contents: icon)
            actions.began()
            beginDraggingSession(with: [item], event: event, source: self)
        }

        func draggingSession(
            _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
        ) -> NSDragOperation { context == .outsideApplication ? .copy : [] }

        func draggingSession(
            _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
        ) {
            guard let active else { return }
            let accepted = operation.contains(.copy)
            Task {
                await DragCompletion.finish {
                    try await TransferFiles.shared.finish(active.url, accepted: accepted)
                } paused: {
                    active.paused()
                    DragCompletion.offerRecovery()
                } ended: {
                    self.active = nil
                    active.ended(accepted)
                }
            }
        }
    }
}

@MainActor
enum DragCompletion {
    private(set) static var quitting = false

    static func finish(
        _ finalize: () async throws -> Void, paused: () -> Void, ended: () -> Void
    ) async {
        while true {
            do {
                try await finalize()
                ended()
                return
            } catch {
                paused()
            }
        }
    }

    static func offerRecovery() {
        let alert = NSAlert()
        alert.messageText = "Couldn’t finish the attachment"
        alert.informativeText = "Sharing is paused. Retry or quit to clean up unused files on next launch."
        alert.addButton(withTitle: "Retry")
        alert.addButton(withTitle: "Quit")
        if alert.runModal() == .alertSecondButtonReturn {
            quitting = true
            NSApp.terminate(nil)
            quitting = false
        }
    }
}
