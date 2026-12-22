import SwiftUI

struct WelcomeArtwork: View {
    @Environment(CaptureModel.self) private var model
    @State private var start = Date.now

    var body: some View {
        let palette = model.palette
        ZStack {
            Ellipse()
                .fill(
                    .radialGradient(
                        colors: [palette.accent.opacity(0.18), .clear], center: .center,
                        startRadius: 15, endRadius: 140)
                )
                .frame(width: 430, height: 285)
            window
            HStack(spacing: 8) {
                PinBadge(number: 1, size: 24, selected: false)
                Text("Monthly or yearly?").fontWeight(.medium)
            }
            .padding(9).padding(.trailing, 5)
            .background(palette.surface, in: .rect(cornerRadius: 13))
            .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(palette.accent.opacity(0.4)) }
            .shadow(color: .black.opacity(0.13), radius: 8, y: 5)
            .offset(x: 112, y: 42)
            Image(systemName: "cursorarrow").font(.title)
                .foregroundStyle(palette.ink).shadow(color: palette.surface, radius: 1)
                .offset(x: 35, y: 77)
        }
        .frame(width: 440, height: 218)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("A pin on a $49 plan asks whether the price is monthly or yearly.")
    }

    private var window: some View {
        let palette = model.palette
        return VStack(spacing: 0) {
            HStack(spacing: 5) {
                ForEach(0..<3) { _ in Circle().fill(palette.muted.opacity(0.3)).frame(width: 7) }
                Spacer()
                Image(systemName: "lock.fill").font(.caption)
            }
            .foregroundStyle(palette.muted).padding(12)
            Divider()
            HStack(spacing: 14) {
                Image(systemName: "mountain.2.fill")
                    .font(.title).foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(
                        LinearGradient(
                            colors: [.indigo, .blue, .cyan],
                            startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: .rect(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 6) {
                    Text("Summit Pro").font(.headline)
                    Text("1 workspace").foregroundStyle(palette.muted)
                }
                Spacer()
                Text("$49").font(.title2.bold())
            }
            .padding(20)
            Capsule().fill(palette.ink.opacity(0.09)).frame(height: 20)
                .padding(.horizontal, 20).padding(.bottom, 20)
        }
        .frame(width: 276)
        .background(palette.surface, in: .rect(cornerRadius: 14))
        .overlay { CaptureBoundary(radius: 14, start: start) }
        .shadow(color: .black.opacity(0.09), radius: 12, y: 8)
        .offset(x: -22, y: -8)
    }
}
