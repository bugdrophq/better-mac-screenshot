import SwiftUI

struct PinBadge: View {
    @Environment(CaptureModel.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var landed = false
    let number: Int
    let size: CGFloat
    let selected: Bool

    var body: some View {
        let green = studio.themedPins && studio.dark
        Text(number.formatted())
            .font(.system(size: size * 0.51, weight: .bold, design: .rounded))
            .foregroundStyle(green ? studio.palette.onAccent : .white)
            .frame(width: size, height: size)
            .background(green ? Palette.green : Palette.coral, in: .circle)
            .overlay { Circle().stroke(.white, lineWidth: 1) }
            .shadow(color: .black.opacity(0.23), radius: 2, y: 1)
            .overlay {
                if selected {
                    Circle().stroke(studio.palette.accent, lineWidth: 2).padding(-3)
                }
            }
            .scaleEffect(landed || studio.reduce || reduce || !selected ? 1 : 0.4)
            .onAppear {
                withAnimation(studio.reduce || reduce ? nil : .spring(duration: 0.22, bounce: 0.32)) {
                    landed = true
                }
            }
    }
}
