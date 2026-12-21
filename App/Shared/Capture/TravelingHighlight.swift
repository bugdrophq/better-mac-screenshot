import SwiftUI

struct TravelingHighlight: View {
    let progress: Double
    let radius: CGFloat
    let palette: Palette
    let motion: CaptureModel.Motion
    let line: Double
    let glow: Double

    var body: some View {
        Canvas { context, size in
            let path = Path(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4), cornerRadius: radius)
            let count = motion == .twin ? 2 : 1
            for index in 0..<count {
                let center = (progress + Double(index) * 0.5).truncatingRemainder(dividingBy: 1)
                drawHighlight(path, center: center, context: &context)
            }
        }
        .padding(-4)
        .shadow(color: palette.accent.opacity(0.85), radius: glow)
        .opacity(motion == .sweep ? min(1, (1 - progress) * 12) : 1)
    }

    private func drawHighlight(_ path: Path, center: Double, context: inout GraphicsContext) {
        let halfLength = motion == .twin ? 0.065 : 0.1
        for band in 1...12 {
            let reach = halfLength * Double(band) / 12
            let start = center - reach
            let end = center + reach
            var segment = path.trimmedPath(from: max(start, 0), to: min(end, 1))
            if start < 0 { segment.addPath(path.trimmedPath(from: 1 + start, to: 1)) }
            if end > 1 { segment.addPath(path.trimmedPath(from: 0, to: end - 1)) }
            context.stroke(segment, with: .color(palette.light.opacity(0.18)), lineWidth: line + 1)
        }
    }
}
