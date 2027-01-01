#if DEBUG
    import AVFoundation
    import Foundation

    enum RecordingWriterError: Error, Equatable {
        case format, closed, stalled, failed
    }

    /// Offline, serial, 30 fps prototype. Each pause closes a segment. Resume uses a fresh writer.
    /// Only a completed file can cross into the store. The caller owns the private scratch directory.
    final class RecordingWriter {
        typealias Track = RecordingSegment.Track

        private let movie: AVAssetWriter
        private let video: AVAssetWriterInput
        private let audio: [Track: RecordingAudio]
        private let width: Int
        private let height: Int
        private let tracks: [Track]
        private var frames = 0
        private var closed = false

        init(scratch: URL, width: Int, height: Int, microphone: Bool, system: Bool) throws {
            guard width > 0, height > 0, width.isMultiple(of: 2), height.isMultiple(of: 2) else {
                throw RecordingWriterError.format
            }
            self.width = width
            self.height = height
            let url = scratch.appendingPathComponent(UUID().uuidString + ".mov")
            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            var settings: [String: Any] = [AVVideoWidthKey: width, AVVideoHeightKey: height]
            settings[AVVideoCodecKey] = AVVideoCodecType.h264
            settings[AVVideoCompressionPropertiesKey] = [AVVideoAllowFrameReorderingKey: false]
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
            input.mediaTimeScale = 60_000
            // Inputs arrive interleaved on one serial producer. Avoid offline interleave waits.
            input.expectsMediaDataInRealTime = true
            guard writer.canAdd(input) else { throw RecordingWriterError.format }
            writer.add(input)
            var roles: [Track] = [.video]
            var channels: [Track: RecordingAudio] = [:]
            if microphone { channels[.microphone] = try RecordingAudio(rate: 44_100) }
            if system { channels[.system] = try RecordingAudio(rate: 48_000) }
            for role in [Track.microphone, .system] {
                guard let channel = channels[role] else { continue }
                guard writer.canAdd(channel.input) else { throw RecordingWriterError.format }
                channel.input.expectsMediaDataInRealTime = true
                writer.add(channel.input)
                roles.append(role)
            }
            tracks = roles
            audio = channels
            movie = writer
            video = input
            guard writer.startWriting() else { throw writer.error ?? RecordingWriterError.failed }
            writer.startSession(atSourceTime: .zero)
        }

        func frame(_ image: CVPixelBuffer) throws {
            guard !closed else { throw RecordingWriterError.closed }
            var format: CMVideoFormatDescription?
            guard CVPixelBufferGetWidth(image) == width, CVPixelBufferGetHeight(image) == height,
                CMVideoFormatDescriptionCreateForImageBuffer(
                    allocator: nil, imageBuffer: image, formatDescriptionOut: &format) == noErr, let format
            else { throw RecordingWriterError.format }
            var timing = CMSampleTimingInfo(
                duration: CMTime(value: 1, timescale: 30),
                presentationTimeStamp: CMTime(value: Int64(frames), timescale: 30),
                decodeTimeStamp: .invalid)
            var sample: CMSampleBuffer?
            guard
                CMSampleBufferCreateReadyWithImageBuffer(
                    allocator: nil, imageBuffer: image, formatDescription: format, sampleTiming: &timing,
                    sampleBufferOut: &sample) == noErr, let sample
            else { throw RecordingWriterError.format }
            try Self.send(sample, to: video)
            frames += 1
        }

        func samples(_ samples: [Int16], on role: Track, at offset: Int, enabled: Bool) throws {
            guard !closed else { throw RecordingWriterError.closed }
            guard let channel = audio[role] else { throw RecordingWriterError.format }
            let end = frames * (channel.rate / 30)
            guard offset <= end - samples.count else { throw RecordingError.invalidTime }
            try channel.append(samples, at: offset, enabled: enabled)
        }

        static func send(_ sample: CMSampleBuffer, to input: AVAssetWriterInput) throws {
            let deadline = ContinuousClock.now + .seconds(5)
            while !input.isReadyForMoreMediaData {
                guard ContinuousClock.now < deadline else {
                    throw RecordingWriterError.stalled
                }
                usleep(500)
            }
            guard input.append(sample) else { throw RecordingWriterError.failed }
        }

        func cancel() {
            guard !closed else { return }
            closed = true
            movie.cancelWriting()
        }

        func finish() throws -> (RecordingSegment, Data) {
            guard !closed else { throw RecordingWriterError.closed }
            guard frames > 0 else { throw RecordingError.invalidTime }
            closed = true
            for channel in audio.values {
                try channel.pad(to: frames * (channel.rate / 30))
                channel.input.markAsFinished()
            }
            video.markAsFinished()
            movie.endSession(atSourceTime: CMTime(value: Int64(frames), timescale: 30))
            let signal = DispatchSemaphore(value: 0)
            movie.finishWriting { signal.signal() }
            guard signal.wait(timeout: .now() + 30) == .success, movie.status == .completed else {
                throw movie.error ?? RecordingWriterError.failed
            }
            let segment = RecordingSegment(
                id: UUID(), width: width, height: height,
                duration: Int64(frames) * Int64(RecordingProject.timescale / 30), tracks: tracks)
            return (segment, try Data(contentsOf: movie.outputURL, options: .mappedIfSafe))
        }
    }
#endif
