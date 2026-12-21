import SwiftUI
import UniformTypeIdentifiers

struct PNGPreview: View {
    let shot: Shot
    @Environment(\.dismiss) private var dismiss
    @State private var comments = false
    @State private var result: AnnotatedPNG?
    @State private var problem: String?
    @State private var saving = false
    @State private var status: String?
    @State private var renderer = PNGRenderer()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("PNG Preview").font(.title2.bold())
                Spacer()
                if shot.pins.contains(where: { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                    Toggle("Include comments", isOn: $comments)
                        .onChange(of: comments) { result = nil }
                }
            }
            ZStack {
                if let result {
                    Image(decorative: result.image, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel("Annotated screenshot")
                } else if let problem {
                    Text(problem)
                } else {
                    ProgressView("Rendering…")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.quaternary.opacity(0.25))
            if let problem, result != nil {
                Label(problem, systemImage: "exclamationmark.triangle")
            }
            HStack {
                if let status {
                    Label(status, systemImage: "checkmark")
                } else if let image = result?.image {
                    Text("\(image.width) × \(image.height) px").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Copy PNG", action: copy)
                    .keyboardShortcut("c").disabled(result == nil)
                Button("Save PNG…", action: save)
                    .keyboardShortcut(.defaultAction).disabled(result == nil)
            }
        }
        .padding(20)
        .frame(width: 650, height: 420)
        .disabled(saving)
        .interactiveDismissDisabled(saving)
        .task(id: comments) { await render() }
    }

    private func render() async {
        result = nil
        status = nil
        problem = nil
        do {
            let rendered = try await renderer.render(shot, comments: comments)
            try Task.checkCancellation()
            result = rendered
        } catch {
            if !Task.isCancelled { problem = error.localizedDescription }
        }
    }

    private func copy() {
        guard let result else { return }
        let board = FixtureSession.pasteboard
        board.clearContents()
        problem = nil
        status = nil
        if board.setData(result.data, forType: .png) {
            status = "Copied"
        } else {
            problem = "Couldn’t copy the PNG."
        }
    }

    private func save() {
        guard let result else { return }
        status = nil
        problem = nil
        saving = true
        Task {
            defer { saving = false }
            guard let url = await destination() else { return }
            do {
                try await result.write(to: url, createParent: FixtureSession.id != nil)
                status = "Saved"
            } catch {
                problem = "Couldn’t save the PNG. \(error.localizedDescription)"
            }
        }
    }

    private func destination() async -> URL? {
        if let id = FixtureSession.id {
            return FixtureSession.directory(for: id).appending(path: "Fixture-\(UUID().uuidString).png")
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Screenshot.png"
        panel.canCreateDirectories = true
        guard let window = NSApp.keyWindow, await panel.beginSheetModal(for: window) == .OK else { return nil }
        return panel.url
    }
}
