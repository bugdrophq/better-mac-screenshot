#if DEBUG
    import SwiftUI

    @MainActor @Observable
    final class RecordingInk {
        var marks: [RecordingMark] = []
        var drawing: RecordingMark?
        var selection: UUID?
        var annotating = false
        var tool = RecordingMark.Tool.arrow
        var fade = 1.0
        private var origin: RecordingMark?
        private var history: [[RecordingMark]] = []
        private var future: [[RecordingMark]] = []

        var canUndo: Bool { !history.isEmpty }
        var canRedo: Bool { !future.isEmpty }

        func reset(_ saved: [RecordingMark] = []) {
            marks = saved
            history = []
            future = []
            cancel()
            annotating = false
            tool = .arrow
        }

        func cancel() {
            drawing = nil
            origin = nil
            selection = nil
        }

        func interact(at time: Int64) {
            cancel()
            annotating = false
            for index in marks.indices where marks[index].fadeStart == nil && marks[index].tool != .bookmark {
                marks[index].fadeStart = max(time, marks[index].start)
                marks[index].fadeTicks = Int64(fade * Double(RecordingMark.second))
            }
            // Undoing a live stroke must never resurrect an unfaded mark in Interact.
            history = []
            future = []
        }

        private func remember() {
            history.append(marks)
            if history.count > 80 { history.removeFirst() }
            future = []
        }

        func undo() {
            guard let prior = history.popLast() else { return }
            cancel()
            future.append(marks)
            marks = prior
        }

        func redo() {
            guard let next = future.popLast() else { return }
            cancel()
            history.append(marks)
            marks = next
        }

        func remove() {
            guard let selection else { return }
            remember()
            marks.removeAll { $0.id == selection }
            cancel()
        }

        func bookmark(at time: Int64) {
            remember()
            marks.append(RecordingMark(tool: .bookmark, start: time, points: []))
        }

        func click(at point: CGPoint, time: Int64) {
            marks.append(
                RecordingMark(
                    tool: .click, start: time, points: [point], fadeStart: time,
                    fadeTicks: RecordingMark.second / 2))
            future = []
        }

        func drag(start: CGPoint, point: CGPoint, size: CGSize, time: Int64) {
            if tool == .select {
                move(start: start, point: point, size: size, time: time)
                return
            }
            if drawing == nil {
                drawing = RecordingMark(tool: tool, start: time, points: [start])
                if tool == .pin { drawing?.number = (marks.compactMap(\.number).max() ?? 0) + 1 }
            }
            switch tool {
            case .pen: drawing?.points.append(point)
            case .pin: drawing?.points = [point]
            default: drawing?.points = [start, point]
            }
        }

        private func move(start: CGPoint, point: CGPoint, size: CGSize, time: Int64) {
            if origin == nil {
                origin = marks.last { $0.opacity(at: time) > 0 && $0.hit(start, size: size) }
                selection = origin?.id
            }
            guard let origin else { return }
            drawing = origin
            if origin.tool == .box || origin.tool == .arrow, let end = origin.points.last {
                if hypot((end.x - start.x) * size.width, (end.y - start.y) * size.height) < 12 {
                    drawing?.points[1] = point
                    return
                }
            }
            drawing?.points = origin.shifted(by: CGSize(width: point.x - start.x, height: point.y - start.y))
        }

        func commit() {
            defer {
                drawing = nil
                origin = nil
            }
            guard let drawing else { return }
            if let index = marks.firstIndex(where: { $0.id == drawing.id }) {
                guard marks[index] != drawing else { return }
                remember()
                marks[index] = drawing
            } else {
                remember()
                marks.append(drawing)
            }
            selection = drawing.id
        }
    }
#endif
