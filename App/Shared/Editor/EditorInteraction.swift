import CoreGraphics
import Foundation

extension EditorSession {
    enum Mode {
        case mask(MaskAction)
        case movePin(UUID)
        case moveMark(UUID)
        case resize(UUID, Int)
        case draw
        case pin
    }

    struct Interaction {
        let mode: Mode
        let start: CGPoint
        let before: Snapshot
    }

    func begin(at location: CGPoint) {
        interrupt()
        let pixel = viewport.pixel(location)
        if beginMask(at: pixel) { return }
        if model.tool == .draw {
            endNote()
            selection = nil
            guard rect.contains(pixel) else { return }
            interaction = Interaction(mode: .draw, start: pixel, before: snapshot)
            preview = Shot.Mark(tool: .draw, points: [pixel], ink: ink, thickness: thickness)
            return
        }
        let handle = selectedMark?.handles.firstIndex {
            let delta = viewport.display($0) - location
            return hypot(delta.width, delta.height) <= 9
        }
        if let mark = selectedMark, let handle {
            interaction = Interaction(mode: .resize(mark.id, handle), start: pixel, before: snapshot)
            return
        }
        guard rect.contains(pixel) else {
            endNote()
            selection = nil
            return
        }
        if let pin = model.draft.pins.last(where: { near($0, location) }) {
            if editingNote != pin.id { endNote() }
            selection = pin.id
            interaction = Interaction(mode: .movePin(pin.id), start: pixel, before: snapshot)
            return
        }
        endNote()
        let tool = model.tool
        let target = model.draft.marks.last {
            (tool == .select || $0.id == selection) && $0.hit(pixel, padding: 7 / viewport.scale)
        }
        if let target {
            selectMark(target)
            interaction = Interaction(mode: .moveMark(target.id), start: pixel, before: snapshot)
            return
        }
        selection = nil
        guard tool != .select else { return }
        let mode: Mode = tool == .pin ? .pin : .draw
        interaction = Interaction(mode: mode, start: pixel, before: snapshot)
        if tool != .pin {
            preview = Shot.Mark(tool: tool, points: [pixel], ink: ink, thickness: thickness)
        }
    }

    private func near(_ pin: Shot.Pin, _ location: CGPoint) -> Bool {
        let frame = CGRect(
            origin: viewport.origin,
            size: CGSize(
                width: viewport.image.width * viewport.scale, height: viewport.image.height * viewport.scale))
        let center = viewport.display(pin.position).clamped(to: frame.insetBy(dx: 13, dy: 13))
        return hypot(center.x - location.x, center.y - location.y) <= 15
    }

    func drag(to location: CGPoint) {
        guard let action = interaction else { return }
        let pixel = viewport.pixel(location).clamped(to: rect)
        let delta = pixel - action.start
        switch action.mode {
        case .mask(let mode): provisionalMask = maskArea(mode, from: action.start, to: pixel)
        case .pin: break
        case .draw:
            if preview?.tool == .draw {
                preview?.appendSample(pixel, scale: viewport.scale)
            } else {
                preview?.points = [action.start, pixel]
            }
        case .movePin(let id):
            guard let index = model.draft.pins.firstIndex(where: { $0.id == id }),
                let point = action.before.pins.first(where: { $0.id == id })?.position
            else { return }
            model.draft.pins[index].position = CGPoint(
                x: point.x + delta.width, y: point.y + delta.height
            ).clamped(to: rect)
        case .moveMark(let id): moveMark(id, action: action, delta: delta)
        case .resize(let id, let handle):
            guard let index = action.before.marks.firstIndex(where: { $0.id == id }) else { return }
            model.draft.marks[index].points = action.before.marks[index].resized(handle: handle, to: pixel)
        }
    }

    private func moveMark(_ id: UUID, action: Interaction, delta: CGSize) {
        guard let index = action.before.marks.firstIndex(where: { $0.id == id }) else { return }
        let mark = action.before.marks[index]
        let bounds = mark.bounds
        let deltaX = min(rect.maxX - bounds.maxX, max(-bounds.minX, delta.width))
        let deltaY = min(rect.maxY - bounds.maxY, max(-bounds.minY, delta.height))
        model.draft.marks[index].points = mark.points.map { CGPoint(x: $0.x + deltaX, y: $0.y + deltaY) }
    }

    func end(at location: CGPoint) {
        guard let action = interaction else { return }
        defer {
            preview = nil
            provisionalMask = nil
            interaction = nil
        }
        let delta = location - viewport.display(action.start)
        let click = hypot(delta.width, delta.height) < 3
        switch action.mode {
        case .mask(let mode):
            let end = viewport.pixel(location).clamped(to: rect)
            guard let area = maskArea(mode, from: action.start, to: end) else {
                model.draft.redactionInterrupted = true
                return
            }
            applyMask(mode, rect: area)
            return
        case .pin:
            addPin(at: action.start)
            return
        case .draw:
            drag(to: location)
            guard let preview,
                preview.tool == .draw || max(preview.bounds.width, preview.bounds.height) * viewport.scale >= 3
            else { return }
            model.draft.marks.append(preview)
            selection = preview.tool == .draw ? nil : preview.id
        case .movePin(let id) where click:
            model.draft.pins = action.before.pins
            focus(id)
            return
        case .movePin(let id) where editingNote == id:
            drag(to: location)
            focus(id)
            // Until the first text arrives, the pin has no independent undo history.
            guard let pin = selectedPin,
                !pin.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { return }
        default:
            drag(to: location)
        }
        record(action.before)
    }
}
