#if DEBUG
    import AVFoundation

    /// One writer per uninterrupted segment. The caller awaits each frame before submitting another.
    actor RecordingPump {
        let store: RecordingStore
        private var scratch: URL?
        private var writer: RecordingWriter?
        private var pending: (RecordingSegment, Data)?
        private var index = 0
        private var finished = false

        init(root: URL) {
            store = RecordingStore(root: root)
        }

        func append(_ image: CGImage, pointer: CGPoint?, microphone: Bool, system: Bool) throws {
            guard !finished else { throw RecordingWriterError.closed }
            if writer == nil {
                let folder = store.root.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(
                    at: folder, withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700])
                scratch = folder
                writer = try RecordingWriter(
                    scratch: folder, width: image.width, height: image.height,
                    microphone: true, system: true)
            }
            guard let writer else { throw RecordingWriterError.failed }
            try writer.frame(Self.buffer(image, pointer: pointer))
            let voice = Self.signal(frame: index, microphone: true)
            try writer.samples(voice, on: .microphone, at: index * 1470, enabled: microphone)
            let sound = Self.signal(frame: index, microphone: false)
            try writer.samples(sound, on: .system, at: index * 1600, enabled: system)
            index += 1
        }

        static func level(_ frame: Int) -> Int { 1 + (frame / 5) % 4 }

        private static func signal(frame: Int, microphone: Bool) -> [Int16] {
            let count = microphone ? 1470 : 1600
            let cycles = microphone ? 8 : 13
            let amplitude = microphone ? 450 * level(frame) : 650
            return (0..<count).map { sample in
                let angle = 2 * Double.pi * Double(cycles * sample) / Double(count)
                return Int16(sin(angle) * Double(amplitude))
            }
        }

        private static func buffer(_ image: CGImage, pointer: CGPoint?) throws -> CVPixelBuffer {
            var output: CVPixelBuffer?
            let width = image.width
            let height = image.height
            guard CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &output) == 0,
                let output, CVPixelBufferLockBaseAddress(output, []) == 0
            else { throw RecordingWriterError.format }
            defer { CVPixelBufferUnlockBaseAddress(output, []) }
            let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            guard
                let context = CGContext(
                    data: CVPixelBufferGetBaseAddress(output), width: width, height: height,
                    bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(output),
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: format)
            else { throw RecordingWriterError.format }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            if let pointer {
                context.translateBy(x: pointer.x, y: CGFloat(height) - pointer.y)
                context.move(to: .zero)
                context.addLine(to: CGPoint(x: 1, y: -21))
                context.addLine(to: CGPoint(x: 7, y: -14))
                context.addLine(to: CGPoint(x: 17, y: -14))
                context.closePath()
                context.setFillColor(CGColor(gray: 0.1, alpha: 1))
                context.setStrokeColor(CGColor(gray: 1, alpha: 1))
                context.setLineWidth(1.5)
                context.drawPath(using: .fillStroke)
            }
            return output
        }

        func close(after prior: RecordingProject?, marks: [RecordingMark]? = nil) throws -> RecordingProject {
            finished = true
            if let writer {
                pending = try writer.finish()
                self.writer = nil
            }
            guard let (segment, bytes) = pending else { throw RecordingWriterError.closed }
            let saved = try store.append(segment, bytes: bytes, to: prior, marks: marks)
            pending = nil
            cleanup()
            return saved
        }

        func discard() {
            finished = true
            writer?.cancel()
            writer = nil
            pending = nil
            cleanup()
        }

        private func cleanup() {
            if let scratch { try? FileManager.default.removeItem(at: scratch) }
            scratch = nil
        }
    }
#endif
