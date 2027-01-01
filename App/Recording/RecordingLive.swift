#if DEBUG
    import SwiftUI

    struct RecordingLive: View {
        @Bindable var demo: RecordingDemo

        var body: some View {
            VStack(spacing: 10) {
                if demo.phase == .finished {
                    Label("Recording saved in practice", systemImage: "checkmark.circle")
                    Button("Done", action: demo.cancel)
                } else {
                    RecordingTools(demo: demo)
                    RecordingStage(demo: demo)
                    Text(demo.failure ?? "Click Continue to payment to reveal a delivery fee.")
                        .foregroundStyle(.secondary)
                    controls
                }
            }.padding(.vertical, 14)
        }

        private var controls: some View {
            HStack(spacing: 14) {
                Label(
                    String(format: "%02d:%02d", demo.frames / 1800, demo.frames / 30 % 60),
                    systemImage: demo.phase == .recording ? "record.circle" : "pause.circle"
                )
                .monospacedDigit().foregroundStyle(.red)
                Toggle("Mic", systemImage: "mic", isOn: $demo.options.microphone)
                    .toggleStyle(.button).disabled(!demo.micAvailable)
                ProgressView(
                    value: demo.micEnabled && demo.phase == .recording ? Double(RecordingPump.level(demo.frames)) : 0,
                    total: 4
                ).frame(width: 42)
                Toggle("System", systemImage: "speaker.wave.2", isOn: $demo.options.system).toggleStyle(.button)
                Divider().frame(height: 18)
                if demo.retry != nil {
                    Button("Retry Save", action: demo.retrySave)
                } else if demo.phase == .paused {
                    Button("Resume", systemImage: "play.fill", action: demo.resume)
                        .disabled(!demo.sourceAvailable)
                } else {
                    Button("Pause", systemImage: "pause.fill", action: demo.pause)
                        .disabled(demo.phase != .recording)
                }
                Button("Stop", systemImage: "stop.fill", action: demo.stop)
                    .disabled(demo.retry != nil || (demo.phase != .paused && demo.phase != .recording))
                    .buttonStyle(.borderedProminent).tint(.red)
            }
            .padding(12).background(.regularMaterial, in: .capsule)
        }
    }
#endif
