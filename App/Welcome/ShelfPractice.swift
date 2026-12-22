import SwiftUI

struct ShelfPractice: View {
    let shot: Shot
    let finish: () -> Void
    @Environment(CaptureModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @GestureState private var drag: DragGesture.Value?
    @State private var target = CGRect.zero
    @State private var attached = false
    private var palette: Palette { model.palette }
    private var hovering: Bool { drag.map { target.contains($0.location) } ?? false }

    var body: some View {
        VStack(spacing: 28) {
            Text(attached ? "Attached to draft" : "Drag from the shelf")
                .font(.title.bold())
            HStack(spacing: 64) {
                shelf.zIndex(1)
                draft
            }
            .coordinateSpace(name: "practice")
            .animation(reduce || model.reduce ? nil : .easeOut(duration: 0.16), value: attached)
            Button(attached ? "Done" : "Back to sample", action: finish)
                .primaryAction(palette)
                .keyboardShortcut(.cancelAction)
        }
    }

    private var shelf: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Shelf", systemImage: "tray.fill").font(.headline)
                Spacer()
                if GlobalShortcut.shelf.active {
                    Text(GlobalShortcut.shelf.chord.display).foregroundStyle(palette.muted)
                }
            }
            SampleThumbnail(shot: shot, width: 174, height: 112)
                .clipShape(.rect(cornerRadius: 8))
                .contentShape(.rect)
                .overlay {
                    if drag != nil {
                        RoundedRectangle(cornerRadius: 8).fill(palette.surface.opacity(0.6))
                    }
                }
                .overlay {
                    if let drag {
                        SampleThumbnail(shot: shot, width: 150, height: 96)
                            .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
                            .offset(drag.translation)
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 4, coordinateSpace: .named("practice"))
                        .updating($drag) { value, state, _ in state = value }
                        .onEnded { value in
                            if target.contains(value.location) { attached = true }
                        }
                )
                .accessibilityHidden(true)
            Button(attached ? "Remove attachment" : "Attach screenshot") { attached.toggle() }
                .frame(maxWidth: .infinity)
        }
        .frame(width: 174).padding(16)
        .background(palette.surface, in: .rect(cornerRadius: 18))
        .shadow(color: .black.opacity(0.1), radius: 14, y: 7)
    }

    private var draft: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Practice draft", systemImage: "envelope").font(.headline)
            Divider()
            Text(shot.pins.first?.note ?? "Checkout feedback").lineLimit(2)
                .frame(height: 34, alignment: .topLeading)
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(palette.accent.opacity(hovering ? 0.15 : 0.04))
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        hovering ? palette.accent : palette.muted.opacity(0.5),
                        style: StrokeStyle(lineWidth: hovering ? 2 : 1, dash: [5, 4]))
                if attached {
                    HStack(spacing: 12) {
                        SampleThumbnail(shot: shot, width: 114, height: 72)
                        Label("Checkout.png", systemImage: "checkmark.circle.fill")
                    }
                } else {
                    Label(hovering ? "Release to attach" : "Drop screenshot here", systemImage: "paperclip")
                }
            }
            .frame(width: 304, height: 118)
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named("practice"))
            } action: {
                target = $0
            }
        }
        .frame(width: 304)
        .padding(22)
        .background(palette.surface, in: .rect(cornerRadius: 16))
        .shadow(color: .black.opacity(0.06), radius: 9, y: 4)
    }
}
