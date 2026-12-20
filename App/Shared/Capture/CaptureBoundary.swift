import SwiftUI

struct CaptureBoundary: View {
    @Environment(CaptureModel.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var phase
    @State private var settled = false
    let radius: CGFloat
    let start: Date
    var motion: CaptureModel.Motion = .orbit
    var live = false

    var body: some View {
        let palette = studio.palette
        let line = max(studio.width, contrast == .increased ? 3 : 1)
        let shape = RoundedRectangle(cornerRadius: radius, style: .circular)
        shape.stroke(Color.black.opacity(0.48), lineWidth: line + 1.5)
            .overlay {
                shape.stroke(palette.accent, lineWidth: line)
                    .shadow(color: palette.accent.opacity(0.65), radius: studio.glow * 0.55)
            }
            .overlay {
                if differentiate || contrast == .increased {
                    shape.stroke(.white, style: StrokeStyle(lineWidth: 1, dash: [6, 6]))
                }
                if !reduceMotion && !studio.reduce && (live || phase == .active) {
                    TimelineView(.animation(paused: settled)) { clock in
                        let laps = max(0, clock.date.timeIntervalSince(start) / studio.period)
                        let progress = motion == .sweep ? min(1, laps) : laps.truncatingRemainder(dividingBy: 1)
                        TravelingHighlight(
                            progress: progress, radius: radius, palette: palette,
                            motion: motion, line: line, glow: studio.glow
                        )
                    }
                    .task(id: start) {
                        settled = false
                        if motion == .sweep {
                            do {
                                try await Task.sleep(for: .seconds(studio.period + 0.1))
                                settled = true
                            } catch { return }
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
