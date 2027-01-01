#if DEBUG
    import SwiftUI

    extension RecordingDemo {
        var status: String {
            switch phase {
            case .recording: "Recording"
            case .paused: "Paused"
            case .finished: "Review"
            default: "Saving…"
            }
        }

        var tip: String {
            if phase == .paused { return "Paused · Changes here will appear when you resume." }
            if phase == .pausing || phase == .stopping { return "Saving the recording…" }
            if ink.annotating { return "Draw inside the selection. Choose Interact to use the checkout." }
            if scene.fee { return "Delivery changed from Free to $5.00. Try marking the fee." }
            return "Click Continue to payment to reveal a delivery fee."
        }

        var running: Bool {
            switch phase {
            case .ready, .countdown: false
            default: true
            }
        }

        func runSegment() {
            let pump = RecordingPump(root: directory)
            phase = .recording
            failure = nil
            Task {
                var next = ContinuousClock.now
                var previous: DemoScene?
                var image: CGImage?
                do {
                    repeat {
                        if previous != scene {
                            image = RecordingCheckout(scene: scene).render()
                            previous = scene
                        }
                        guard let image else { throw RecordingWriterError.format }
                        try await pump.append(
                            image, pointer: options.cursor ? pointer : nil,
                            microphone: micEnabled, system: options.system)
                        frames += 1
                        next += .nanoseconds(33_333_333)
                        if phase == .recording && (!sourceAvailable || next.duration(to: .now) > .seconds(1)) {
                            failure = "Recording paused. The source or writer couldn’t keep up."
                            phase = .pausing
                        }
                        if phase == .recording { try await Task.sleep(until: next, clock: .continuous) }
                    } while phase == .recording
                    await finalize(pump)
                } catch {
                    await pump.discard()
                    failure = "Recording interrupted. Only previously saved segments are available."
                    ink.reset(project?.edits.marks ?? [])
                    frames = savedFrames
                    phase = .paused
                }
            }
        }

        private var savedFrames: Int {
            Int((project?.segments.reduce(Int64(0)) { $0 + $1.duration } ?? 0) / Int64(RecordingProject.timescale / 30))
        }

        func finalize(_ pump: RecordingPump) async {
            do {
                ink.cancel()
                let saved = try await pump.close(after: project, marks: ink.marks)
                project = saved
                defaults.set(saved.id.uuidString, forKey: "latestRecording")
                retry = nil
                if phase == .stopping { review() } else { phase = .paused }
            } catch {
                retry = pump
                phase = .paused
                failure = "Couldn’t save this segment. Retry before continuing."
            }
        }

        func discardFailedSegment() {
            guard let retry, phase == .paused else { return }
            self.retry = nil
            failure = nil
            frames = savedFrames
            resetInk()
            review()
            Task { await retry.discard() }
        }

        func retrySave() {
            guard let retry, phase == .paused else { return }
            phase = .pausing
            failure = nil
            Task { await finalize(retry) }
        }

        func pause() {
            if phase == .recording { phase = .pausing }
        }

        func resume() {
            guard phase == .paused, retry == nil, sourceAvailable else { return }
            runSegment()
        }

        func stop() {
            if phase == .recording { phase = .stopping }
            if phase == .paused && retry == nil { review() }
        }

        func review() {
            resetInk()
            phase = .finished
        }

        func interact(at point: CGPoint) {
            guard phase == .recording || phase == .paused else { return }
            guard !ink.annotating || phase == .paused else { return }
            let rect = scene.selection
            if phase == .recording, options.clicks, rect.contains(point) {
                ink.click(
                    at: CGPoint(
                        x: (point.x - rect.minX) / rect.width,
                        y: (point.y - rect.minY) / rect.height), time: timestamp)
            }
            let button = CGRect(x: scene.window.minX + 32, y: scene.window.maxY - 84, width: 592, height: 52)
            if button.contains(point) { scene.fee.toggle() }
        }
    }
#endif
