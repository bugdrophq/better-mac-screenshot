#if DEBUG
    import Foundation
    import Testing

    @testable import BetterMacScreenshot

    @MainActor
    struct RecordingSetupTests {
        @Test func preferencesAndCancellation() throws {
            let name = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: name))
            defer { defaults.removePersistentDomain(forName: name) }
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            let demo = RecordingDemo(directory: root, defaults: defaults)
            #expect(demo.options == RecordingOptions())
            for duration in [3, 5] {
                demo.mode = .recording
                demo.options = RecordingOptions(
                    microphone: false, system: true, cursor: false, clicks: true, countdown: duration)
                demo.start()
                demo.start()
                #expect(demo.phase == .countdown(duration))
                demo.cancel()
                #expect(demo.phase == .ready)
                #expect(demo.mode == nil)
                let reopened = RecordingDemo(directory: root, defaults: defaults)
                #expect(reopened.options == demo.options)
                #expect(!FileManager.default.fileExists(atPath: root.path))
            }
            demo.mode = .recording
            demo.sourceAvailable = false
            demo.options = RecordingOptions()
            demo.start()
            #expect(demo.phase == .ready)
            demo.micAvailable = false
            #expect(!demo.micEnabled)
            #expect(demo.options.microphone)
        }

        @Test func geometry() throws {
            var scene = DemoScene()
            let start = scene.window.origin
            scene.drag(from: start, to: CGPoint(x: 888, y: -300))
            #expect(scene.selection.maxX == 960)
            #expect(scene.selection.minY == 0)
            scene.source = .region
            let point = CGPoint(x: scene.region.maxX, y: scene.region.maxY)
            scene.drag(from: point, to: .zero)
            #expect(scene.region.size == CGSize(width: 80, height: 60))
            scene.drag(from: scene.region.origin, to: CGPoint(x: -200, y: -300))
            #expect(scene.region.origin == .zero)
            for source in DemoScene.Source.allCases {
                scene.source = source
                let image = try #require(RecordingCheckout(scene: scene).render())
                #expect(image.width == Int(scene.selection.width))
                #expect(image.height == Int(scene.selection.height))
            }
        }
    }
#endif
