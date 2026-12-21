import SwiftUI

struct LiveOverlay: View {
    @Environment(CaptureModel.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var reduce
    let session: LiveSession
    let display: CGDirectDisplayID
    let frame: CGRect
    let start: Date

    var body: some View {
        let selection = session.target?.outline(on: display, frame: frame)
        let region = session.target?.isRegion == true
        let radius: CGFloat = region ? 0 : 10
        ZStack {
            #if FIXTURE_ONLY
                SyntheticCapture.desktop(size: frame.size)
            #endif
            Path { path in
                path.addRect(CGRect(origin: .zero, size: frame.size))
                if let selection {
                    path.addRoundedRect(in: selection, cornerSize: CGSize(width: radius, height: radius))
                }
            }
            .fill(.black.opacity(0.23), style: FillStyle(eoFill: true))
            if let selection {
                CaptureBoundary(radius: radius, start: start, live: true)
                    .overlay {
                        if session.committing && !studio.reduce && !reduce {
                            RoundedRectangle(cornerRadius: radius)
                                .fill(studio.palette.light.opacity(0.14))
                                .stroke(studio.palette.light, lineWidth: 3)
                        }
                    }
                    .frame(width: selection.width, height: selection.height)
                    .position(x: selection.midX, y: selection.midY)
                if region && !session.committing {
                    Text("\(Int(selection.width)) × \(Int(selection.height)) pt")
                        .font(.body.monospacedDigit())
                        .padding(6)
                        .foregroundStyle(.white)
                        .background(.black.opacity(0.86), in: .rect(cornerRadius: 6))
                        .position(
                            x: max(70, min(frame.width - 70, selection.maxX - 56)),
                            y: min(frame.height - 20, selection.maxY + 20)
                        )
                }
            }
        }
        .frame(width: frame.width, height: frame.height)
        // Keep the cutout hit-testable even on a fully transparent window.
        .background(.black.opacity(0.01))
        .clipped()
        .ignoresSafeArea()
    }
}
