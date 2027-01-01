#if DEBUG
    import SwiftUI

    struct RecordingCheckout: View {
        let scene: DemoScene

        var body: some View {
            ZStack {
                LinearGradient(colors: [.indigo, .teal], startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(spacing: 0) {
                    HStack(spacing: 9) {
                        ForEach([Color.red, .orange, .green], id: \.self) {
                            Circle().fill($0).frame(width: 13, height: 13)
                        }
                        Spacer()
                        Text("RIVER   /   CHECKOUT").font(.system(size: 16, weight: .bold)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 25).frame(height: 52).background(.quaternary)
                    VStack(alignment: .leading, spacing: 18) {
                        Text(scene.fee ? "Confirm your order" : "Review your order").font(
                            .system(size: 34, weight: .bold))
                        Divider()
                        row("Driftwood notebook", "$32.00")
                        row("Delivery · 3–5 days", scene.fee ? "$5.00" : "Free")
                            .foregroundStyle(scene.fee ? Color.red : .teal)
                        Divider()
                        row("Total due today", scene.fee ? "$37.00" : "$32.00").bold()
                        Spacer(minLength: 0)
                        Text(scene.fee ? "Back to basket" : "Continue to payment")
                            .font(.system(size: 21, weight: .semibold)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52)
                            .background(Color(red: 0.05, green: 0.32, blue: 0.29), in: .rect(cornerRadius: 12))
                    }.padding(32)
                }
                .frame(width: 656, height: 432).background(.white, in: .rect(cornerRadius: 18))
                .clipShape(.rect(cornerRadius: 18)).shadow(color: .black.opacity(0.2), radius: 18, y: 8)
                .position(x: scene.window.midX, y: scene.window.midY)
            }
            .frame(width: 960, height: 560).foregroundStyle(.black).environment(\.colorScheme, .light)
        }

        private func row(_ label: String, _ amount: String) -> some View {
            HStack {
                Text(label)
                Spacer()
                Text(amount).monospacedDigit()
            }.font(.system(size: 23, weight: .medium))
        }

        func render() -> CGImage? {
            let renderer = ImageRenderer(content: self)
            renderer.scale = 1
            return renderer.cgImage?.cropping(to: scene.selection)
        }
    }
#endif
