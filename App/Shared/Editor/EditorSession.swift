import SwiftUI

@MainActor
@Observable
final class EditorSession {
    struct Snapshot: Equatable {
        var pins: [Shot.Pin]
        var marks: [Shot.Mark]
        var masks: [Shot.Mask] = []
    }

    let model: CaptureModel
    var viewport: EditorViewport
    var selection: UUID? {
        didSet { if selection != oldValue { resizeCorner = nil } }
    }
    var canRedact = false
    var redacting = false
    var provisionalMask: CGRect?
    var resizeCorner: Int?
    var checked: RedactionGeometry?
    var previewBase: CGImage?
    var previewAreas: [Shot.Mask] = []
    var conflicts: [UUID] = []
    var lastMaskRemoved = false
    var editingNote: UUID?
    var ink = Ink.coral
    var thickness: CGFloat = 5
    var interaction: Interaction?
    var preview: Shot.Mark?
    var focusRequest = 0
    private var lastNote: UUID?
    private var pendingPin: UUID?
    private var past: [Snapshot] = []
    private var future: [Snapshot] = []

    init(model: CaptureModel) {
        self.model = model
        viewport = EditorViewport(image: model.draft.crop.size)
    }

    var rect: CGRect { CGRect(origin: .zero, size: viewport.image) }
    var snapshot: Snapshot { Snapshot(pins: model.draft.pins, marks: model.draft.marks, masks: model.draft.masks) }
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    var selectedMark: Shot.Mark? { model.draft.marks.first { $0.id == selection } }
    var selectedPin: Shot.Pin? { model.draft.pins.first { $0.id == selection } }

    func record(_ before: Snapshot, note: UUID? = nil) {
        guard before != snapshot else { return }
        if before.masks != model.draft.masks { lastMaskRemoved = model.draft.masks.isEmpty }
        if note == nil || lastNote != note {
            past.append(before)
            if past.count > 100 { past.removeFirst() }
        }
        lastNote = note
        future.removeAll()
    }

    func restore(_ value: Snapshot) {
        pendingPin = nil
        model.draft.pins = value.pins
        model.draft.marks = value.marks
        if value.masks != model.draft.masks { lastMaskRemoved = value.masks.isEmpty }
        model.draft.masks = value.masks
        selection = nil
        editingNote = nil
        lastNote = nil
    }

    func undo() {
        if pendingPin != nil {
            endNote()
            return
        }
        guard interaction == nil, let value = past.popLast() else { return }
        future.append(snapshot)
        restore(value)
    }

    func redo() {
        if pendingPin != nil { endNote() }
        guard interaction == nil, let value = future.popLast() else { return }
        past.append(snapshot)
        restore(value)
    }

    func choose(_ tool: CaptureModel.Tool) {
        guard interaction == nil else { return }
        redacting = false
        endNote()
        selection = nil
        model.tool = tool
    }

    func selectMark(_ mark: Shot.Mark) {
        endNote()
        selection = mark.id
        ink = mark.ink ?? .coral
        thickness = mark.thickness ?? 3
    }

    func style(ink: Ink? = nil, width: CGFloat? = nil) {
        if let ink { self.ink = ink }
        if let width { thickness = width }
        guard let index = model.draft.marks.firstIndex(where: { $0.id == selection }) else { return }
        let before = snapshot
        model.draft.marks[index].ink = self.ink
        model.draft.marks[index].thickness = thickness
        record(before)
    }

    func addPin(at point: CGPoint) {
        endNote()
        let pin = Shot.Pin(position: point.clamped(to: rect), note: "")
        model.draft.pins.append(pin)
        pendingPin = pin.id
        focus(pin.id)
    }

    func focus(_ id: UUID) {
        if editingNote != nil && editingNote != id { endNote() }
        guard let pin = model.draft.pins.first(where: { $0.id == id }) else { return }
        selection = id
        editingNote = id
        viewport.reveal(pin.position)
        focusRequest += 1
    }

    func type(_ text: String, for id: UUID) {
        guard let index = model.draft.pins.firstIndex(where: { $0.id == id }) else { return }
        var before = snapshot
        model.draft.pins[index].note = text
        if pendingPin == id {
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            before.pins.remove(at: index)
            pendingPin = nil
        }
        record(before, note: id)
    }

    func endNote() {
        defer {
            pendingPin = nil
            editingNote = nil
            lastNote = nil
        }
        guard let id = editingNote, let pin = model.draft.pins.first(where: { $0.id == id }),
            pin.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }
        model.draft.pins.removeAll { $0.id == id }
        if pendingPin == nil && past.last == snapshot { past.removeLast() }
        if selection == id { selection = nil }
    }

    @discardableResult
    func nudgePin(by delta: CGSize) -> Bool {
        guard editingNote == nil, interaction == nil, let selection,
            let index = model.draft.pins.firstIndex(where: { $0.id == selection })
        else { return false }
        let before = snapshot
        let point = before.pins[index].position
        let next = CGPoint(x: point.x + delta.width, y: point.y + delta.height).clamped(to: rect)
        model.draft.pins[index].position = next
        viewport.reveal(next)
        record(before)
        return true
    }

    func deleteSelection() {
        guard interaction == nil, let selection else { return }
        if pendingPin == selection {
            endNote()
            return
        }
        let before = snapshot
        model.draft.masks.removeAll { $0.id == selection }
        model.draft.marks.removeAll { $0.id == selection }
        model.draft.pins.removeAll { $0.id == selection }
        self.selection = nil
        editingNote = nil
        record(before)
    }

    func escape(discard: () -> Void) {
        if let interaction {
            if case .movePin(let id) = interaction.mode, editingNote == id {
                model.draft.pins = interaction.before.pins
                focus(id)
            } else {
                restore(interaction.before)
            }
            self.interaction = nil
            provisionalMask = nil
            preview = nil
        } else if editingNote != nil {
            endNote()
        } else if selection != nil || model.tool != .pin || redacting {
            choose(.pin)
        } else {
            discard()
        }
    }
}
