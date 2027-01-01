#if DEBUG
    import Foundation
    import Testing

    @testable import BetterMacScreenshot

    struct RecordingDemoTests {
        @Test func entryRequiresIsolatedSession() throws {
            let args = ["app", "--fixture-inbox", UUID().uuidString, "--recording-demo"]
            #expect(try FixtureSession.identifier(in: args, required: true) != nil)
            #expect(throws: CocoaError.self) { try FixtureSession.identifier(in: args) }
            for invalid in [["app", "--recording-demo"], args + ["--welcome"], args + ["--recording-demo"]] {
                #expect(throws: CocoaError.self) { try FixtureSession.identifier(in: invalid, required: true) }
            }
            #expect(!FixtureSession.recordingDemo)
        }

        @Test func localKeys() {
            for action in DemoKeys.Action.allCases {
                var keys = DemoKeys()
                let original = keys.keys
                for other in DemoKeys.Action.allCases where other != action {
                    #expect(keys.assign(original[other], to: action) == false)
                }
                #expect(keys.assign("7", to: action, unavailable: ["7"]) == false)
                #expect(keys.keys == original)
                #expect(keys.assign("8", to: action) == true)
                #expect(keys.keys[action] == "8")
                #expect(keys.assign(nil, to: action) == true)
                #expect(keys.keys[action] == nil)
            }
        }
    }
#endif
