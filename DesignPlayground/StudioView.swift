import SwiftUI

struct StudioView: View {
    var enableShortcut = false
    @State private var studio = Studio()
    @Environment(\.accessibilityReduceMotion) private var systemReduce

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(spacing: 0) {
                header
                Divider()
                study
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { grid }
                Divider()
                controls
            }
        }
        .background {
            if enableShortcut { ShortcutHost(studio: studio) }
        }
        .disabled(studio.live.busy)
        .frame(minWidth: 960, minHeight: 660)
        .foregroundStyle(studio.palette.ink)
        .background(studio.palette.surface)
        .tint(studio.palette.accent)
        .environment(studio)
        .environment(studio as CaptureModel)
        .environment(\.colorScheme, studio.dark ? .dark : .light)
        .preferredColorScheme(studio.dark ? .dark : .light)
    }

    @ViewBuilder private var study: some View {
        switch studio.study {
        case .capture: CaptureStudy()
        case .annotate: CaptureEditor(save: studio.save, discard: studio.discard)
        case .inbox: InboxStudy()
        case .report: ReportStudy()
        case .export: ExportStudy()
        }
    }

    private var grid: some View {
        let palette = studio.palette
        return Canvas { context, size in
            var dots = Path()
            for xPos in stride(from: 10.0, to: size.width, by: 20) {
                for yPos in stride(from: 10.0, to: size.height, by: 20) {
                    dots.addEllipse(in: CGRect(x: xPos, y: yPos, width: 1.5, height: 1.5))
                }
            }
            context.fill(dots, with: .color(palette.ink.opacity(0.12)))
        }
        .background(palette.canvas)
        .accessibilityHidden(true)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 9) {
                Image(systemName: "ladybug.fill")
                    .foregroundStyle(studio.palette.accent)
                    .font(.title)
                Text("BugDrop").font(.title2.bold())
            }
            .padding(.leading, 10)
            .padding(.bottom, 30)
            ForEach(Studio.Study.allCases, id: \.self) { item in
                navigationButton(item)
            }
            Spacer()
            if studio.collecting {
                Button("Stop collecting", systemImage: "stop.circle") {
                    studio.collecting = false
                    studio.study = .report
                }
                .buttonStyle(.plain)
                .foregroundStyle(studio.palette.accent)
                .padding(8)
            }
            Label(studio.hasLiveContent ? "In memory only" : "Synthetic data", systemImage: "square.stack.3d.up")
                .foregroundStyle(studio.palette.muted)
                .font(.callout)
                .padding(8)
        }
        .padding(.vertical, 24)
        .padding(.horizontal, 14)
        .frame(width: 180)
    }

    private func navigationButton(_ item: Studio.Study) -> some View {
        let active = studio.study == item
        return Button {
            studio.study = item
            studio.standalone = nil
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.icon).frame(width: 20)
                Text(item.rawValue)
                Spacer()
            }
            .fontWeight(active ? .semibold : .regular)
            .padding(10)
            .foregroundStyle(active ? studio.palette.accent : studio.palette.ink)
            .background(studio.palette.accent.opacity(active ? 0.11 : 0), in: .rect(cornerRadius: 9))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var header: some View {
        @Bindable var model = studio
        return HStack(spacing: 18) {
            Text(studio.study.rawValue).font(.title2.bold())
            Spacer()
            Picker("Appearance", selection: $model.dark) {
                Text("Light").tag(false)
                Text("Dark").tag(true)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 132)
            Button("Reset playground", systemImage: "arrow.counterclockwise") {
                studio = Studio()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Reset all sample data and controls")
        }
        .padding(.horizontal, 24)
        .frame(height: 68)
    }

    private func control(
        _ name: String, _ value: Binding<Double>, _ bounds: ClosedRange<Double>, step: Double, unit: String
    ) -> some View {
        HStack(spacing: 8) {
            Slider(value: value, in: bounds, step: step) { Text(name) }
            Text("\(value.wrappedValue, format: .number.precision(.fractionLength(0...2))) \(unit)")
                .monospacedDigit()
                .frame(width: 48, alignment: .trailing)
        }
    }

    private var controls: some View {
        @Bindable var model = studio
        return VStack(spacing: 14) {
            HStack(spacing: 16) {
                if studio.study == .capture {
                    Picker("Study", selection: $model.mode) {
                        ForEach(Studio.CaptureMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 250)
                    Button("Replay", systemImage: "play.fill") { studio.replay += 1 }
                        .disabled(systemReduce || studio.reduce)
                } else {
                    Picker("Pins", selection: $model.themedPins) {
                        Text("Coral").tag(false)
                        Text("Match theme").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 212)
                    if studio.study == .annotate {
                        Picker("Tools", selection: $model.floating) {
                            Text("Attached").tag(false)
                            Text("Floating").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 208)
                    }
                }
                Spacer()
                Toggle("Reduce motion", isOn: systemReduce ? .constant(true) : $model.reduce)
                    .disabled(systemReduce)
                    .toggleStyle(.switch)
            }

            if studio.study == .capture {
                HStack(spacing: 22) {
                    control("Duration", $model.period, 1...8, step: 0.25, unit: "s")
                        .disabled(systemReduce || studio.reduce)
                    control("Glow", $model.glow, 0...15, step: 0.5, unit: "pt")
                    control("Width", $model.width, 1...4, step: 0.1, unit: "pt")
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }
}

#Preview("BugDrop Playground") {
    StudioView()
        .frame(width: 1110, height: 780)
}
