import SwiftUI
import UniformTypeIdentifiers

struct PNGPreview: View {
    let shot: Shot
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var style = FeedbackStyle.card
    @State private var comments = false
    @State private var rendered: AnnotatedPNG?
    @State private var completed: PNGRenderer.Request?
    private var request: PNGRenderer.Request { comments ? .comments(style, dark: scheme == .dark) : .marksOnly }
    private var result: AnnotatedPNG? { completed == request ? rendered : nil }
    @State private var problem: String?
    @State private var saving = false
    @State private var status: String?
    @State private var renderer = PNGRenderer()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("PNG Preview").font(.title2.bold())
                Spacer()
                if !shot.commentedPins.isEmpty {
                    if comments {
                        Picker("Style", selection: $style) {
                            ForEach(FeedbackStyle.allCases, id: \.self) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                        .labelsHidden().fixedSize()
                    }
                    Toggle("Include comments", isOn: $comments)
                }
            }
            ZStack {
                if let result {
                    Image(result.image, scale: 1, label: Text("Annotated screenshot"))
                        .resizable()
                        .scaledToFit()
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
        .task(id: request) { [request] in await render(request) }
    }

    private func render(_ key: PNGRenderer.Request) async {
        rendered = nil
        completed = nil
        status = nil
        problem = nil
        do {
            let png = try await renderer.render(shot, request: key)
            try Task.checkCancellation()
            guard request == key else { return }
            completed = key
            rendered = png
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
