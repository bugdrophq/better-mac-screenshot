#if DEBUG
    import SwiftUI

    struct DemoKeys {
        enum Action: CaseIterable { case screenshot, shelf, recording }
        var keys: [Action: String] = [.screenshot: "4", .shelf: "5", .recording: "6"]

        mutating func assign(_ key: String?, to action: Action, unavailable: Set<String> = []) -> Bool {
            if let key, unavailable.contains(key) || keys.contains(where: { $0.key != action && $0.value == key }) {
                return false
            }
            keys[action] = key
            return true
        }
    }

    @MainActor @Observable
    final class RecordingDemo {
        enum Mode: String, CaseIterable {
            case screenshot = "Screenshot"
            case recording = "Recording"
        }

        static let current: RecordingDemo? = {
            guard FixtureSession.recordingDemo, let id = FixtureSession.id,
                let defaults = FixtureSession.preferences
            else { return nil }
            return RecordingDemo(directory: FixtureSession.directory(for: id), defaults: defaults)
        }()

        let directory: URL
        let defaults: UserDefaults
        let keys = DemoKeys()
        enum Phase: Equatable {
            case ready
            case countdown(Int)
            case recording, pausing, paused, stopping, finished
        }
        let ink = RecordingInk()
        var timestamp: Int64 { Int64(max(0, frames - 1)) * (RecordingMark.second / 30) }
        var pointer: CGPoint?
        var frames = 0
        var project: RecordingProject?
        var failure: String?
        var saving = false
        var retry: RecordingPump?
        var phase = Phase.ready
        var options: RecordingOptions { didSet { options.save(defaults) } }
        var scene = DemoScene()
        var micAvailable = true
        var sourceAvailable = true
        var micEnabled: Bool { micAvailable && options.microphone }
        private var countdown: Task<Void, Never>?
        var mode: Mode?
        var selected = Mode.recording

        init(directory: URL, defaults: UserDefaults) {
            self.directory = directory.appendingPathComponent("RecordingDemo", isDirectory: true)
            self.defaults = defaults
            options = RecordingOptions.load(defaults)
        }

        func enter(_ next: Mode, model: InboxModel) {
            guard !saving, phase == .ready, !model.preventsCapture, !model.live.busy else { return }
            model.shelf.hide()
            selected = next
            mode = next
        }

        func start() {
            guard phase == .ready, selected == .recording, mode != nil, sourceAvailable else { return }
            guard options.countdown > 0 else {
                begin()
                return
            }
            phase = .countdown(options.countdown)
            countdown = Task { [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    guard let self, case .countdown(let remaining) = self.phase else { return }
                    if remaining == 1 {
                        self.begin()
                        return
                    }
                    self.phase = .countdown(remaining - 1)
                }
            }
        }

        private func begin() {
            guard sourceAvailable else {
                phase = .ready
                return
            }
            ink.reset()
            frames = 0
            project = nil
            runSegment()
        }

        func cancel() {
            guard !saving, !edited, !running || phase == .finished else { return }
            countdown?.cancel()
            scene.fee = false
            phase = .ready
            mode = nil
        }

        func monitor(_ model: InboxModel, window: NSWindow) -> Any? {
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window, weak model] event in
                guard let model, let window, event.window === window, window.attachedSheet == nil,
                    !model.preventsCapture, !event.isARepeat
                else { return event }
                if event.keyCode == 53 && self.mode != nil {
                    if self.ink.annotating, self.phase == .recording {
                        if self.ink.drawing != nil { self.ink.cancel() } else { self.ink.interact(at: self.timestamp) }
                    } else {
                        self.cancel()
                    }
                    return nil
                }
                let flags = event.modifierFlags.intersection([.control, .command, .shift, .option])
                guard flags == [.control, .option, .shift], let key = event.characters(byApplyingModifiers: []),
                    let action = self.keys.keys.first(where: { $0.value == key })?.key
                else { return event }
                switch action {
                case .screenshot: self.enter(.screenshot, model: model)
                case .recording: self.enter(.recording, model: model)
                case .shelf: if self.mode == nil { model.shelf.toggle() }
                }
                return nil
            }
        }
    }
#endif
