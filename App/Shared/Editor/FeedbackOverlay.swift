import SwiftUI

/// Hit targets use the exact frames returned with the displayed bitmap.
struct FeedbackOverlay: View {
    let layout: FeedbackLayout
    let pins: [Shot.Pin]
    @Binding var edits: FeedbackEdits
    let ready: Bool
    @FocusState private var focused: UUID?
    @GestureState private var drag: Drag?
    @State private var hovered: UUID?

    private struct Drag {
        let id: UUID
        let offset: CGSize
    }

    var body: some View {
        GeometryReader { proxy in
            let zoom = proxy.size.width / layout.canvas.width
            ForEach(layout.items, id: \.id) { item in
                let active = drag?.id == item.id
                let rect = item.frame
                RoundedRectangle(cornerRadius: 8)
                    .fill(active ? Color.accentColor.opacity(0.15) : .clear)
                    .strokeBorder(.tint, lineWidth: active || hovered == item.id ? 2 : 0)
                    .frame(width: rect.width * zoom, height: rect.height * zoom)
                    .contentShape(.rect)
                    .focusable()
                    .focused($focused, equals: item.id)
                    .onTapGesture { focused = item.id }
                    .onMoveCommand { direction in move(item, direction) }
                    .onHover { inside in hovered = inside ? item.id : nil }
                    .gesture(dragGesture(for: item, zoom: zoom))
                    .position(x: rect.midX * zoom, y: rect.midY * zoom)
                    .offset(active ? drag?.offset ?? .zero : .zero)
                    .help("Drag between margins or use arrow keys to move")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Comment \(item.number). \(pins[item.number - 1].note)")
                    .accessibilityValue(rect.midX < layout.source.midX ? "Left margin" : "Right margin")
                    .accessibilityActions {
                        Button("Move left") { move(item, .left) }
                        Button("Move right") { move(item, .right) }
                        Button("Move up") { move(item, .up) }
                        Button("Move down") { move(item, .down) }
                    }
            }
        }
    }

    private func dragGesture(for item: FeedbackLayout.Item, zoom: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .updating($drag) { value, state, _ in
                state = Drag(id: item.id, offset: value.translation)
            }
            .onEnded { value in
                guard ready, zoom > 0 else { return }
                let target = CGPoint(
                    x: item.frame.midX + value.translation.width / zoom,
                    y: item.frame.midY + value.translation.height / zoom)
                edits.move(item, to: target, in: layout)
            }
    }

    private func move(_ item: FeedbackLayout.Item, _ direction: MoveCommandDirection) {
        guard ready else { return }
        switch direction {
        case .up, .down:
            edits.reorder(item, earlier: direction == .up, in: layout)
        case .left, .right:
            let target = direction == .left ? layout.source.minX : layout.source.maxX
            edits.move(item, to: CGPoint(x: target, y: item.frame.midY), in: layout)
        @unknown default: break
        }
    }
}
