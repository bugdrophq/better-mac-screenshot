#if DEBUG
    import AVFoundation
    import Testing

    @testable import BetterMacScreenshot

    @MainActor
    struct RecordingPumpTests {
        private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        @Test func savedFramesAndSwitches() async throws {
            defer { try? FileManager.default.removeItem(at: root) }
            let pump = RecordingPump(root: root)
            var scene = DemoScene()
            let first = try #require(RecordingCheckout(scene: scene).render())
            scene.fee = true
            let second = try #require(RecordingCheckout(scene: scene).render())
            for index in 0..<12 {
                try await pump.append(
                    index < 6 ? first : second, pointer: nil, microphone: index < 6, system: index >= 6)
            }
            let saved = try await pump.close(after: nil)
            await #expect(throws: RecordingWriterError.closed) {
                try await pump.append(first, pointer: nil, microphone: false, system: false)
            }
            let url = root.appendingPathComponent("verify.mov")
            try RecordingStore(root: root).media(saved.segments[0].id, in: saved).write(to: url)
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            for frame in [2, 9] {
                let decoded = try await generator.image(at: CMTime(value: Int64(frame), timescale: 30)).image
                let pixels = try sample(decoded)
                let original = try sample(first)
                let updated = try sample(second)
                let before = zip(pixels, original).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
                let after = zip(pixels, updated).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
                #expect(frame < 6 ? before < after : after < before)
            }
            let audio = try await asset.loadTracks(withMediaType: .audio)
            try #require(audio.count == 2)
            try check(asset, audio[0], first: true)
            try check(asset, audio[1], first: false)
        }

        private func sample(_ image: CGImage) throws -> [UInt8] {
            var pixels = [UInt8](repeating: 0, count: 328 * 216)
            try pixels.withUnsafeMutableBytes { raw in
                guard
                    let context = CGContext(
                        data: raw.baseAddress, width: 328, height: 216,
                        bitsPerComponent: 8, bytesPerRow: 328, space: CGColorSpaceCreateDeviceGray(),
                        bitmapInfo: CGImageAlphaInfo.none.rawValue)
                else { throw RecordingWriterError.format }
                context.draw(image, in: CGRect(x: 0, y: 0, width: 328, height: 216))
            }
            return pixels
        }

        private func check(_ asset: AVAsset, _ track: AVAssetTrack, first: Bool) throws {
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
            reader.add(output)
            try #require(reader.startReading())
            var bytes = Data()
            while let sample = output.copyNextSampleBuffer() {
                guard let block = sample.dataBuffer else { continue }
                var data = Data(count: CMBlockBufferGetDataLength(block))
                try data.withUnsafeMutableBytes { buffer in
                    guard let base = buffer.baseAddress,
                        CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: buffer.count, destination: base)
                            == noErr
                    else { throw RecordingWriterError.failed }
                }
                bytes.append(data)
            }
            #expect(bytes.count == 12 * 2 * (first ? 1470 : 1600))
            #expect(bytes.prefix(bytes.count / 2).contains(where: { $0 != 0 }) == first)
            #expect(bytes.suffix(bytes.count / 2).contains(where: { $0 != 0 }) != first)
        }

        @Test func interruptResumeAndStop() async throws {
            let name = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: name))
            defer {
                defaults.removePersistentDomain(forName: name)
                try? FileManager.default.removeItem(at: root)
            }
            let demo = RecordingDemo(directory: root, defaults: defaults)
            demo.mode = .recording
            demo.start()
            demo.interact(at: CGPoint(x: 410, y: 440))
            #expect(demo.scene.fee)
            demo.sourceAvailable = false
            try await waitFor(.paused, demo)
            let frames = demo.frames
            demo.resume()
            try await Task.sleep(for: .milliseconds(80))
            #expect(demo.frames == frames)
            demo.sourceAvailable = true
            demo.resume()
            try await Task.sleep(for: .milliseconds(100))
            demo.stop()
            demo.stop()
            try await waitFor(.finished, demo)
            let saved = try #require(demo.project)
            #expect(saved.segments.count == 2)
            #expect(try saved.timeline().duration == Int64(demo.frames) * Int64(RecordingProject.timescale / 30))
        }

        private func waitFor(_ phase: RecordingDemo.Phase, _ demo: RecordingDemo) async throws {
            let deadline = ContinuousClock.now + .seconds(5)
            while demo.phase != phase {
                try #require(ContinuousClock.now < deadline)
                try await Task.sleep(for: .milliseconds(30))
            }
        }
    }
#endif
