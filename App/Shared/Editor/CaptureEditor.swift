import SwiftUI

struct CaptureEditor: View {
    @Environment(CaptureModel.self) private var studio
    let save: () -> Void
    let discard: () -> Void
    var practice = false

    var body: some View {
        EditorWorkspace(model: studio, save: save, discard: discard, practice: practice)
            .id(studio.draft.id)
    }
}

private struct EditorWorkspace: View {
    @State private var editor: EditorSession
    @State private var exporting: Shot?
    @State private var exportFailure: String?
    let save: () -> Void
    let discard: () -> Void
    let practice: Bool
    private var model: CaptureModel { editor.model }
    private var palette: Palette { model.palette }

    init(model: CaptureModel, save: @escaping () -> Void, discard: @escaping () -> Void, practice: Bool) {
        self.practice = practice
        let session = EditorSession(model: model)
        #if !PLAYGROUND
            session.canRedact = !practice && model is InboxModel && model.draft.image != nil
        #endif
        _editor = State(initialValue: session)
        self.save = save
        self.discard = discard
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HStack(spacing: 0) {
                EditorCanvas(editor: editor)
                if model.inspector { EditorComments(editor: editor) }
            }
            RedactionControls(editor: editor)
            toolbar
        }
        .task(id: editor.validationKey) { await editor.validateMasks() }
        .sheet(item: $exporting) { PNGPreview(shot: $0, model: model) }
        .alert(
            "Couldn’t export",
            isPresented: Binding(
                get: { exportFailure != nil }, set: { if !$0 { exportFailure = nil } }
            )
        ) {
            Button("OK") { exportFailure = nil }
        } message: {
            Text(exportFailure ?? "")
        }
        .disabled(model.sharing)
        .onExitCommand {
            #if PLAYGROUND
                editor.escape(discard: {})
            #else
                editor.escape(discard: discard)
            #endif
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button("Zoom out", systemImage: "minus.magnifyingglass") { zoom(0.8) }
                .keyboardShortcut("-")
            Menu {
                Button("Fit") { editor.viewport.fit() }.keyboardShortcut("0")
                Button("Actual Pixels") { actual() }.keyboardShortcut("1")
                Divider()
                ForEach([25, 50, 100, 200, 400], id: \.self) { percent in
                    Button("\(percent)%") {
                        editor.viewport.zoom(to: CGFloat(percent) / 100 / editor.viewport.backing)
                    }
                }
            } label: {
                let percent = Int((editor.viewport.scale * editor.viewport.backing * 100).rounded())
                Text(editor.viewport.fitting ? "Fit · \(percent)%" : "\(percent)%").monospacedDigit()
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            Button("Zoom in", systemImage: "plus.magnifyingglass") { zoom(1.25) }
                .keyboardShortcut("=")
            Button("Fit") { editor.viewport.fit() }
                .accessibilityAddTraits(editor.viewport.fitting ? .isSelected : [])
                .help("Fit to window (⌘0)")
            Spacer()
            if editor.canRedact {
                Button {
                    if editor.redacting { editor.choose(.select) } else { editor.redact() }
                } label: {
                    Label("Redact", systemImage: "rectangle.fill")
                        .labelStyle(.titleAndIcon)
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(palette.accent.opacity(editor.redacting ? 0.2 : 0.06), in: .capsule)
                }
                .help("Redact (X)")
                .accessibilityAddTraits(editor.redacting ? .isSelected : [])
                .disabled(editor.interaction != nil)
            }
            if !practice, model.draft.image != nil {
                Button(model.draft.masks.isEmpty ? "Export PNG…" : "Export Redacted PNG…", action: export)
                    .labelStyle(.titleOnly)
                    .disabled(!editor.canDeliver || (!model.draft.masks.isEmpty && model.draft.revision != nil))
                    .keyboardShortcut("e")
            }
            Button("Comments", systemImage: "sidebar.right") { model.inspector.toggle() }
                .foregroundStyle(model.inspector ? palette.accent : palette.ink)
                .keyboardShortcut("i", modifiers: [.command, .option])
                .accessibilityAddTraits(model.inspector ? .isSelected : [])
                .help(model.inspector ? "Hide comments (⌥⌘I)" : "Show comments (⌥⌘I)")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
        .frame(height: 44)
        .background(palette.surface)
    }

    private func export() {
        guard !model.sharing, editor.canDeliver else { return }
        editor.endNote()
        let draft = model.draft
        model.sharing = true
        Task {
            defer { model.sharing = false }
            do {
                let output = try await PNGRenderer().prepareExport(draft)
                try await model.publish(output) { exporting = output }
            } catch { exportFailure = error.localizedDescription }
        }
    }

    private func actual() { editor.viewport.zoom(to: 1 / editor.viewport.backing) }
    private func zoom(_ factor: CGFloat) { editor.viewport.zoom(to: editor.viewport.scale * factor) }

    private var toolbar: some View {
        HStack(spacing: 8) {
            ForEach(CaptureModel.Tool.allCases, id: \.self) { tool in
                Button {
                    editor.choose(tool)
                } label: {
                    Image(systemName: tool.icon)
                        .frame(width: 30, height: 30)
                        .contentShape(.rect)
                }
                .accessibilityLabel(tool.rawValue)
                .help("\(tool.rawValue) (\(tool.key.uppercased()))")
                .background(
                    palette.accent.opacity(!editor.redacting && model.tool == tool ? 0.14 : 0),
                    in: .rect(cornerRadius: 7)
                )
                .foregroundStyle(!editor.redacting && model.tool == tool ? palette.accent : palette.ink)
                .accessibilityAddTraits(!editor.redacting && model.tool == tool ? .isSelected : [])
            }
            styles
            Divider().frame(height: 18)
            history
            Button("Delete selection", systemImage: "trash") { editor.deleteSelection() }
                .disabled(editor.selection == nil)
                .help("Delete selected annotation")
            Divider().frame(height: 18)
            Button("Discard", action: discard)
            Button(practice ? "Save sample" : "Save") {
                editor.endNote()
                if editor.canDeliver { save() }
            }
            .disabled(!editor.canDeliver)
            .keyboardShortcut("s")
            .primaryAction(palette)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(10)
        .background(palette.surface, in: .rect(cornerRadius: model.floating ? 14 : 0))
        .shadow(color: .black.opacity(0.09), radius: 10, y: 4)
        .padding(.bottom, model.floating ? 16 : 0)
        .disabled(editor.interaction != nil)
    }

    @ViewBuilder private var history: some View {
        if editor.editingNote == nil {
            undo.keyboardShortcut("z")
            redo.keyboardShortcut("z", modifiers: [.command, .shift])
        } else {
            undo
            redo
        }
    }

    private var undo: some View {
        Button("Undo", systemImage: "arrow.uturn.backward") { editor.undo() }
            .disabled(!editor.canUndo).help("Undo (⌘Z)")
    }

    private var redo: some View {
        Button("Redo", systemImage: "arrow.uturn.forward") { editor.redo() }
            .disabled(!editor.canRedo).help("Redo (⇧⌘Z)")
    }

    private var styles: some View {
        Menu {
            Section("Stroke color") {
                ForEach(Ink.allCases, id: \.self) { ink in
                    Button {
                        editor.style(ink: ink)
                    } label: {
                        Label(
                            String(describing: ink).capitalized,
                            systemImage: ink == editor.ink ? "checkmark.circle.fill" : "circle.fill"
                        )
                        .foregroundStyle(ink.color)
                    }
                }
            }
            Section("Stroke width") {
                ForEach([3, 5, 9], id: \.self) { width in
                    Button {
                        editor.style(width: CGFloat(width))
                    } label: {
                        Label(
                            "\(width) px",
                            systemImage: editor.thickness == CGFloat(width) ? "checkmark" : "line.diagonal")
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Capsule()
                    .fill(editor.ink.color)
                    .overlay { Capsule().strokeBorder(palette.ink.opacity(0.25), lineWidth: 0.5) }
                    .frame(width: 20, height: editor.thickness)
                Text("\(Int(editor.thickness))").monospacedDigit()
                Image(systemName: "chevron.down").font(.caption).accessibilityHidden(true)
            }
            .frame(height: 30)
            .contentShape(.rect)
        }
        .accessibilityLabel("Stroke color and width")
        .accessibilityValue("\(String(describing: editor.ink)), \(Int(editor.thickness)) pixels")
        .help("Stroke color and width")
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
    }
}
