import SwiftUI

struct SampleThumbnail: View {
    let shot: Shot
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ShotArtwork(shot: shot, scale: min(width / shot.crop.width, height / shot.crop.height))
            .frame(width: width, height: height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
