#if DEBUG
    import AVFoundation
    import Foundation

    /// Single-channel PCM input on its own sample clock, relative to the start of a segment.
    final class RecordingAudio {
        let rate: Int
        let input: AVAssetWriterInput
        let format: CMAudioFormatDescription
        private(set) var position = 0

        init(rate: Int) throws {
            self.rate = rate
            var description = AudioStreamBasicDescription(
                mSampleRate: Double(rate), mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1,
                mBitsPerChannel: 16, mReserved: 0)
            var result: CMAudioFormatDescription?
            guard
                CMAudioFormatDescriptionCreate(
                    allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0,
                    magicCookie: nil, extensions: nil, formatDescriptionOut: &result) == noErr,
                let result
            else { throw RecordingWriterError.format }
            format = result
            input = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: result)
        }

        func append(_ samples: [Int16], at offset: Int, enabled: Bool) throws {
            guard offset >= position, !samples.isEmpty else { throw RecordingError.invalidTime }
            try pad(to: offset)
            try write(enabled ? samples : [Int16](repeating: 0, count: samples.count))
        }

        func pad(to end: Int) throws {
            guard end >= position else { throw RecordingError.invalidTime }
            while position < end {
                try write([Int16](repeating: 0, count: min(rate / 10, end - position)))
            }
        }

        private func write(_ samples: [Int16]) throws {
            let length = samples.count * MemoryLayout<Int16>.stride
            var block: CMBlockBuffer?
            guard
                CMBlockBufferCreateWithMemoryBlock(
                    allocator: nil, memoryBlock: nil, blockLength: length, blockAllocator: kCFAllocatorDefault,
                    customBlockSource: nil, offsetToData: 0, dataLength: length, flags: 0, blockBufferOut: &block)
                    == noErr,
                let block
            else { throw RecordingWriterError.format }
            try samples.withUnsafeBytes { raw in
                guard let base = raw.baseAddress,
                    CMBlockBufferReplaceDataBytes(
                        with: base, blockBuffer: block, offsetIntoDestination: 0, dataLength: length) == noErr
                else { throw RecordingWriterError.format }
            }
            var size = MemoryLayout<Int16>.stride
            var sample: CMSampleBuffer?
            var timing = CMSampleTimingInfo(
                duration: CMTime(value: 1, timescale: Int32(rate)),
                presentationTimeStamp: CMTime(value: Int64(position), timescale: Int32(rate)),
                decodeTimeStamp: .invalid)
            guard
                CMSampleBufferCreateReady(
                    allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: samples.count,
                    sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1,
                    sampleSizeArray: &size, sampleBufferOut: &sample) == noErr, let sample
            else {
                throw RecordingWriterError.format
            }
            try RecordingWriter.send(sample, to: input)
            position += samples.count
        }
    }
#endif
