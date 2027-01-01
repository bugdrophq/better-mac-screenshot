#if DEBUG
    import AVFoundation
    import Foundation

    #if canImport(BetterMacScreenshot)
        @testable import BetterMacScreenshot
    #endif

    /// Offline signals only. The twelve stripes encode the frame index, with an audio pulse at frame 15.
    struct RecordingFixture {
        enum Failure: Error {
            case frame
            case timing(Int)
            case roles, audio, read
        }

        static func write(_ count: Int, to writer: RecordingWriter, mic: Bool, system: Bool) throws {
            for index in 0..<count {
                try autoreleasepool {
                    try writer.frame(image(index))
                    let phase = index % 30
                    guard phase != 8 else { return }  // Dropped input
                    let enabled = !(20...21).contains(phase)
                    if mic && index >= 1 {
                        let data = [Int16](repeating: phase == 15 ? 12_000 : 700, count: 1470)
                        try writer.samples(data, on: .microphone, at: 1470 * index, enabled: enabled)
                    }
                    if system && index >= 2 {
                        let data = [Int16](repeating: phase == 15 ? -12_000 : -900, count: 1600)
                        try writer.samples(data, on: .system, at: 1600 * index, enabled: enabled)
                    }
                }
            }
        }

        static func image(_ index: Int) throws -> CVPixelBuffer {
            var buffer: CVPixelBuffer?
            guard CVPixelBufferCreate(nil, 96, 64, kCVPixelFormatType_32BGRA, nil, &buffer) == 0,
                let buffer, CVPixelBufferLockBaseAddress(buffer, []) == 0
            else { throw Failure.frame }
            defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
            guard let base = CVPixelBufferGetBaseAddress(buffer) else { throw Failure.frame }
            for row in 0..<64 {
                let start = base.advanced(by: row * CVPixelBufferGetBytesPerRow(buffer))
                let pixels = start.assumingMemoryBound(to: UInt32.self)
                for bit in 0..<12 {
                    let color: UInt32 = (index >> bit) & 1 == 0 ? 0xff00_0000 : 0xffff_ffff
                    (pixels + 8 * bit).update(repeating: color, count: 8)
                }
            }
            return buffer
        }

        static func verify(_ url: URL, segment: RecordingSegment, count: Int) async throws {
            let asset = AVURLAsset(url: url)
            let duration = try await asset.load(.duration)
            let tracks = try await asset.load(.tracks)
            guard tracks.count == segment.tracks.count,
                duration == CMTime(value: Int64(count), timescale: 30),
                duration == CMTime(value: segment.duration, timescale: RecordingProject.timescale)
            else { throw Failure.timing(#line) }
            for (track, role) in zip(tracks, segment.tracks) {
                let reader = try AVAssetReader(asset: asset)
                let video = role == .video
                guard track.mediaType == (video ? .video : .audio) else { throw Failure.roles }
                let settings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
                let output = AVAssetReaderTrackOutput(track: track, outputSettings: video ? settings : nil)
                guard reader.canAdd(output) else { throw Failure.read }
                reader.add(output)
                guard reader.startReading() else { throw reader.error ?? Failure.read }
                if video {
                    try checkVideo(output, count: count)
                } else {
                    try checkAudio(output, count: count, mic: role == .microphone)
                }
                guard reader.status == .completed else { throw reader.error ?? Failure.read }
            }
        }

        private static func checkVideo(_ output: AVAssetReaderTrackOutput, count: Int) throws {
            var index = 0
            while let sample = output.copyNextSampleBuffer() {
                guard sample.presentationTimeStamp == CMTime(value: Int64(index), timescale: 30),
                    let image = sample.imageBuffer, CVPixelBufferGetWidth(image) == 96,
                    CVPixelBufferGetHeight(image) == 64,
                    CVPixelBufferLockBaseAddress(image, .readOnly) == 0
                else { throw Failure.timing(#line) }
                defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
                guard let base = CVPixelBufferGetBaseAddress(image) else { throw Failure.frame }
                let row = base.advanced(by: CVPixelBufferGetBytesPerRow(image) * 32)
                var value = 0
                for bit in 0..<12 where row.load(fromByteOffset: (8 * bit + 4) * 4, as: UInt8.self) > 128 {
                    value |= 1 << bit
                }
                guard value == index % 4096 else { throw Failure.frame }
                index += 1
            }
            guard index == count else { throw Failure.frame }
        }

        private static func checkAudio(_ output: AVAssetReaderTrackOutput, count: Int, mic: Bool) throws {
            let rate = mic ? 44_100 : 48_000
            let stride = rate / 30
            var position = 0
            while let sample = output.copyNextSampleBuffer() {
                // AVAssetReader may deliver a final empty marker after the last PCM packet.
                if position == count * stride, sample.numSamples == 0, sample.dataBuffer == nil { continue }
                guard sample.presentationTimeStamp == CMTime(value: Int64(position), timescale: Int32(rate)),
                    let format = sample.formatDescription,
                    CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee.mSampleRate == Double(rate),
                    let block = sample.dataBuffer
                else { throw Failure.timing(#line) }
                var data = [Int16](repeating: 0, count: sample.numSamples)
                try data.withUnsafeMutableBytes { bytes in
                    guard let base = bytes.baseAddress, CMBlockBufferGetDataLength(block) == bytes.count,
                        CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: bytes.count, destination: base)
                            == noErr
                    else { throw Failure.read }
                }
                for value in data {
                    let frame = position / stride
                    let phase = frame % 30
                    let silence = frame < (mic ? 1 : 2) || phase == 8 || phase == 20 || phase == 21
                    let pulse: Int16 = mic ? 12_000 : -12_000
                    let signal: Int16 = phase == 15 ? pulse : (mic ? 700 : -900)
                    guard value == (silence ? 0 : signal) else { throw Failure.audio }
                    position += 1
                }
            }
            guard position == count * stride else { throw Failure.timing(#line) }
        }
    }
#endif
