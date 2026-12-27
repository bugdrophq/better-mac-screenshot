import AppKit
import Testing

@testable import BetterMacScreenshot

@MainActor
struct RedactionEditingTests {
    private func session() throws -> EditorSession {
        let model = CaptureModel()
        model.edit(try PixelRedactionTests().sample(0))
        let editor = EditorSession(model: model)
        editor.canRedact = true
        editor.viewport.resize(CGSize(width: 680, height: 400), backing: 2)
        return editor
    }

    private func drag(_ editor: EditorSession, _ start: CGPoint, _ end: CGPoint) {
        editor.begin(at: editor.viewport.display(start))
        editor.drag(to: editor.viewport.display(end))
        editor.end(at: editor.viewport.display(end))
    }

    @Test("Selecting the original mask after an interrupted resize cannot unblock delivery")
    func interruptedResize() async throws {
        let editor = try session()
        editor.redact()
        let start = CGPoint(x: 30, y: 30)
        let end = CGPoint(x: 130, y: 80)
        drag(editor, start, end)
        await editor.validateMasks()
        let original = editor.snapshot
        editor.begin(at: editor.viewport.display(end))
        editor.drag(to: editor.viewport.display(CGPoint(x: 200, y: 100)))
        #expect(editor.provisionalMask != nil)
        editor.interrupt()
        let middle = CGPoint(x: 70, y: 50)
        drag(editor, middle, middle)
        await editor.validateMasks()
        #expect(editor.snapshot == original)
        #expect(editor.model.draft.redactionInterrupted && !editor.canDeliver)
        #expect(throws: PixelRedactions.Failure.invalid) { try editor.model.draft.sanitized() }
        editor.redact()
        drag(editor, start, CGPoint(x: 200, y: 100))
        await editor.validateMasks()
        #expect(editor.canDeliver)
    }

    @Test(
        "Both arrow orders block sharing. Moving, removing and undoing preserve exactly the intended mark",
        arguments: [true, false])
    func arrow(maskFirst: Bool) async throws {
        let editor = try session()
        let model = editor.model
        for mask in [maskFirst, !maskFirst] {
            if mask {
                editor.redact()
                drag(editor, CGPoint(x: 307, y: 144), CGPoint(x: 302, y: 139))
            } else {
                editor.choose(.arrow)
                drag(editor, CGPoint(x: 100, y: 150), CGPoint(x: 320, y: 150))
            }
        }
        let arrow = try #require(model.draft.marks.first)
        await editor.validateMasks()
        #expect(editor.conflicts == [arrow.id] && !editor.canDeliver)
        editor.moveConflict(arrow.id)
        editor.deleteSelection()
        await editor.validateMasks()
        #expect(editor.canDeliver && model.draft.marks.isEmpty)
        editor.undo()
        await editor.validateMasks()
        #expect(!editor.canDeliver && model.draft.marks == [arrow])
        editor.moveConflict(arrow.id)
        #expect(editor.nudge(by: CGSize(width: 0, height: 10)))
        await editor.validateMasks()
        #expect(editor.canDeliver && model.draft.marks.first?.id == arrow.id)
        editor.undo()
        await editor.validateMasks()
        #expect(!editor.canDeliver)
        editor.redo()
        await editor.validateMasks()
        let actual = try await PNGRenderer().prepareExport(model.draft)
        var reference = model.draft
        reference.masks.removeAll()
        reference.marks = [arrow]
        reference.marks[0].points = [CGPoint(x: 100, y: 160), CGPoint(x: 320, y: 160)]
        let renderer = PNGRenderer()
        let expected = try await renderer.render(
            reference, request: .marksOnly, redactions: model.draft.masks.map(\.rect))
        #expect(try await renderer.render(actual, request: .marksOnly).data == expected.data)
    }

    @Test("Mask adjustments, style changes and interruptions invalidate the previous result")
    func adjustments() async throws {
        let editor = try session()
        let model = editor.model
        editor.choose(.arrow)
        drag(editor, CGPoint(x: 100, y: 150), CGPoint(x: 320, y: 150))
        let mark = try #require(editor.selectedMark)
        editor.redact()
        drag(editor, CGPoint(x: 150, y: 153), CGPoint(x: 256, y: 190))
        await editor.validateMasks()
        #expect(editor.canDeliver)
        editor.moveConflict(mark.id)
        editor.style(width: 9)
        #expect(!editor.canDeliver)
        await editor.validateMasks()
        #expect(editor.conflicts == [mark.id])
        let mask = try #require(model.draft.masks.first)
        editor.selectMask(mask)
        editor.resizeCorner = 0
        #expect(editor.nudge(by: CGSize(width: 0, height: 10)))
        await editor.validateMasks()
        #expect(editor.canDeliver)
        let previous = editor.snapshot
        editor.begin(at: editor.viewport.display(CGPoint(x: 203, y: 175)))
        editor.drag(to: editor.viewport.display(CGPoint(x: 210, y: 160)))
        #expect(editor.provisionalMask != nil && !editor.canDeliver)
        editor.interrupt()
        #expect(editor.snapshot == previous && !editor.canDeliver)
        editor.redact()
        drag(editor, CGPoint(x: 20, y: 20), CGPoint(x: 60, y: 80))
        #expect(!model.draft.redactionInterrupted)
        editor.undo()
        editor.undo()
        editor.selectMask(mask)
        editor.deleteSelection()
        #expect(editor.lastMaskRemoved && model.draft.masks.isEmpty)
    }

    @Test("Pin targets cannot steal a mask gesture. Removing a pin also removes its note")
    func pins() async throws {
        let editor = try session()
        editor.addPin(at: CGPoint(x: 30, y: 30))
        let pin = try #require(editor.selectedPin)
        editor.type("Private", for: pin.id)
        editor.redact()
        drag(editor, pin.position, CGPoint(x: 110, y: 80))
        await editor.validateMasks()
        #expect(editor.conflicts == [pin.id])
        editor.moveConflict(pin.id)
        editor.deleteSelection()
        #expect(editor.model.draft.pins.isEmpty)
        editor.undo()
        editor.moveConflict(pin.id)
        #expect(editor.nudge(by: CGSize(width: -1, height: 0)))
        await editor.validateMasks()
        #expect(editor.canDeliver && editor.model.draft.pins.first?.note == "Private")
    }

    @Test("One thousand seeded move/undo/redo sequences retain a bounded history at both backing scales")
    func history() throws {
        let editor = try session()
        editor.addCenteredMask()
        let bounds = try #require(editor.selectedMask).rect
        var seed: UInt64 = 0xBEEF
        var expected = bounds
        for iteration in 0..<1000 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            let step: CGFloat = seed >> 63 == 0 ? -1 : 1
            editor.viewport.resize(
                CGSize(width: 500 + iteration % 30, height: 330), backing: CGFloat(1 + iteration % 2))
            editor.selectMask(try #require(editor.model.draft.masks.first))
            #expect(editor.nudge(by: CGSize(width: step, height: 0)))
            editor.undo()
            #expect(editor.model.draft.masks.first?.rect == expected)
            editor.redo()
            expected = expected.offsetBy(dx: step, dy: 0)
            #expect(editor.model.draft.masks.first?.rect == expected)
        }
        for _ in 0..<100 { editor.undo() }
        #expect(!editor.canUndo && editor.canRedo)
        editor.addCenteredMask()
        #expect(!editor.canRedo)
    }
}

extension RedactionEditingTests {
    @Test("Clicking the outside half of each edge handle at low zoom leaves coverage unchanged")
    func edgeHandles() async throws {
        let editor = try session()
        editor.viewport.zoom(to: 0.25)
        editor.redact()
        drag(editor, .zero, CGPoint(x: 640, y: 360))
        let mask = try #require(editor.selectedMask)
        for point in mask.handles {
            let exterior = CGPoint(x: point.x == 0 ? -8 : 648, y: point.y == 0 ? -8 : 368)
            drag(editor, exterior, exterior)
            #expect(editor.selectedMask == mask)
        }
        await editor.validateMasks()
        #expect(editor.hasSafeBase && editor.canDeliver)
        var reference = editor.model.draft
        reference.image = editor.previewBase
        _ = try PixelRedactions([mask.rect], size: reference.crop.size).verifiedPNG(reference)
    }

    @Test("Fractional display edges use the same sanitized source as the export", arguments: [1, 2])
    func scaledPreview(backing: Int) async throws {
        let editor = try session()
        editor.viewport.resize(CGSize(width: 537, height: 331), backing: CGFloat(backing))
        editor.viewport.zoom(to: 0.1)
        editor.redact()
        drag(editor, CGPoint(x: 101.5, y: 120.4), CGPoint(x: 198.7, y: 164.5))
        await editor.validateMasks()
        let actual = try #require(editor.previewBase)
        let sample = PixelRedactionTests()
        let expected = try editor.model.draft.sanitized()
        let image = try #require(expected.image)
        #expect(try sample.pixels(actual).elementsEqual(sample.pixels(image)))
    }
}

extension RedactionEditingTests {
    @Test("Editing a note reuses checked geometry without accepting a moved or removed pin")
    func checkedNote() async throws {
        let editor = try session()
        editor.addPin(at: CGPoint(x: 250, y: 180))
        let id = try #require(editor.selectedPin?.id)
        editor.type("first", for: id)
        editor.endNote()
        editor.addCenteredMask()
        await editor.validateMasks()
        let original = try #require(editor.validationKey)
        #expect(editor.canDeliver)
        let consent = RedactionConsent(editor.model.draft, editing: false, destination: nil, reports: [])
        editor.focus(id)
        for text in ["", "k", "ke", "keep", "keep · 日本語"] {
            editor.type(text, for: id)
            #expect(editor.validationKey == original && editor.canDeliver)
        }
        editor.endNote()
        #expect(consent != RedactionConsent(editor.model.draft, editing: false, destination: nil, reports: []))
        editor.undo()
        #expect(editor.canDeliver && editor.model.draft.pins.first?.note == "first")
        editor.redo()
        #expect(editor.canDeliver && editor.model.draft.pins.first?.note == "keep · 日本語")
        editor.moveConflict(id)
        #expect(editor.nudge(by: CGSize(width: 20, height: 0)))
        #expect(!editor.canDeliver && editor.validationKey != original)
        await editor.validateMasks()
        #expect(editor.conflicts == [id])
        editor.focus(id)
        editor.type("changed", for: id)
        #expect(!editor.canDeliver && editor.conflicts == [id])
        editor.type("", for: id)
        editor.endNote()
        #expect(editor.model.draft.pins.isEmpty && !editor.canDeliver)
        await editor.validateMasks()
        #expect(editor.canDeliver && editor.conflicts.isEmpty)
    }
}

extension RedactionEditingTests {
    @Test("The canvas describes the active redaction action and restores pin help")
    func redactionAccessibility() throws {
        let editor = try session()
        let surface = CanvasInput.Surface(editor: editor)
        editor.redact()
        surface.updateCanvasAccessibility()
        #expect(surface.accessibilityValue() as? String == "Redact")
        #expect(surface.accessibilityHelp()?.contains("add a redaction") == true)
        editor.addCenteredMask()
        surface.updateCanvasAccessibility()
        #expect(surface.accessibilityHelp()?.contains("move the redaction") == true)
        editor.resizeCorner = 1
        surface.updateCanvasAccessibility()
        #expect(surface.accessibilityHelp()?.contains("resize the redaction") == true)
        editor.choose(.pin)
        surface.updateCanvasAccessibility()
        #expect(surface.accessibilityHelp()?.contains("edits a pin") == true)
    }
}
