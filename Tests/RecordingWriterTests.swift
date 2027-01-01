#if DEBUG
    import Foundation
    import Testing

    @testable import BetterMacScreenshot

    struct RecordingWriterTests {
        private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        private func writer(_ mic: Bool = true, _ system: Bool = true) throws -> RecordingWriter {
            try RecordingWriter(scratch: root, width: 96, height: 64, microphone: mic, system: system)
        }

        @Test(arguments: [false, true], [false, true])
        func decoded(mic: Bool, system: Bool) async throws {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            defer { try? FileManager.default.removeItem(at: root) }
            let recorder = try writer(mic, system)
            try RecordingFixture.write(60, to: recorder, mic: mic, system: system)
            let (segment, bytes) = try recorder.finish()
            #expect(segment.tracks.contains(.microphone) == mic)
            #expect(segment.tracks.contains(.system) == system)
            #expect(throws: RecordingWriterError.closed) {
                try recorder.samples([100], on: .microphone, at: 0, enabled: true)
            }
            #expect(throws: RecordingWriterError.closed) { try recorder.frame(RecordingFixture.image(0)) }
            let store = RecordingStore(root: root)
            let project = try store.append(segment, bytes: bytes, to: nil)
            let reopened = try store.open(project.id)
            let url = root.appendingPathComponent("readback.mov")
            try store.media(segment.id, in: reopened).write(to: url)
            try await RecordingFixture.verify(url, segment: segment, count: 60)
        }

        @Test func singleFrameWithSilentTracks() async throws {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            defer { try? FileManager.default.removeItem(at: root) }
            let recorder = try writer()
            try recorder.frame(RecordingFixture.image(0))
            let (segment, bytes) = try recorder.finish()
            let url = root.appendingPathComponent("single.mov")
            try bytes.write(to: url)
            try await RecordingFixture.verify(url, segment: segment, count: 1)
        }

        @Test func interruptedAndResumed() throws {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            defer { try? FileManager.default.removeItem(at: root) }
            let store = RecordingStore(root: root)
            let first = try writer()
            try RecordingFixture.write(30, to: first, mic: true, system: true)
            let (segment, original) = try first.finish()
            let saved = try store.append(segment, bytes: original, to: nil)
            let abandoned = try writer()
            try RecordingFixture.write(8, to: abandoned, mic: true, system: true)
            abandoned.cancel()
            #expect(throws: RecordingWriterError.closed) { try abandoned.finish() }
            #expect(try store.open(saved.id) == saved)
            let next = try writer(false, false)
            try RecordingFixture.write(30, to: next, mic: false, system: false)
            let (second, bytes) = try next.finish()
            var failed = store
            failed.checkpoint = { if $0 == .beforePublish { throw CocoaError(.fileWriteOutOfSpace) } }
            #expect(throws: CocoaError.self) { try failed.append(second, bytes: bytes, to: saved) }
            let resumed = try store.append(second, bytes: bytes, to: store.open(saved.id))
            let tick = Int64(RecordingProject.timescale)
            let edits = RecordingEdits(cuts: [.init(start: tick / 2, end: tick + tick / 2)])
            let edited = try store.save(edits, to: resumed)
            #expect(throws: RecordingStoreError.changed) { try store.save(RecordingEdits(), to: resumed) }
            #expect(try store.open(saved.id).timeline().duration == tick)
            #expect(try store.media(segment.id, in: edited) == original)
            #expect(try store.media(second.id, in: edited) == bytes)
        }

        @Test func invalidCallbacks() throws {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            defer { try? FileManager.default.removeItem(at: root) }
            let recorder = try writer(true, false)
            defer { recorder.cancel() }
            #expect(throws: RecordingError.invalidTime) { try recorder.finish() }
            try recorder.frame(RecordingFixture.image(0))
            #expect(throws: RecordingWriterError.format) {
                try recorder.samples([1], on: .system, at: 0, enabled: true)
            }
            try recorder.samples([1], on: .microphone, at: 0, enabled: true)
            for offset in [-1, 0, 1470, Int.max] {
                #expect(throws: RecordingError.invalidTime) {
                    try recorder.samples([2], on: .microphone, at: offset, enabled: true)
                }
            }
        }
    }
#endif
