#if DEBUG
    import AVFoundation
    import Testing

    @testable import BetterMacScreenshot

    @MainActor
    struct RecordingReviewTests {
        @Test func replayEditSaveAndReopen() async throws {
            let name = UUID().uuidString
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            let defaults = try #require(UserDefaults(suiteName: name))
            defer {
                defaults.removePersistentDomain(forName: name)
                try? FileManager.default.removeItem(at: root)
            }
            let demo = RecordingDemo(directory: root, defaults: defaults)
            demo.mode = .recording
            demo.start()
            try await wait { demo.frames >= 3 }
            demo.ink.annotating = true
            demo.ink.tool = .pin
            let point = CGPoint(x: 0.3, y: 0.2)
            let size = demo.scene.selection.size
            demo.ink.drag(start: point, point: point, size: size, time: demo.timestamp)
            demo.ink.commit()
            demo.pause()
            try await wait { demo.phase == .paused }
            demo.resume()
            try await Task.sleep(for: .milliseconds(150))
            demo.stop()
            try await wait { demo.phase == .finished }
            let prior = try #require(demo.project)
            let store = RecordingStore(root: demo.directory)
            try await checkPlayback(prior, store)
            demo.ink.drag(start: point, point: CGPoint(x: 0.4, y: 0.7), size: size, time: demo.timestamp)
            demo.ink.commit()
            #expect(demo.edited)
            demo.cancel()
            #expect(demo.phase == .finished)
            demo.save()
            try await wait { !demo.saving }
            #expect(!demo.edited)
            #expect(throws: RecordingStoreError.changed) { try store.playbackFiles(for: prior) }
            let fresh = RecordingDemo(directory: root, defaults: defaults)
            fresh.reopen()
            try await wait { fresh.phase == .finished }
            #expect(fresh.project == demo.project)
            #expect(fresh.ink.marks == demo.ink.marks)
            #expect(fresh.ink.marks != prior.edits.marks)
            #expect(fresh.project?.segments == prior.segments)
        }

        private func checkPlayback(_ prior: RecordingProject, _ store: RecordingStore) async throws {
            let playback = RecordingPlayback(prior)
            try await playback.prepare(store)
            #expect(playback.ready && playback.muted)
            #expect(try prior.timeline().duration == Int64(playback.last + 1) * (RecordingMark.second / 30))
            playback.seek(2)
            #expect(playback.time == 2 * (RecordingMark.second / 30))
            playback.seek(Int.max)
            #expect(playback.frame == playback.last)
            playback.seek(-10)
            #expect(playback.frame == 0)
        }

        private func wait(_ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(8)
            while !condition() {
                try #require(ContinuousClock.now < deadline)
                try await Task.sleep(for: .milliseconds(20))
            }
        }
    }
#endif
