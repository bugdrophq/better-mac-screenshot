#if DEBUG
    import SwiftUI

    /// A deterministic editor target for machines without screen-recording access.
    struct EditorFixture: View {
        static func open(in model: InboxModel) {
            guard FixtureSession.id != nil, ProcessInfo.processInfo.arguments.contains("--sample-editor")
            else { return }
            let renderer = ImageRenderer(content: EditorFixture())
            renderer.scale = 2
            if let image = renderer.cgImage { model.edit(.live(image, region: false)) }
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 22) {
                Label("RIVER    /    TEST CHECKOUT", systemImage: "leaf.fill").foregroundStyle(.green)
                Text("Review your order").font(.system(size: 32, weight: .semibold))
                Divider()
                HStack {
                    Text("Notebook · Driftwood")
                    Spacer()
                    Text("$32.00")
                }
                .font(.title2)
                Text("Delivery in 3–5 days").foregroundStyle(.secondary)
                Divider()
                HStack {
                    Text("Total due today")
                    Spacer()
                    Text("$37.00").bold()
                }
                .font(.title2)
                Text("Continue").foregroundStyle(.white).font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(.blue, in: .rect(cornerRadius: 10))
            }
            .padding(52)
            .frame(width: 740, height: 480)
            .background(.white)
            .environment(\.colorScheme, .light)
        }
    }
#endif

#if DEBUG && FIXTURE_ONLY
    @MainActor
    enum SyntheticCapture {
        static func checkout(in frame: CGRect) -> CGRect {
            CGRect(x: frame.midX - 370, y: frame.midY - 240, width: 740, height: 480)
        }

        static func windows() -> [LiveTarget] {
            NSScreen.screens.compactMap { screen in
                guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
                else { return nil }
                return .window(id, checkout(in: CGDisplayBounds(id)))
            }
        }

        static func image(for target: LiveTarget) async throws -> CGImage {
            switch target {
            case .window:
                return try render(EditorFixture())
            case .region(let display, let rect):
                let frame = CGDisplayBounds(display)
                return try render(
                    desktop(size: frame.size)
                        .offset(x: -rect.minX, y: -rect.minY)
                        .frame(width: rect.width, height: rect.height, alignment: .topLeading)
                        .clipped())
            }
        }

        private static func render(_ view: some View) throws -> CGImage {
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let image = renderer.cgImage else { throw InboxError.image }
            return image
        }

        static func desktop(size: CGSize) -> some View {
            EditorFixture()
                .frame(width: size.width, height: size.height)
                .background(Color.indigo)
        }
    }
#endif
