import AppKit
import SwiftUI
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

    @Test("The freehand cursor leaves the canvas visible around the pencil")
    func transparentPencil() throws {
        let cursor = CanvasInput.Surface.pencil
        let data = try #require(cursor.image.tiffRepresentation)
        let pixels = try #require(NSBitmapImageRep(data: data))
        let thirdWidth = pixels.pixelsWide / 3
        let thirdHeight = pixels.pixelsHigh / 3
        // These points are inside the former circular background, away from the diagonal.
        for (column, row) in [(thirdWidth, thirdHeight), (2 * thirdWidth, 2 * thirdHeight)] {
            let color = try #require(pixels.colorAt(x: column, y: row))
            #expect(color.alphaComponent == 0)
        }
        let center = try #require(pixels.colorAt(x: pixels.pixelsWide / 2, y: pixels.pixelsHigh / 2))
        #expect(center.alphaComponent > 0.5)
        #expect(cursor.hotSpot == CGPoint(x: 4, y: 18))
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
        if tool == .draw {
            editor.choose(.select)
            let middle = CGPoint(x: 100, y: 100)
            editor.begin(at: middle)
            editor.end(at: middle)
        }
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

extension EditorSessionTests {
    @Test("Draw starts fresh on a pin, a stroke or an endpoint, even at zoom")
    func overlappingInk() throws {
        let editor = session()
        editor.viewport.zoom(to: 2)
        editor.addPin(at: CGPoint(x: 300, y: 200))
        editor.type("Total", for: try #require(editor.selection))
        editor.choose(.draw)
        let original = editor.snapshot
        let center = editor.viewport.center
        let tip = CGPoint(x: 400, y: center.y)
        editor.begin(at: center)
        editor.drag(to: CGPoint(x: 360, y: center.y + 1))
        editor.end(at: tip)
        let first = try #require(editor.snapshot.marks.first)
        #expect(first.points.first == editor.viewport.pixel(center))
        #expect(first.points.last == editor.viewport.pixel(tip))
        #expect(editor.selection == nil)
        editor.style(ink: .blue, width: 9)
        editor.begin(at: tip)
        editor.end(at: CGPoint(x: 365, y: 270))
        editor.begin(at: CGPoint(x: 355, y: center.y))
        editor.end(at: CGPoint(x: 355, y: 120))
        let complete = editor.snapshot
        #expect(complete.marks.count == 3)
        #expect(complete.marks.first == first)
        #expect(complete.pins == original.pins)
        #expect(complete.marks.last?.ink == .blue)
        editor.undo()
        #expect(editor.snapshot.marks.count == 2)
        editor.redo()
        #expect(editor.snapshot == complete)
        for _ in 0..<3 { editor.undo() }
        #expect(editor.snapshot == original)
    }
}

extension EditorSessionTests {
    @Test("A selected dot moves instead of resizing a zero-size box")
    func moveDot() throws {
        let editor = session()
        let point = editor.viewport.center
        editor.choose(.draw)
        editor.begin(at: point)
        editor.end(at: point)
        editor.choose(.select)
        editor.begin(at: point)
        editor.end(at: point)
        let dot = try #require(editor.selectedMark)
        let end = CGPoint(x: 400, y: 300)
        editor.begin(at: point)
        editor.end(at: end)
        #expect(editor.selectedMark?.points == [editor.viewport.pixel(end)])
        editor.undo()
        #expect(editor.snapshot.marks == [dot])
    }
}

extension EditorSessionTests {
    @Test("Arrow nudges use image pixels and respect text focus, zoom, bounds and undo")
    func movePinFromKeyboard() throws {
        let editor = session()
        editor.viewport.zoom(to: 3)
        let step = CGSize(width: -10, height: 1)
        editor.addPin(at: CGPoint(x: 6, y: 120))
        let pin = try #require(editor.selection)
        editor.type("Fix the tax label", for: pin)
        let typing = editor.nudgePin(by: step)
        #expect(!typing)
        editor.endNote()
        let moved = editor.nudgePin(by: step)
        #expect(moved && editor.selectedPin?.position == CGPoint(x: 0, y: 121))
        #expect(editor.selectedPin?.id == pin)
        editor.undo()
        #expect(editor.model.draft.pins.first?.position == CGPoint(x: 6, y: 120))
        editor.redo()
        #expect(editor.model.draft.pins.first?.position == CGPoint(x: 0, y: 121))
        let noSelection = editor.nudgePin(by: step)
        #expect(!noSelection)
    }
}

extension EditorSessionTests {
    @Test("Opening a comment collapses AppKit's initial selection once, after focus")
    func commentCaret() throws {
        let editor = session()
        let note = "café🌈"
        editor.addPin(at: .zero)
        let id = try #require(editor.editingNote)
        editor.type(note, for: id)
        editor.endNote()
        editor.focus(id)

        var caret = CommentCaret()
        caret.prepare(for: editor)
        #expect(caret.selection == nil)
        editor.type(note, for: id)
        caret.selection = TextSelection(range: note.startIndex..<note.endIndex)
        caret.focusChanged(true, editor: editor, pinID: id)
        #expect(caret.selection == TextSelection(insertionPoint: note.endIndex))

        caret.focusChanged(false, editor: editor, pinID: id)
        editor.endNote()
        let manual = TextSelection(range: note.startIndex..<note.index(after: note.startIndex))
        caret.selection = manual
        caret.focusChanged(true, editor: editor, pinID: id)
        #expect(editor.editingNote == id)
        #expect(caret.selection == manual)
    }

    @Test("Stale focus cannot reclaim a pin or override an edit")
    func staleCommentFocus() throws {
        let editor = session()
        editor.addPin(at: .zero)
        let id = try #require(editor.editingNote)
        editor.type("First", for: id)
        var caret = CommentCaret()
        caret.prepare(for: editor)
        editor.addPin(at: CGPoint(x: 30, y: 70))
        let other = try #require(editor.editingNote)
        caret.focusChanged(true, editor: editor, pinID: id)
        #expect(editor.editingNote == other)
        #expect(caret.selection == nil)

        editor.focus(id)
        caret.prepare(for: editor)
        editor.focus(id)
        caret.focusChanged(true, editor: editor, pinID: id)
        #expect(caret.selection == nil)

        caret.prepare(for: editor)
        editor.type("Edited", for: id)
        caret.focusChanged(true, editor: editor, pinID: id)
        #expect(caret.selection == nil)
    }
}
