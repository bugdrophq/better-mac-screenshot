import Foundation
import Testing

@testable import BetterMacScreenshot

@MainActor
struct EditorSessionTests {
    private func session() -> EditorSession {
        let model = CaptureModel()
        var shot = Shot()
        shot.crop = CGRect(x: 0, y: 0, width: 600, height: 400)
        model.edit(shot)
        let session = EditorSession(model: model)
        session.viewport.resize(CGSize(width: 640, height: 440), backing: 2)
        return session
    }

    @Test("Pin edits coalesce and moves preserve identity after undo and redo")
    func pins() throws {
        let editor = session()
        editor.addPin(at: CGPoint(x: 100, y: 100))
        let first = try #require(editor.selection)
        editor.type("T", for: first)
        editor.type("Total clips", for: first)
        editor.endNote()
        editor.undo()
        #expect(editor.snapshot.pins.isEmpty)
        editor.redo()
        #expect(editor.snapshot.pins.first?.note == "Total clips")
        editor.begin(at: CGPoint(x: 120, y: 120))
        editor.drag(to: CGPoint(x: 145, y: 155))
        editor.end(at: CGPoint(x: 170, y: 180))
        #expect(editor.selectedPin?.position == CGPoint(x: 150, y: 160))
        #expect(editor.selectedPin?.id == first)
        editor.undo()
        #expect(editor.snapshot.pins.first?.position == CGPoint(x: 100, y: 100))
        editor.addPin(at: .zero)
        editor.endNote()
        #expect(editor.canRedo)
        #expect(editor.snapshot.pins.count == 1)
        editor.focus(first)
        editor.deleteSelection()
        #expect(editor.snapshot.pins.isEmpty)
        editor.undo()
        #expect(editor.snapshot.pins.first?.note == "Total clips")
    }

    @Test("Moving a pin while typing keeps focus and leaves blank drafts out of undo")
    func activePinDrag() throws {
        let editor = session()
        editor.addPin(at: CGPoint(x: 100, y: 100))
        let id = try #require(editor.editingNote)
        let start = CGPoint(x: 120, y: 120)
        let end = CGPoint(x: 160, y: 160)
        editor.begin(at: start)
        editor.drag(to: end)
        editor.escape { Issue.record("Unexpected discard") }
        #expect(editor.editingNote == id)
        #expect(editor.selectedPin?.position == CGPoint(x: 100, y: 100))
        editor.begin(at: start)
        editor.end(at: end)
        #expect(!editor.canUndo)
        editor.type("Delivery", for: id)
        let request = editor.focusRequest
        editor.begin(at: end)
        editor.end(at: start)
        #expect(editor.editingNote == id && editor.focusRequest > request)
        editor.type("Delivery date", for: id)
        editor.endNote()
        editor.undo()
        #expect(editor.snapshot.pins.first?.note == "Delivery")
        editor.undo()
        #expect(editor.snapshot.pins.first?.position == CGPoint(x: 140, y: 140))
        editor.undo()
        #expect(editor.snapshot.pins.isEmpty)
    }

    @Test(
        "Draw, resize and style marks without losing prior geometry",
        arguments: [CaptureModel.Tool.arrow, .box, .draw])
    func editing(tool: CaptureModel.Tool) throws {
        let editor = session()
        editor.choose(tool)
        let end = CGPoint(x: 240, y: 240)
        editor.begin(at: CGPoint(x: 30, y: 30))
        editor.drag(to: CGPoint(x: 100, y: 100))
        editor.end(at: end)
        let initial = try #require(editor.selectedMark)
        #expect(initial.points.first == CGPoint(x: 10, y: 10))
        editor.begin(at: end)
        editor.end(at: CGPoint(x: 260, y: 260))
        #expect(editor.selectedMark?.bounds.maxX == 240)
        editor.style(ink: .blue, width: 9)
        #expect(editor.selectedMark?.ink == .blue)
        editor.undo()
        editor.undo()
        #expect(editor.snapshot.marks.first == initial)
        editor.choose(.select)
        editor.begin(at: CGPoint(x: 30, y: 30))
        editor.deleteSelection()
        #expect(editor.snapshot.marks.count == 1)
        editor.end(at: CGPoint(x: 80, y: 60))
        #expect(editor.selectedMark?.bounds.minX == 60)
        #expect(editor.selectedMark?.id == initial.id)
        editor.deleteSelection()
        #expect(editor.snapshot.marks.isEmpty)
        editor.undo()
        #expect(editor.snapshot.marks.first?.id == initial.id)
    }

    @Test("M1 rectangle handles ignore drag samples beyond the final corner")
    func overshoot() {
        let end = CGPoint(x: 80, y: 80)
        let box = Shot.Mark(tool: .box, points: [.zero, CGPoint(x: 150, y: 150), end])
        #expect(box.handles[2] == end)
        #expect(box.resized(handle: 0, to: CGPoint(x: 20, y: 20)).first == end)
    }

    @Test("Escape cancels an unfinished gesture and a click cannot leave an invisible arrow")
    func cancellation() {
        let editor = session()
        editor.choose(.arrow)
        let point = CGPoint(x: 180, y: 130)
        editor.begin(at: point)
        editor.end(at: point)
        #expect(!editor.canUndo)
        editor.begin(at: point)
        editor.drag(to: CGPoint(x: 320, y: 340))
        editor.escape { Issue.record("Unexpected discard") }
        editor.end(at: point)
        #expect(editor.snapshot.marks.isEmpty && editor.preview == nil)
    }
}
