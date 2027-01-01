#if DEBUG
    import SwiftUI

    struct RecordingReview: View {
        @Bindable var demo: RecordingDemo
        @State private var playback: RecordingPlayback

        init(demo: RecordingDemo, project: RecordingProject) {
            self.demo = demo
            _playback = State(initialValue: RecordingPlayback(project))
        }

        var body: some View {
            VStack(spacing: 12) {
                toolbar
                GeometryReader { proxy in
                    let size = playback.size
                    let scale = min(proxy.size.width / size.width, proxy.size.height / size.height)
                    ZStack {
                        RecordingSurface(player: playback.player)
                        RecordingOverlay(
                            ink: demo.ink, time: playback.time, editable: playback.ready && !playback.playing,
                            displayScale: scale)
                        if !playback.ready {
                            Text(playback.error ?? "Opening recording…").padding().background(.regularMaterial)
                        }
                    }
                    .frame(width: size.width * scale, height: size.height * scale)
                    .background(.black).position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                }
                transport
                moments
            }
            .padding(.horizontal, 18)
            .disabled(demo.saving)
            .task { await playback.observe(demo.directory) }
            .onDisappear { playback.pause() }
        }

        private var toolbar: some View {
            HStack {
                Text(demo.failure ?? (demo.edited ? "Unsaved changes" : "Saved locally"))
                    .foregroundStyle(.secondary)
                Spacer()
                Group {
                    Button("Undo", systemImage: "arrow.uturn.backward", action: demo.ink.undo)
                        .disabled(!demo.ink.canUndo).keyboardShortcut("z")
                    Button("Redo", systemImage: "arrow.uturn.forward", action: demo.ink.redo)
                        .disabled(!demo.ink.canRedo).keyboardShortcut("z", modifiers: [.command, .shift])
                    Button("Delete", systemImage: "trash", action: demo.ink.remove)
                        .disabled(demo.ink.selection == nil)
                }.labelStyle(.iconOnly).disabled(playback.playing)
                Button("Save Project") {
                    playback.pause()
                    demo.save()
                }.buttonStyle(.borderedProminent).disabled(!demo.edited || !playback.ready).keyboardShortcut("s")
                Button(demo.edited ? "Revert" : "Done") {
                    if demo.edited { demo.resetInk() } else { demo.cancel() }
                }
            }
        }

        private var transport: some View {
            @Bindable var playback = playback
            return HStack {
                let icon = playback.playing ? "pause.fill" : "play.fill"
                Button(playback.playing ? "Pause" : "Play", systemImage: icon) {
                    demo.ink.cancel()
                    if playback.playing { playback.pause() } else { playback.play() }
                }.keyboardShortcut(.space, modifiers: [])
                Button(
                    "Sound", systemImage: playback.muted ? "speaker.slash" : "speaker.wave.2",
                    action: playback.toggleSound
                )
                .labelStyle(.iconOnly)
                Slider(value: $playback.position, in: 0...Double(max(1, playback.last)), step: 1)
                Text(String(format: "%.1fs / %.1fs", Double(playback.frame) / 30, Double(playback.last + 1) / 30))
                    .monospacedDigit()
            }.disabled(!playback.ready)
        }

        private var moments: some View {
            ScrollView(.horizontal) {
                HStack {
                    Text("Pause to drag a mark or pin.").foregroundStyle(.secondary)
                    ForEach(demo.ink.marks.filter { $0.tool != .click }) { mark in
                        Button {
                            playback.seek(Int(mark.start / (RecordingMark.second / 30)))
                            demo.ink.selection = mark.tool == .bookmark ? nil : mark.id
                        } label: {
                            let name = mark.number.map { "Pin \($0)" } ?? mark.tool.rawValue.capitalized
                            Label(
                                name + String(format: "  %.1fs", Double(mark.start) / Double(RecordingMark.second)),
                                systemImage: mark.tool.icon)
                        }
                    }
                }
            }.frame(height: 32).disabled(!playback.ready)
        }
    }
#endif
