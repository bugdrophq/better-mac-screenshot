import SwiftUI

struct EditorCanvas: View {
    @Environment(\.displayScale) private var backing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let editor: EditorSession

    private var viewport: EditorViewport { editor.viewport }
    private var model: CaptureModel { editor.model }
    private var preview: Shot {
        var shot = model.draft
        if editor.hasSafeBase { shot.image = editor.previewBase }
        if let mark = editor.preview { shot.marks.append(mark) }
        return shot
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                ShotArtwork(shot: preview, scale: viewport.scale, interactive: true, selected: editor.selection) {
                    editor.focus($0)
                }
                .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                .offset(x: viewport.origin.x, y: viewport.origin.y)
                RedactionOverlay(editor: editor)
                if let mark = editor.selectedMark { selection(mark) }
                CanvasInput(editor: editor)
                    .frame(width: size.width, height: size.height)
                    .accessibilityLabel("Annotation canvas")
                    .accessibilityAction(named: "Add pin at center") {
                        editor.addPin(at: viewport.pixel(viewport.center))
                    }
                if !model.inspector, let id = editor.editingNote, let pin = editor.selectedPin {
                    CommentBubble(editor: editor, pinID: id)
                        .position(bubblePosition(pin, size: size))
                        .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
            .animation(reduceMotion || model.reduce ? nil : .easeOut(duration: 0.12), value: editor.editingNote)
            .onChange(of: size, initial: true) { resize(size) }
            .onChange(of: backing) { resize(size) }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
                editor.interrupt()
            }
            .onDisappear { editor.interrupt() }
        }
    }

    private func resize(_ size: CGSize) {
        editor.interrupt()
        editor.viewport.resize(size, backing: backing)
    }

    private func bubblePosition(_ pin: Shot.Pin, size: CGSize) -> CGPoint {
        let point = viewport.display(pin.position)
        return CGPoint(
            x: min(size.width - 136, max(136, point.x)),
            y: min(size.height - 60, max(60, point.y + (point.y > size.height / 2 ? -80 : 80)))
        )
    }

    private func selection(_ mark: Shot.Mark) -> some View {
        Canvas { context, _ in
            let points = mark.handles.map(viewport.display)
            if points.isEmpty, let dot = mark.points.first {
                let center = viewport.display(dot)
                let radius = (mark.thickness ?? 3) * viewport.scale / 2 + 4
                let ring = CGRect(origin: center, size: .zero).insetBy(dx: -radius, dy: -radius)
                context.stroke(Path(ellipseIn: ring), with: .color(model.palette.accent), lineWidth: 2)
            }
            if points.count == 4 {
                var outline = Path()
                outline.addLines(points)
                outline.closeSubpath()
                context.stroke(outline, with: .color(.white), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            for point in points {
                let rect = CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10)
                let circle = Path(ellipseIn: rect)
                context.fill(circle, with: .color(model.palette.surface))
                context.stroke(circle, with: .color(model.palette.accent), lineWidth: 2)
            }
        }
        .allowsHitTesting(false)
    }
}
