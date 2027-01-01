#if DEBUG
    import SwiftUI

    struct RecordingSetup: View {
        @Bindable var demo: RecordingDemo
        let model: InboxModel

        var body: some View {
            VStack(spacing: 10) {
                Picker("Source", selection: $demo.scene.source) {
                    ForEach(DemoScene.Source.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 286).disabled(demo.phase != .ready)
                RecordingStage(demo: demo)
                Text(demo.sourceAvailable ? demo.scene.hint : "Source unavailable. Choose another target.")
                    .font(.callout).foregroundStyle(.secondary)
                if demo.selected == .screenshot {
                    Button("Capture Screenshot", action: capture).buttonStyle(.borderedProminent)
                } else {
                    toolbar
                }
            }.padding(.vertical, 14)
        }

        @ViewBuilder private var toolbar: some View {
            switch demo.phase {
            case .countdown(let number):
                Text("Starting in \(number)…").font(.title2.monospacedDigit()).frame(height: 48)
            case .recording, .paused, .pausing, .stopping, .finished:
                EmptyView()
            case .ready:
                HStack(spacing: 10) {
                    Toggle(
                        demo.micAvailable ? "Mic" : "Mic unavailable",
                        systemImage: demo.micEnabled ? "mic" : "mic.slash",
                        isOn: $demo.options.microphone
                    ).disabled(!demo.micAvailable)
                    Toggle(
                        "System", systemImage: demo.options.system ? "speaker.wave.2" : "speaker.slash",
                        isOn: $demo.options.system)
                    Toggle("Cursor", systemImage: "cursorarrow", isOn: $demo.options.cursor)
                    Toggle("Clicks", systemImage: "cursorarrow.click", isOn: $demo.options.clicks)
                    Picker("Countdown", selection: $demo.options.countdown) {
                        Text("Off").tag(0)
                        Text("3s").tag(3)
                        Text("5s").tag(5)
                    }.frame(width: 136)
                    Button("Record", systemImage: "record.circle", action: demo.start)
                        .buttonStyle(.borderedProminent).tint(.red).disabled(!demo.sourceAvailable)
                }
                .toggleStyle(.button)
                .padding(12).background(.regularMaterial, in: .capsule).shadow(
                    color: .black.opacity(0.12), radius: 5, y: 2)
                Text("Generated audio only · No devices in use").font(.caption).foregroundStyle(.secondary)
            }
        }

        private func capture() {
            guard let image = RecordingCheckout(scene: demo.scene).render() else { return }
            demo.cancel()
            model.edit(.live(image, region: demo.scene.source == .region))
        }
    }
#endif
