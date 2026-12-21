import Foundation
import Testing

@testable import BetterMacScreenshot

struct EditorCompatibilityTests {
    @Test("Version 1 annotations from M1 retain identifiers and pixel positions")
    func originalPayload() throws {
        let json = """
            {"version":1,"pins":[{"id":"ACF0CC00-FF34-4430-B7C6-27D001F5700A","position":[12.5,64],"note":"Tax"}],
             "marks":[{"id":"4033CB7D-CAC0-4142-A274-A28165C4D2C6","tool":"Arrow","points":[[0,0],[62,71]]}]}
            """
        let notes = try JSONDecoder().decode(CaptureContent.Notes.self, from: Data(json.utf8))
        #expect(notes.pins.first?.position == CGPoint(x: 12.5, y: 64))
        #expect(notes.marks.first?.points.last == CGPoint(x: 62, y: 71))
        #expect(notes.marks.first?.id.uuidString == "4033CB7D-CAC0-4142-A274-A28165C4D2C6")
    }

    #if DEBUG
        @Test("Fixture arguments fail closed and stores stay separate")
        func isolation() async throws {
            let flag = "--fixture-inbox"
            #expect(throws: CocoaError.self) { try FixtureSession.identifier(in: [flag]) }
            #expect(throws: CocoaError.self) { try FixtureSession.identifier(in: [flag, "/"]) }
            let id = UUID()
            #expect(throws: CocoaError.self) { try FixtureSession.identifier(in: [flag + "=" + id.uuidString]) }
            #expect(throws: CocoaError.self) { try FixtureSession.identifier(in: [flag, id.uuidString, flag]) }
            let identifier = try FixtureSession.identifier(in: [flag, id.uuidString])
            let parsed = try #require(identifier)
            let temporary = FixtureSession.directory(for: parsed)
            let sentinel = FixtureSession.directory(for: UUID())
            defer {
                try? FileManager.default.removeItem(at: temporary)
                try? FileManager.default.removeItem(at: sentinel)
            }
            _ = try await InboxStore(directory: sentinel).startReport("Sentinel", selection: [])
            let inbox = InboxStore(directory: temporary)
            let initial = try await inbox.load()
            #expect(initial.reports.isEmpty)
            _ = try await inbox.startReport("Fixture", selection: [])
            let after = try await InboxStore(directory: sentinel).load()
            #expect(after.reports.map(\.title) == ["Sentinel"])
        }
    #endif
}
