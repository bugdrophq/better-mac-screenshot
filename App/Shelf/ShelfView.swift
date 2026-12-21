import SwiftUI

struct ShelfView: View {
    let model: InboxModel
    private var shelf: ShelfController { model.shelf }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 14) {
                Label("Recent", systemImage: "tray.full.fill")
                    .font(.headline).foregroundStyle(model.palette.accent)
                    .labelStyle(.titleAndIcon)
                Spacer()
                Button("Open Inbox", systemImage: "square.grid.2x2") { shelf.showInbox() }
                    .help("Open Inbox")
                Button(shelf.pinned ? "Unpin" : "Keep open", systemImage: shelf.pinned ? "pin.fill" : "pin") {
                    shelf.pinned.toggle()
                }
                .foregroundStyle(shelf.pinned ? model.palette.accent : model.palette.muted)
                .help(shelf.pinned ? "Unpin" : "Keep open after a drop")
                Button("Hide shelf", systemImage: "xmark") { shelf.hide() }.help("Hide shelf")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .disabled(model.sharing)
            .padding(.horizontal, 8)
            .frame(height: 30)
            .overlay {
                Capsule().fill(model.palette.muted.opacity(0.45)).frame(width: 44, height: 5)
                    .frame(width: 126, height: 28)
                    .overlay { ShelfGrip(controller: shelf) }
                    .help("Move shelf")
            }
            if model.snapshot.captures.isEmpty && model.snapshot.reports.isEmpty {
                Label("No saved screenshots", systemImage: "photo")
                    .foregroundStyle(model.palette.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                inventory
            }
        }
        .padding(12)
        .background(model.palette.surface, in: .rect(cornerRadius: 20))
        .foregroundStyle(model.palette.ink)
        .tint(model.palette.accent)
    }

    private var inventory: some View {
        HStack(spacing: 8) {
            if !model.snapshot.captures.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 10) {
                        ForEach(model.snapshot.captures) { item in
                            ShelfShot(model: model, item: item)
                                .id(item.revision)
                        }
                    }
                }
            }
            if !model.snapshot.reports.isEmpty {
                Divider().padding(.vertical, 6)
                ShelfReports(model: model)
            }
        }
    }
}

private struct ShelfGrip: NSViewRepresentable {
    let controller: ShelfController

    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) { view.controller = controller }

    final class Handle: NSView {
        weak var controller: ShelfController?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { controller?.move(with: event) }
    }
}
