#if DEBUG
    import AVFoundation
    import SwiftUI

    @MainActor @Observable
    final class RecordingPlayback {
        let player = AVPlayer()
        let project: RecordingProject
        let last: Int
        let size: CGSize
        var ready = false
        var playing = false
        var muted = true
        var frame = 0
        var error: String?
        var time: Int64 { Int64(frame) * (RecordingMark.second / 30) }
        var position: Double {
            get { Double(frame) }
            set { seek(Int(newValue.rounded())) }
        }

        init(_ project: RecordingProject) {
            self.project = project
            let ticks = project.segments.reduce(Int64(0)) { $0 + $1.duration }
            last = max(0, Int(ticks / (RecordingMark.second / 30)) - 1)
            size = CGSize(width: project.segments.first?.width ?? 1, height: project.segments.first?.height ?? 1)
            player.isMuted = true
        }

        func prepare(_ store: RecordingStore) async throws {
            let saved = project
            let files = try await Task.detached { try store.playbackFiles(for: saved) }.value
            let composition = AVMutableComposition()
            var cursor = CMTime.zero
            for (url, segment) in zip(files, saved.segments) {
                let asset = AVURLAsset(url: url)
                let duration = CMTime(value: segment.duration, timescale: RecordingProject.timescale)
                guard try await asset.load(.duration) == duration else { throw RecordingStoreError.damaged }
                try await composition.insertTimeRange(
                    CMTimeRange(start: .zero, duration: duration), of: asset, at: cursor)
                cursor = CMTimeAdd(cursor, duration)
            }
            try Task.checkCancellation()
            player.replaceCurrentItem(with: AVPlayerItem(asset: composition))
            ready = true
        }

        func observe(_ root: URL) async {
            do {
                try await prepare(RecordingStore(root: root))
                while !Task.isCancelled {
                    try await Task.sleep(for: .milliseconds(25))
                    if player.currentItem?.status == .failed { throw RecordingStoreError.damaged }
                    guard playing else { continue }
                    let seconds = player.currentTime().seconds
                    if seconds.isFinite {
                        frame = min(last, max(0, Int(seconds * 30)))
                        if frame == last && player.rate == 0 { pause() }
                    }
                }
            } catch is CancellationError {
                pause()
            } catch {
                pause()
                ready = false
                self.error = "Couldn’t verify this recording. The project is unchanged."
            }
        }

        func pause() {
            player.pause()
            playing = false
        }

        func play() {
            guard ready else { return }
            if frame == last { seek(0) }
            playing = true
            player.play()
        }

        func seek(_ next: Int) {
            pause()
            frame = min(last, max(0, next))
            player.seek(to: CMTime(value: Int64(frame), timescale: 30), toleranceBefore: .zero, toleranceAfter: .zero)
        }

        func toggleSound() {
            muted.toggle()
            player.isMuted = muted
        }
    }

    struct RecordingSurface: NSViewRepresentable {
        let player: AVPlayer

        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            view.layer = AVPlayerLayer(player: player)
            view.wantsLayer = true
            return view
        }

        func updateNSView(_ view: NSView, context: Context) {
            (view.layer as? AVPlayerLayer)?.player = player
        }
    }
#endif
