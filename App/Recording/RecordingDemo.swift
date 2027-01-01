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
        var mode: Mode?
        var selected = Mode.recording

        init(directory: URL, defaults: UserDefaults) {
            self.directory = directory.appendingPathComponent("RecordingDemo", isDirectory: true)
            self.defaults = defaults
        }

        func enter(_ next: Mode, model: InboxModel) {
            guard !model.preventsCapture, !model.live.busy else { return }
            model.shelf.hide()
            selected = next
            mode = next
        }

        func cancel() {
            mode = nil
        }

        func monitor(_ model: InboxModel, window: NSWindow) -> Any? {
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window, weak model] event in
                guard let model, let window, event.window === window, window.attachedSheet == nil,
                    !model.preventsCapture, !event.isARepeat
                else { return event }
                if event.keyCode == 53 && self.mode != nil {
                    self.cancel()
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
