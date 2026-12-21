import SwiftUI

struct ShotArtwork: View {
    let shot: Shot
    let scale: CGFloat
    var interactive = false
    var selected: UUID?
    var select: (UUID) -> Void = { _ in }

    @ViewBuilder private var source: some View {
        if let image = shot.image {
            Image(decorative: image, scale: 1)
                .resizable()
                .frame(width: shot.crop.width, height: shot.crop.height)
        } else {
            #if PLAYGROUND
                if shot.desktopRegion {
                    DesktopFixture()
                } else {
                    CheckoutFixture(page: shot.page)
                }
            #endif
        }
    }

    var body: some View {
        source
            .offset(x: -shot.crop.minX, y: -shot.crop.minY)
            .frame(width: shot.crop.width, height: shot.crop.height, alignment: .topLeading)
            .clipped()
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: shot.crop.width * scale, height: shot.crop.height * scale, alignment: .topLeading)
            .overlay {
                Canvas { context, _ in
                    for mark in shot.marks {
                        draw(mark, context: &context)
                    }
                }
                .allowsHitTesting(false)
            }
            .overlay {
                ForEach(Array(shot.pins.enumerated()), id: \.element.id) { index, pin in
                    badge(for: pin, number: index + 1)
                }
            }
    }

    private func badge(for pin: Shot.Pin, number: Int) -> some View {
        let center: CGPoint = CGPoint(x: pin.position.x * scale, y: pin.position.y * scale)
        let size: CGFloat = interactive ? 26 : max(11, min(26, 26 * scale))
        let radius = size / 2
        let xPos = min(max(radius, center.x), shot.crop.width * scale - radius)
        let yPos = min(max(radius, center.y), shot.crop.height * scale - radius)
        return PinBadge(number: number, size: size, selected: selected == pin.id)
            .onTapGesture { select(pin.id) }
            .allowsHitTesting(interactive)
            .accessibilityLabel("Pin \(number), \(pin.note)")
            .accessibilityAddTraits(interactive ? .isButton : [])
            .accessibilityAction { select(pin.id) }
            .position(x: xPos, y: yPos)
    }

    private func draw(_ mark: Shot.Mark, context: inout GraphicsContext) {
        guard let start = mark.points.first, let end = mark.points.last else { return }
        var path = Path()
        switch mark.tool {
        case .pin: return
        case .box:
            let delta = CGSize(width: end.x - start.x, height: end.y - start.y)
            path.addRect(CGRect(origin: start, size: delta).standardized)
        case .draw:
            path.addLines(mark.points)
        case .arrow:
            path.move(to: start)
            path.addLine(to: end)
            let angle = atan2(end.y - start.y, end.x - start.x)
            for offset in [-0.48, 0.48] {
                path.move(to: end)
                path.addLine(to: CGPoint(x: end.x - 12 * cos(angle + offset), y: end.y - 12 * sin(angle + offset)))
            }
        }
        let scaled = path.applying(CGAffineTransform(scaleX: scale, y: scale))
        let style = StrokeStyle(lineWidth: max(1, scale * 3), lineCap: .round, lineJoin: .round)
        context.stroke(scaled, with: .color(Palette.coral), style: style)
    }
}
