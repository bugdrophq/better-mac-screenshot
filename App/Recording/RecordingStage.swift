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
                    if demo.scene.source == .region {
                        Circle().fill(.white).frame(width: 24, height: 24)
                            .shadow(radius: 3).position(x: rect.maxX, y: rect.maxY)
                    }
                }
                .frame(width: 960, height: 560).contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2).onChanged { event in
                        if original == nil { original = demo.scene }
                        guard var next = original else { return }
                        next.drag(from: event.startLocation, to: event.location)
                        demo.scene = next
                    }.onEnded { _ in original = nil }
                )
                .disabled(demo.phase != .ready)
                .scaleEffect(scale).position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }.padding(.horizontal, 16)
        }
    }
#endif
