#if DEBUG
    import SwiftUI

    struct RecordingOverlay: View {
        let ink: RecordingInk
        let time: Int64
        let editable: Bool
        var displayScale: CGFloat = 1

        var body: some View {
            let visible = ink.marks.filter { $0.id != ink.drawing?.id && $0.opacity(at: time) > 0 }
            let draft = ink.drawing
            let selected = editable ? ink.selection : nil
            GeometryReader { proxy in
                Canvas { context, size in
                    for mark in visible {
                        context.opacity = mark.opacity(at: time)
                        draw(mark, selected: selected, context: &context, size: size)
                    }
                    context.opacity = 1
                    if let draft { draw(draft, selected: selected, context: &context, size: size) }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { event in
                        ink.drag(
                            start: unit(event.startLocation, proxy.size), point: unit(event.location, proxy.size),
                            size: proxy.size, time: time)
                    }.onEnded { _ in ink.commit() })
            }
            .allowsHitTesting(editable)
            .clipped()
        }

        private func unit(_ point: CGPoint, _ size: CGSize) -> CGPoint {
            CGPoint(x: min(1, max(0, point.x / max(1, size.width))), y: min(1, max(0, point.y / max(1, size.height))))
        }

        private func draw(_ mark: RecordingMark, selected: UUID?, context: inout GraphicsContext, size: CGSize) {
            let points = mark.points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
            guard let start = points.first, let end = points.last else { return }
            let radius = 16 * displayScale
            let ring = CGRect(x: start.x - radius, y: start.y - radius, width: radius * 2, height: radius * 2)
            var path = Path()
            switch mark.tool {
            case .pin:
                context.fill(Path(ellipseIn: ring), with: .color(.red))
                let label = Text(String(mark.number ?? 0)).font(.system(size: radius, weight: .bold)).foregroundStyle(
                    .white)
                context.draw(label, at: start)
            case .click: path.addEllipse(in: ring)
            case .box:
                path.addRect(
                    CGRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y).standardized)
            case .arrow:
                path.move(to: start)
                path.addLine(to: end)
                let angle = atan2(end.y - start.y, end.x - start.x)
                for offset in [-0.55, 0.55] {
                    path.move(to: end)
                    path.addLine(
                        to: CGPoint(x: end.x - radius * cos(angle + offset), y: end.y - radius * sin(angle + offset)))
                }
            default: path.addLines(points)
            }
            let color: Color = mark.tool == .click ? .orange : .red
            context.stroke(
                path, with: .color(color),
                style: StrokeStyle(
                    lineWidth: 4 * displayScale,
                    lineCap: .round, lineJoin: .round))
            if selected == mark.id {
                let handle = CGRect(x: end.x - 6, y: end.y - 6, width: 12, height: 12)
                context.stroke(Path(ellipseIn: mark.tool == .pin ? ring : handle), with: .color(.blue), lineWidth: 3)
            }
        }
    }
#endif
