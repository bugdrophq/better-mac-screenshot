#if DEBUG
    import SwiftUI

    struct RecordingStage: View {
        @Bindable var demo: RecordingDemo
        @State private var original: DemoScene?

        var body: some View {
            let rect = demo.scene.selection
            GeometryReader { proxy in
                let scale = min(proxy.size.width / 960, proxy.size.height / 560)
                ZStack(alignment: .topLeading) {
                    RecordingCheckout(scene: demo.scene)
                    Rectangle().strokeBorder(.white, lineWidth: 4)
                        .frame(width: rect.width, height: rect.height)
                        .shadow(radius: 2)
                        .offset(x: rect.minX, y: rect.minY)
                    if demo.phase == .recording {
                        RecordingOverlay(ink: demo.ink, time: demo.timestamp, editable: demo.ink.annotating)
                            .frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX, y: rect.minY)
                    }
                    if demo.scene.source == .region && !demo.running {
                        Circle().fill(.white).frame(width: 24, height: 24)
                            .shadow(radius: 3).position(x: rect.maxX, y: rect.maxY)
                    }
                }
                .frame(width: 960, height: 560).contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 2).onChanged { event in
                        guard !demo.running else { return }
                        if original == nil { original = demo.scene }
                        guard var next = original else { return }
                        next.drag(from: event.startLocation, to: event.location)
                        demo.scene = next
                    }.onEnded { _ in original = nil }
                )
                .onTapGesture(coordinateSpace: .local) { demo.interact(at: $0) }
                .onContinuousHover { position in
                    if case .active(let point) = position, rect.contains(point) {
                        demo.pointer = CGPoint(x: point.x - rect.minX, y: point.y - rect.minY)
                    } else {
                        demo.pointer = nil
                    }
                }
                .scaleEffect(scale).position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }.padding(.horizontal, 16)
        }
    }
#endif
