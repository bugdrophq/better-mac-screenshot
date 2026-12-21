import SwiftUI

struct CaptureStudy: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @State private var start = Date.now

    var body: some View {
        Group {
            switch studio.mode {
            case .live:
                LiveStudy(start: start)
            case .compare:
                comparison
            case .desktop:
                DesktopStudy(start: start)
            }
        }
        .onChange(of: studio.replay) { start = Date.now }
        .onChange(of: studio.period) { start = Date.now }
        .onChange(of: studio.mode) { start = Date.now }
        .onChange(of: systemReduce || studio.reduce) { start = Date.now }
    }

    private var comparison: some View {
        @Bindable var model = studio
        return VStack(spacing: 36) {
            Picker("Sample", selection: $model.sample) {
                ForEach(Shot.Page.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 270)
            GeometryReader { proxy in
                let width = min(440, (proxy.size.width - 56) / 3)
                HStack(spacing: 28) {
                    ForEach(Studio.Motion.allCases, id: \.self) { motion in
                        VStack(spacing: 20) {
                            Thumbnail(
                                shot: Shot(page: studio.sample), width: width,
                                height: width * Shot.fullSize.height / Shot.fullSize.width
                            )
                            .shadow(color: .black.opacity(0.15), radius: 14, y: 7)
                            .overlay {
                                CaptureBoundary(radius: 12 * width / Shot.fullSize.width, start: start, motion: motion)
                            }
                            HStack(spacing: 5) {
                                if motion == .orbit {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(studio.palette.accent)
                                        .accessibilityLabel("Selected for capture")
                                }
                                Text(motion.rawValue).font(.headline)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxHeight: 340)
        }
        .padding(28)
    }
}
