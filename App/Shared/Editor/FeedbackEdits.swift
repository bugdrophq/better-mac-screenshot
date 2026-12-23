import Foundation

/// These values belong to one export sheet and never enter the saved shot or preferences.
struct FeedbackEdits: Equatable, Sendable {
    enum Placement: String, CaseIterable, Sendable {
        case automatic = "Auto"
        case left = "Left"
        case right = "Right"
        case both = "Both"

        func leftCount(pins: [Shot.Pin], width: CGFloat) -> Int {
            switch self {
            case .left: return pins.count
            case .right: return 0
            case .both: return pins.count / 2
            case .automatic:
                let nearest = pins.count { $0.position.x < width / 2 }
                let minimum = pins.count >= 6 ? pins.count / 2 : 0
                return max(minimum, min(pins.count - minimum, nearest))
            }
        }
    }

    struct Move: Equatable, Sendable {
        let left: Bool
        let ordinate: CGFloat
    }

    var title = ""
    var placement = Placement.automatic {
        didSet { if placement != oldValue { moves.removeAll() } }
    }
    private(set) var moves: [UUID: Move] = [:]

    mutating func reset() {
        placement = .automatic
        moves.removeAll()
    }

    mutating func move(_ item: FeedbackLayout.Item, to point: CGPoint, in layout: FeedbackLayout) {
        let left = point.x < layout.source.midX
        // Anchor to the displayed order, including neighbors shifted by collision avoidance.
        for neighbor in layout.items where (neighbor.frame.midX < layout.source.midX) == left {
            moves[neighbor.id] = Move(left: left, ordinate: neighbor.frame.midY - layout.source.minY)
        }
        let target = min(layout.canvas.height, max(0, point.y))
        moves[item.id] = Move(left: left, ordinate: target - layout.source.minY)
    }

    mutating func reorder(_ item: FeedbackLayout.Item, earlier: Bool, in layout: FeedbackLayout) {
        let left = item.frame.midX < layout.source.midX
        let column = layout.items.filter { ($0.frame.midX < layout.source.midX) == left }
        guard let index = column.firstIndex(where: { $0.id == item.id }) else { return }
        let next = index + (earlier ? -1 : 1)
        guard column.indices.contains(next) else { return }
        let target = column[next].frame.midY + (earlier ? -1 : 1)
        move(item, to: CGPoint(x: item.frame.midX, y: target), in: layout)
    }
}
