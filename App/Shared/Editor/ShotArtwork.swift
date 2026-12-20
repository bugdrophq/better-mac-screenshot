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
                    let center = ImageTransform(origin: .zero, scale: scale).display(pin.position)
                    let size = interactive ? 26 : max(11, min(26, 26 * scale))
                    PinBadge(number: index + 1, size: size, selected: selected == pin.id)
                        .onTapGesture { select(pin.id) }
                        .allowsHitTesting(interactive)
                        .accessibilityLabel("Pin \(index + 1), \(pin.note)")
                        .accessibilityAddTraits(interactive ? .isButton : [])
                        .accessibilityAction { select(pin.id) }
                        .position(
                            x: min(max(size / 2, center.x), shot.crop.width * scale - size / 2),
                            y: min(max(size / 2, center.y), shot.crop.height * scale - size / 2)
                        )
                }
            }
    }
}
