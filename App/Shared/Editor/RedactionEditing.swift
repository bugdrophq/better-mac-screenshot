import CoreGraphics
import Foundation

// Only pin targets affect collisions. Typing a note must not cancel an in-flight
// check or disable Save. History and destructive consent still compare full notes.
struct RedactionGeometry: Equatable {
    struct Target: Equatable {
        let id: UUID
        let position: CGPoint

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.id == rhs.id && lhs.position == rhs.position
        }
    }

    let pins: [Target]
    let marks: [Shot.Mark]
    let masks: [Shot.Mask]

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.pins == rhs.pins && lhs.marks == rhs.marks && lhs.masks == rhs.masks
    }
}

extension EditorSession {
    enum MaskAction {
        case draw
        case adjust(Shot.Mask, Int?)
    }

    var selectedMask: Shot.Mask? { model.draft.masks.first { $0.id == selection } }

    var hasSafeBase: Bool {
        !previewAreas.isEmpty && previewAreas == model.draft.masks && previewBase != nil
    }

    var validationKey: RedactionGeometry? {
        guard interaction == nil, !model.draft.masks.isEmpty else { return nil }
        let draft = model.draft
        return RedactionGeometry(
            pins: draft.pins.map { .init(id: $0.id, position: $0.position) },
            marks: draft.marks, masks: draft.masks)
    }

    var canDeliver: Bool {
        guard interaction == nil, !redacting, !model.draft.redactionInterrupted else { return false }
        return model.draft.masks.isEmpty || (checked != nil && checked == validationKey && conflicts.isEmpty)
    }

    func validateMasks() async {
        guard let key = validationKey else {
            if model.draft.masks.isEmpty {
                conflicts = []
                checked = nil
                previewBase = nil
                previewAreas = []
            }
            return
        }
        let shot = model.draft
        let cached = hasSafeBase ? previewBase : nil
        let task = Task.detached(priority: .userInitiated) {
            let plan = try PixelRedactions(shot.masks.map(\.rect), size: shot.crop.size)
            let ids = try plan.conflicts(in: shot)
            var base = shot
            base.pins = []
            base.marks = []
            let image = try cached ?? plan.replacing(base).image
            return (ids, image)
        }
        do {
            let (ids, image) = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
            guard !Task.isCancelled, validationKey == key else { return }
            conflicts = (shot.marks.map(\.id) + shot.pins.map(\.id)).filter(ids.contains)
            previewBase = image
            previewAreas = shot.masks
            checked = key
        } catch {
            guard !Task.isCancelled, validationKey == key else { return }
            checked = nil
            model.draft.redactionInterrupted = true
        }
    }

    func redact() {
        guard canRedact, interaction == nil else { return }
        choose(.select)
        redacting = true
    }

    func addCenteredMask() {
        guard canRedact, interaction == nil else { return }
        choose(.select)
        let center = viewport.pixel(viewport.center).clamped(to: rect)
        let width = min(120, rect.width)
        let height = min(32, rect.height)
        let area = CGRect(
            x: min(rect.width - width, max(0, (center.x - width / 2).rounded())),
            y: min(rect.height - height, max(0, (center.y - height / 2).rounded())), width: width, height: height)
        applyMask(.draw, rect: area)
    }

    func beginMask(at point: CGPoint) -> Bool {
        guard canRedact else { return false }
        if redacting {
            guard rect.contains(point) else { return true }
            interaction = Interaction(mode: .mask(.draw), start: point, before: snapshot)
            return true
        }
        guard model.tool == .select else { return false }
        if let mask = selectedMask {
            let corner = mask.handles.firstIndex { hypot($0.x - point.x, $0.y - point.y) * viewport.scale <= 9 }
            if corner != nil || mask.rect.contains(point) {
                startAdjustment(mask, corner: corner, point: point)
                return true
            }
        }
        if let mark = selectedMark, mark.hit(point, padding: 7 / viewport.scale) { return false }
        if let pin = selectedPin, hypot(pin.position.x - point.x, pin.position.y - point.y) * viewport.scale <= 15 {
            return false
        }
        guard let mask = model.draft.masks.last(where: { $0.rect.contains(point) }) else { return false }
        startAdjustment(mask, corner: nil, point: point)
        return true
    }

    private func startAdjustment(_ mask: Shot.Mask, corner: Int?, point: CGPoint) {
        endNote()
        selection = mask.id
        resizeCorner = corner
        interaction = Interaction(mode: .mask(.adjust(mask, corner)), start: point.clamped(to: rect), before: snapshot)
    }

    func maskArea(_ mode: MaskAction, from start: CGPoint, to point: CGPoint) -> CGRect? {
        let area: CGRect
        switch mode {
        case .draw:
            area = CGRect(origin: start, size: point - start)
        case .adjust(let mask, let corner):
            let delta = point - start
            if let corner {
                let anchor = mask.handles[(corner + 2) % 4]
                let handle = mask.handles[corner]
                let moved = CGPoint(x: handle.x + delta.width, y: handle.y + delta.height)
                area = CGRect(origin: anchor, size: moved - anchor)
            } else {
                let xPos = min(rect.width - mask.rect.width, max(0, mask.rect.minX + delta.width.rounded()))
                let yPos = min(rect.height - mask.rect.height, max(0, mask.rect.minY + delta.height.rounded()))
                area = CGRect(origin: CGPoint(x: xPos, y: yPos), size: mask.rect.size)
            }
        }
        return try? PixelRedactions([area], size: viewport.image).areas.first
    }

    func applyMask(_ mode: MaskAction, rect: CGRect) {
        let before = snapshot
        switch mode {
        case .draw:
            let mask = Shot.Mask(rect: rect)
            model.draft.masks.append(mask)
            // Only a new rectangle or explicit cancellation resolves an interrupted gesture.
            model.draft.redactionInterrupted = false
            selection = mask.id
            resizeCorner = nil
        case .adjust(let mask, _):
            guard let index = model.draft.masks.firstIndex(where: { $0.id == mask.id }) else { return }
            model.draft.masks[index].rect = rect
        }
        redacting = false
        lastMaskRemoved = false
        record(before)
    }

    func selectMask(_ mask: Shot.Mask) {
        choose(.select)
        selection = mask.id
        viewport.reveal(CGPoint(x: mask.rect.midX, y: mask.rect.midY))
    }

    func moveConflict(_ id: UUID) {
        choose(.select)
        selection = id
        if let pin = selectedPin { viewport.reveal(pin.position) }
        if let mark = selectedMark {
            selectMark(mark)
            viewport.reveal(CGPoint(x: mark.bounds.midX, y: mark.bounds.midY))
        }
    }

    func nudge(by delta: CGSize) -> Bool {
        guard editingNote == nil, interaction == nil else { return false }
        if let mask = selectedMask {
            let mode = MaskAction.adjust(mask, resizeCorner)
            let point = CGPoint(x: delta.width, y: delta.height)
            if let area = maskArea(mode, from: .zero, to: point) {
                applyMask(mode, rect: area)
                viewport.reveal(CGPoint(x: area.midX, y: area.midY))
            }
            return true
        }
        if let mark = selectedMark {
            let before = snapshot
            let start = mark.bounds.origin
            interaction = Interaction(mode: .moveMark(mark.id), start: start, before: before)
            drag(to: viewport.display(CGPoint(x: start.x + delta.width, y: start.y + delta.height)))
            interaction = nil
            record(before)
            return true
        }
        return nudgePin(by: delta)
    }

    func interrupt() {
        guard let action = interaction else { return }
        escape(discard: {})
        if case .mask = action.mode { model.draft.redactionInterrupted = true }
    }
}
