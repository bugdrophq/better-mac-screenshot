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
                    context.withCGContext { canvas in
                        for mark in shot.marks { mark.draw(in: canvas, scale: scale) }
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
        let center: CGPoint = ImageTransform(origin: .zero, scale: scale).display(pin.position)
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
}
