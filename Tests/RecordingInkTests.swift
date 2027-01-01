#if DEBUG
    import Foundation
    import Testing

    @testable import BetterMacScreenshot

    @MainActor
    struct RecordingInkTests {
        let start = CGPoint(x: 0.2, y: 0.1)
        let end = CGPoint(x: 0.6, y: 0.8)
        let size = CGSize(width: 656, height: 432)

        @Test func persistentAndEditable() throws {
            let ink = RecordingInk()
            ink.annotating = true
            for tool in [RecordingMark.Tool.arrow, .box, .pen, .pin] {
                ink.tool = tool
                ink.drag(start: start, point: end, size: size, time: 1)
                ink.commit()
                #expect(ink.annotating)
                #expect(ink.tool == tool)
            }
            ink.bookmark(at: 4)
            #expect(ink.marks[3].number == 1)
            #expect(ink.marks.count == 5)
            ink.interact(at: 7)
            #expect(!ink.annotating)
            #expect(ink.marks[2].opacity(at: 0) == 0)
            #expect(ink.marks[2].opacity(at: 7 + RecordingMark.second / 2) == 0.5)
            #expect(ink.marks[3].opacity(at: 7 + RecordingMark.second) == 0)
            #expect(ink.marks[4].fadeStart == nil)
            ink.tool = .select
            ink.drag(start: end, point: start, size: size, time: 5)
            ink.commit()
            #expect(abs(ink.marks[3].points[0].x - start.x) < 0.001)
            ink.undo()
            #expect(ink.marks[3].points == [end])
            ink.redo()
            #expect(ink.marks[3].points != [end])
        }

        @Test func resizeAndDelete() {
            let ink = RecordingInk()
            ink.tool = .box
            ink.drag(start: start, point: end, size: size, time: 0)
            ink.commit()
            ink.tool = .select
            let corner = CGPoint(x: 0.8, y: 0.9)
            ink.drag(start: end, point: corner, size: size, time: 1)
            ink.commit()
            #expect(ink.marks.first?.points == [start, corner])
            ink.remove()
            #expect(ink.marks.isEmpty)
            ink.undo()
            #expect(ink.marks.count == 1)
        }

        @Test func routing() throws {
            let name = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: name))
            defer { defaults.removePersistentDomain(forName: name) }
            let demo = RecordingDemo(directory: FileManager.default.temporaryDirectory, defaults: defaults)
            demo.phase = .recording
            demo.options.clicks = true
            demo.ink.annotating = true
            demo.interact(at: CGPoint(x: 410, y: 440))
            #expect(!demo.scene.fee)
            #expect(demo.ink.marks.isEmpty)
            demo.ink.interact(at: 0)
            demo.interact(at: CGPoint(x: 410, y: 440))
            #expect(demo.scene.fee)
            #expect(demo.ink.marks.map(\.tool) == [.click])
        }

        @Test func revisionSafety() throws {
            let files = FileManager.default
            let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try files.createDirectory(at: directory, withIntermediateDirectories: false)
            defer { try? files.removeItem(at: directory) }
            let store = RecordingStore(root: directory)
            let source = RecordingSegment(id: UUID(), width: 96, height: 64, duration: 50, tracks: [.video])
            let prior = try store.append(source, bytes: Data([42]), to: nil)
            #expect(prior.version == 1)
            let ink = RecordingInk()
            ink.drag(start: start, point: end, size: size, time: 1)
            ink.commit()
            let saved = try store.save(RecordingEdits(marks: ink.marks), to: prior)
            #expect(saved.version == 2)
            #expect(throws: RecordingStoreError.changed) { try store.save(prior.edits, to: prior) }
            ink.bookmark(at: 50)
            #expect(throws: RecordingError.invalidProject) {
                try store.save(RecordingEdits(marks: ink.marks), to: saved)
            }
            #expect(try store.open(saved.id) == saved)
            #expect(try store.media(source.id, in: saved) == Data([42]))
        }
    }
#endif
