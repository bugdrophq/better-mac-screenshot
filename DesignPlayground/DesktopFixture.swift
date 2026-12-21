import SwiftUI

/// The desktop and any crops in the editor share this fixed coordinate space.
struct DesktopFixture: View {
    static let size = CGSize(width: 900, height: 500)
    static let bounds = CGRect(origin: .zero, size: size)
    static let backToFront: [Shot.Page] = [.payment, .receipt, .checkout]

    nonisolated static func frame(for page: Shot.Page) -> CGRect {
        switch page {
        case .checkout: CGRect(x: 244, y: 197, width: 428, height: 270)
        case .payment: CGRect(x: 44, y: 60, width: 390, height: 246)
        case .receipt: CGRect(x: 513, y: 85, width: 344, height: 217)
        }
    }

    static func hit(_ point: CGPoint) -> Shot.Page? {
        backToFront.last { frame(for: $0).contains(point) }
    }

    static func region(_ value: DragGesture.Value) -> CGRect? {
        let offset = value.translation
        guard max(abs(offset.width), abs(offset.height)) > 4 else { return nil }
        return CGRect(origin: value.startLocation, size: offset).standardized.integral.intersection(bounds)
    }

    var body: some View {
        ZStack(alignment: .top) {
            wallpaper
            menu
            ForEach(Self.backToFront, id: \.self) { page in
                let rect = Self.frame(for: page)
                Self.window(page)
                    .shadow(color: .black.opacity(0.28), radius: 16, y: 9)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .light)
        .clipped()
    }

    static func window(_ page: Shot.Page) -> some View {
        let rect = frame(for: page)
        return CheckoutFixture(page: page)
            .scaleEffect(x: rect.width / Shot.fullSize.width, y: rect.height / Shot.fullSize.height)
            .frame(width: rect.width, height: rect.height)
    }

    private var menu: some View {
        HStack(spacing: 19) {
            Image(systemName: "mountain.2.fill")
            Text("Summit").bold()
            Text("File")
            Text("Edit")
            Text("View")
            Spacer()
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Text("10:42 AM")
        }
        .font(.system(size: 13))
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .frame(height: 30)
        .background(.black.opacity(0.24))
    }

    private var wallpaper: some View {
        LinearGradient(
            colors: [Color(rgb: 0x52699B), Color(rgb: 0xCBABBE), Color(rgb: 0xF9C9A7)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
        .overlay {
            Canvas { context, size in
                for (index, tint) in [0x7D7CA1, 0x555B86, 0x344266, 0x213251].enumerated() {
                    let height = 190 + Double(index) * 69
                    let offset = Double(index) * 33
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: height - 25))
                    path.addCurve(
                        to: CGPoint(x: size.width, y: height - 100 + offset),
                        control1: CGPoint(x: 220, y: height + 200 - offset),
                        control2: CGPoint(x: 530, y: height - 230 + offset)
                    )
                    path.addLine(to: CGPoint(x: size.width, y: size.height))
                    path.addLine(to: CGPoint(x: 0, y: size.height))
                    path.closeSubpath()
                    context.fill(path, with: .color(Color(rgb: tint)))
                }
            }
        }
    }
}
