import AppKit
import Testing

@testable import BetterMacScreenshot

@MainActor
struct CampaignEditingTests {
    func create(_ scale: CGFloat) throws -> EditorSession {
        let model = CaptureModel()
        model.edit(try PixelRedactionTests().sample(1))
        let editor = EditorSession(model: model)
        editor.canRedact = true
        editor.viewport.resize(CGSize(width: 703, height: 421), backing: scale)
        return editor
    }

    @Test("A5 three conflicts, partial fixes, note restoration and undo/redo", arguments: [1.0, 2.0])
    func threeConflicts(_ scale: Double) async throws {
        let editor = try create(scale)
        let model = editor.model
        let pin = Shot.Pin(position: CGPoint(x: 302, y: 135), note: "QASecret737")
        let keep = Shot.Pin(position: CGPoint(x: 63, y: 27), note: "Keep")
        model.draft.pins = [pin, keep]
        let arrow = Shot.Mark(tool: .arrow, points: [CGPoint(x: 100, y: 160), CGPoint(x: 350, y: 160)])
        let box = Shot.Mark(tool: .box, points: [CGPoint(x: 326, y: 110), CGPoint(x: 341, y: 140)])
        model.draft.marks = [arrow, box]
        editor.applyMask(.draw, rect: PixelRedactionTests().first)
        await editor.validateMasks()
        #expect(Set(editor.conflicts) == [pin.id, arrow.id, box.id] && !editor.canDeliver)
        editor.moveConflict(pin.id)
        editor.deleteSelection()
        await editor.validateMasks()
        #expect(Set(editor.conflicts) == [arrow.id, box.id] && !editor.canDeliver)
        #expect(model.draft.pins == [keep])
        editor.undo()
        await editor.validateMasks()
        #expect(model.draft.pins == [pin, keep] && editor.conflicts.count == 3 && !editor.canDeliver)
        editor.redo()
        editor.moveConflict(arrow.id)
        #expect(editor.nudge(by: CGSize(width: 0, height: 60)))
        await editor.validateMasks()
        #expect(editor.conflicts == [box.id] && !editor.canDeliver)
        editor.moveConflict(box.id)
        editor.deleteSelection()
        await editor.validateMasks()
        #expect(editor.canDeliver && model.draft.pins == [keep] && model.draft.marks.map(\.id) == [arrow.id])
        editor.undo()
        await editor.validateMasks()
        #expect(!editor.canDeliver && editor.conflicts == [box.id])
        editor.redo()
        await editor.validateMasks()
        #expect(editor.canDeliver)
        _ = try model.draft.sanitized()
    }

    @Test("A6 edge clamps, one pixel, corner crossing and zero width", arguments: [1.0, 2.0])
    func geometry(_ scale: Double) async throws {
        let editor = try create(scale)
        let box = CGRect(x: 600, y: 320, width: 40, height: 40)
        editor.applyMask(.draw, rect: box)
        let selected = try #require(editor.selectedMask)
        #expect(editor.nudge(by: CGSize(width: 100, height: 100)))
        #expect(editor.selectedMask?.rect == box)
        let mode = EditorSession.MaskAction.adjust(selected, 0)
        let corner = selected.handles[0]
        #expect(editor.maskArea(mode, from: corner, to: CGPoint(x: 640, y: 340)) == nil)
        let tiny = editor.maskArea(.draw, from: CGPoint(x: 640, y: 360), to: CGPoint(x: 639.9, y: 359.99))
        #expect(tiny == CGRect(x: 639, y: 359, width: 1, height: 1))
        let moved = editor.maskArea(.adjust(selected, 2), from: selected.handles[2], to: CGPoint(x: 590.9, y: 301.6))
        #expect(moved == CGRect(x: 590, y: 301, width: 10, height: 19))
        #expect(editor.nudge(by: CGSize(width: -1000, height: -1000)))
        #expect(editor.selectedMask?.rect == CGRect(x: 0, y: 0, width: 40, height: 40))
        await editor.validateMasks()
        #expect(editor.canDeliver)
    }
}
