import SwiftUI

struct CommentBubble: View {
    let editor: EditorSession
    let pinID: UUID

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "bubble.left").foregroundStyle(editor.model.palette.accent)
                .accessibilityHidden(true)
            CommentField(
                editor: editor, pinID: pinID,
                number: editor.model.draft.pins.firstIndex {
                    $0.id == pinID
                }.map { $0 + 1 } ?? 1
            )
            .id(pinID)
            Button("Done", systemImage: "return") { editor.endNote() }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .help("Finish comment")
        }
        .padding(14)
        .frame(width: 254)
        .background(editor.model.palette.surface, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(editor.model.palette.accent, lineWidth: 1) }
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }
}

@MainActor
struct CommentCaret {
    var selection: TextSelection?
    private var pending: (request: Int, note: String)?

    mutating func prepare(for editor: EditorSession) {
        pending = editor.selectedPin.map { (editor.focusRequest, $0.note) }
        selection = nil
    }

    mutating func focusChanged(_ focused: Bool, editor: EditorSession, pinID: UUID) {
        defer { pending = nil }
        guard focused else { return }
        guard let pending else {
            if editor.editingNote != pinID { editor.focus(pinID) }
            return
        }
        // A focus-time write of the same text is harmless. Preserve any intervening edit.
        guard editor.focusRequest == pending.request, editor.editingNote == pinID,
            let pin = editor.selectedPin, pin.id == pinID, pin.note == pending.note
        else { return }
        // AppKit selects the note as the field gains focus. Place the caret afterward.
        selection = TextSelection(insertionPoint: pin.note.endIndex)
    }
}

private struct CommentField: View {
    let editor: EditorSession
    let pinID: UUID
    let number: Int
    @FocusState private var focused: Bool
    @State private var caret = CommentCaret()

    var body: some View {
        let note = Binding(
            get: { editor.model.draft.pins.first { $0.id == pinID }?.note ?? "" },
            set: { editor.type($0, for: pinID) }
        )
        TextField("Add comment…", text: note, selection: $caret.selection, axis: .vertical)
            .lineLimit(1...4)
            .accessibilityLabel("Comment \(number)")
            .textFieldStyle(.plain)
            .focused($focused)
            .onChange(of: focused) {
                caret.focusChanged(focused, editor: editor, pinID: pinID)
            }
            .task(id: editor.focusRequest) {
                // Let AppKit finish dispatching mouse-up and mount the new field first.
                await Task.yield()
                guard !Task.isCancelled, editor.editingNote == pinID, !focused else { return }
                caret.prepare(for: editor)
                focused = true
            }
            .onChange(of: editor.editingNote) {
                if editor.editingNote == nil { focused = false }
            }
            .onSubmit { editor.endNote() }
            .onExitCommand { editor.endNote() }
    }
}

struct EditorComments: View {
    let editor: EditorSession

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Comments").font(.headline).padding(.horizontal, 12)
            if editor.model.draft.pins.isEmpty {
                Label("No comments", systemImage: "bubble.left")
                    .foregroundStyle(.secondary).padding(12)
                Spacer()
            } else {
                list
            }
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 6)
        .frame(width: 224)
        .background(editor.model.palette.surface)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(editor.model.draft.pins.enumerated()), id: \.element.id) { index, pin in
                        let selected = editor.selection == pin.id
                        HStack(alignment: .top, spacing: 10) {
                            Button {
                                editor.focus(pin.id)
                            } label: {
                                PinBadge(number: index + 1, size: 22, selected: selected)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Show pin \(index + 1)")
                            CommentField(editor: editor, pinID: pin.id, number: index + 1)
                                .padding(.top, 3)
                        }
                        .padding(10)
                        .background(
                            editor.model.palette.accent.opacity(selected ? 0.09 : 0), in: .rect(cornerRadius: 8)
                        )
                        .id(pin.id)
                    }
                }
            }
            .onChange(of: editor.selection, initial: true) {
                if let id = editor.selection { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }
}
