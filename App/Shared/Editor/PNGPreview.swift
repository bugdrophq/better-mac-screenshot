import SwiftUI
import UniformTypeIdentifiers

struct PNGPreview: View {
    let shot: Shot
    let model: CaptureModel
    @State private var generation = UUID()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var style = FeedbackPreferences.shared.style
    @State private var edits = FeedbackEdits()
    @State private var comments = false
    @State private var rendered: AnnotatedPNG?
    @State private var completed: PNGRenderer.Request?
    private var request: PNGRenderer.Request {
        if let saving { return saving }
        return comments ? .comments(style, dark: scheme == .dark, edits: edits) : .marksOnly
    }
    private var result: AnnotatedPNG? { completed == request ? rendered : nil }
    // Keep the callout focus targets mounted across moves. Only result can be exported.
    private var display: AnnotatedPNG? {
        guard comments, case .comments(let previous, let dark, let draft) = completed,
            previous == style, dark == (scheme == .dark), draft.title == edits.title
        else { return result }
        return rendered
    }
    @State private var problem: String?
    @State private var saving: PNGRenderer.Request?
    @State private var status: String?
    @State private var renderer = PNGRenderer()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text(shot.previewMasks.isEmpty ? "PNG Preview" : "Redacted PNG Preview").font(.title2.bold())
                Spacer()
                if !shot.commentedPins.isEmpty {
                    if comments {
                        FeedbackStylePicker(style: $style).labelsHidden()
                    }
                    Toggle("Include comments", isOn: $comments)
                }
            }
            if comments { controls }
            ZStack {
                if let display {
                    Image(display.image, scale: 1, label: Text("Annotated screenshot"))
                        .resizable()
                        .scaledToFit()
                        .overlay {
                            if let layout = display.layout {
                                FeedbackOverlay(
                                    layout: layout, pins: shot.commentedPins, edits: $edits, ready: result != nil)
                            }
                        }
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
                if let status, result != nil {
                    Label(status, systemImage: "checkmark")
                } else if let image = result?.image {
                    Text("\(image.width) × \(image.height) px").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                if shot.previewMasks.isEmpty {
                    Button("Copy PNG", action: copy)
                        .keyboardShortcut("c").disabled(result == nil)
                }
                Button("Save PNG…", action: save)
                    .keyboardShortcut(.defaultAction).disabled(result == nil)
            }
        }
        .padding(20)
        .frame(minWidth: 660, idealWidth: 820, minHeight: 460, idealHeight: 550)
        .disabled(saving != nil)
        .interactiveDismissDisabled(saving != nil)
        .onDisappear { generation = UUID() }
        .task(id: request) { [request] in await render(request) }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            if style == .card {
                TextField("Screenshot feedback", text: $edits.title)
                    .accessibilityLabel("Card title")
                    .textFieldStyle(.roundedBorder)
            } else {
                Spacer()
            }
            Picker("Margins", selection: $edits.placement) {
                ForEach(FeedbackEdits.Placement.allCases, id: \.self) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.segmented).fixedSize()
            Button("Reset positions", systemImage: "arrow.counterclockwise") { edits.reset() }
                .labelStyle(.iconOnly)
                .help("Reset positions")
                .disabled(edits.moves.isEmpty && edits.placement == .automatic)
        }
    }

    private func render(_ key: PNGRenderer.Request) async {
        let token = UUID()
        generation = token
        if display == nil {
            rendered = nil
            completed = nil
        }
        status = nil
        problem = nil
        do {
            let png = try await renderer.render(shot, request: key)
            try Task.checkCancellation()
            guard request == key, generation == token else { return }
            completed = key
            rendered = png
        } catch {
            guard !Task.isCancelled, generation == token, request == key else { return }
            completed = nil
            rendered = nil
            problem = error.localizedDescription
        }
    }

    private func copy() { deliver(copy: true) }
    private func save() { deliver(copy: false) }

    private func deliver(copy: Bool) {
        guard let result, saving == nil, !model.sharing, !copy || shot.previewMasks.isEmpty else { return }
        let token = generation
        let key = request
        status = nil
        problem = nil
        saving = key
        model.sharing = true
        Task {
            defer {
                saving = nil
                model.sharing = false
            }
            do {
                let url = copy ? nil : await destination()
                guard copy || url != nil else { return }
                try await model.publish(shot) {
                    try Task.checkCancellation()
                    guard generation == token, completed == key else { throw CocoaError(.fileReadUnknown) }
                    if let url {
                        try await result.write(to: url, createParent: FixtureSession.id != nil)
                        status = "Saved"
                    } else {
                        let board = FixtureSession.pasteboard
                        board.clearContents()
                        guard board.setData(result.data, forType: .png) else { throw CocoaError(.fileWriteUnknown) }
                        status = "Copied"
                    }
                }
            } catch {
                problem = "Couldn’t share the PNG. \(error.localizedDescription)"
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
