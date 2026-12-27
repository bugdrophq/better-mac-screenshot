import SwiftUI

struct RedactionControls: View {
    let editor: EditorSession
    private var draft: Shot { editor.model.draft }

    private var visible: Bool {
        editor.redacting || !draft.masks.isEmpty || draft.redactionInterrupted || editor.lastMaskRemoved
    }

    var body: some View {
        if editor.canRedact && visible {
            HStack(spacing: 10) {
                Image(systemName: "rectangle.fill").accessibilityHidden(true)
                if draft.redactionInterrupted {
                    Text("Redaction interrupted. Draw again or cancel it.")
                    Spacer()
                    Button("Cancel redaction") {
                        editor.model.draft.redactionInterrupted = false
                        editor.choose(.select)
                    }
                } else if editor.redacting {
                    Text("Drag to cover pixels. Press Return to add a rectangle at the center.")
                    Spacer()
                    Button("Add at Center") { editor.addCenteredMask() }
                } else if draft.masks.isEmpty {
                    Text("No redactions left. The original pixels are visible.")
                    Spacer()
                    Button("Dismiss") { editor.lastMaskRemoved = false }
                } else {
                    maskMenu
                    status
                }
            }
            .font(.callout)
            .padding(.horizontal, 16)
            .frame(minHeight: 42)
            .background(editor.model.palette.surface)
            .disabled(editor.interaction != nil)
        }
    }

    @ViewBuilder private var status: some View {
        if editor.checked == nil || editor.checked != editor.validationKey {
            Text("Checking annotations…")
            Spacer()
        } else if let id = editor.conflicts.first {
            let mark = draft.marks.first { $0.id == id }
            let label = mark.map { $0.tool.rawValue.lowercased() } ?? "pin"
            let count = editor.conflicts.count
            Text(count == 1 ? "This \(label) overlaps a redaction." : "\(count) annotations overlap redactions.")
            Spacer()
            Button("Move") { editor.moveConflict(id) }
                .help("Select the \(label), then drag it or use the arrow keys")
            Button(mark == nil ? "Remove Pin & Note" : "Remove", role: .destructive) {
                editor.moveConflict(id)
                editor.deleteSelection()
            }
        } else {
            Text(
                draft.revision == nil
                    ? "Ready to redact. Check comments and titles separately."
                    : "Save redactions before sharing this screenshot.")
            Spacer()
        }
    }

    private var maskMenu: some View {
        Menu {
            ForEach(Array(draft.masks.enumerated()), id: \.element.id) { index, mask in
                Button("Select redaction \(index + 1)") { editor.selectMask(mask) }
            }
            if editor.selectedMask != nil {
                Divider()
                Button("Move with arrow keys") { editor.resizeCorner = nil }
                let names = ["Top left", "Top right", "Bottom right", "Bottom left"]
                ForEach(names.indices, id: \.self) { index in
                    Button("Resize \(names[index].lowercased())") { editor.resizeCorner = index }
                }
                Button("Delete Redaction") { editor.deleteSelection() }
            }
        } label: {
            if let corner = editor.resizeCorner, editor.selectedMask != nil {
                Text("Resize corner \(corner + 1)")
            } else {
                Text(draft.masks.count == 1 ? "1 redaction" : "\(draft.masks.count) redactions")
            }
        }
        .fixedSize()
        .help("Select or resize a redaction. Shift–arrow moves ten pixels.")
    }
}

struct RedactionOverlay: View {
    let editor: EditorSession

    var body: some View {
        let draft = editor.model.draft
        let view = editor.viewport
        let selected = editor.selection
        let corner = editor.resizeCorner
        let highlighted = Set(editor.conflicts)
        let proposed = editor.provisionalMask
        let pending = editor.hasSafeBase ? [] : draft.masks.map(\.rect)
        Canvas { context, _ in
            let transform = CGAffineTransform(translationX: view.origin.x, y: view.origin.y)
                .scaledBy(x: view.scale, y: view.scale)
            for rect in pending + [proposed].compactMap({ $0 }) {
                let box = rect.applying(transform).integral
                context.fill(Path(box), with: .color(.black), style: FillStyle(antialiased: false))
            }
            for mark in draft.marks where highlighted.contains(mark.id) {
                let stroke = Path(mark.path()).applying(transform)
                context.stroke(stroke, with: .color(.orange), style: StrokeStyle(lineWidth: 3, dash: [6, 2]))
            }
            for pin in draft.pins where highlighted.contains(pin.id) {
                let point = view.display(pin.position)
                let ring = CGRect(origin: point, size: .zero).insetBy(dx: -16, dy: -16)
                context.stroke(Path(ellipseIn: ring), with: .color(.orange), lineWidth: 3)
            }
            if let mask = draft.masks.first(where: { $0.id == selected }) {
                context.stroke(Path(mask.rect.applying(transform)), with: .color(.white), lineWidth: 1)
                for (index, handle) in mask.handles.enumerated() {
                    let box = CGRect(origin: view.display(handle), size: .zero).insetBy(dx: -5, dy: -5)
                    context.fill(Path(box), with: .color(index == corner ? .orange : .white))
                    context.stroke(Path(box), with: .color(.black), lineWidth: 1)
                }
            }
        }
        .transaction { $0.animation = nil }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
