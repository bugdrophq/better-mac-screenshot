import CoreText
import Foundation

/// Pixel coordinates start at the top left, including the optional gutters and header.
struct FeedbackLayout: Sendable {
    struct Item: Sendable {
        let id: UUID
        let number: Int
        let frame: CGRect
    }

    private struct Row {
        let index: Int
        let pin: Shot.Pin
        let ordinate: CGFloat
        let left: Bool
        let height: CGFloat
    }

    let canvas: CGSize
    let source: CGRect
    let scale: CGFloat
    let style: FeedbackStyle
    let dark: Bool
    let title: String
    private(set) var items: [Item] = []

    init(
        image: CGSize, pins: [Shot.Pin], style: FeedbackStyle, dark: Bool,
        edits: FeedbackEdits = FeedbackEdits()
    ) throws {
        let caption = edits.title.trimmingCharacters(in: .whitespacesAndNewlines)
        title = caption.isEmpty ? "Screenshot feedback" : caption
        self.style = style
        self.dark = dark
        let unit = min(4, max(1, image.width / 650))
        scale = unit
        let inset = ceil((style == .card ? 30 : 12) * unit)
        let header = style == .card ? ceil(68 * unit) : 0
        let column = ceil(308 * unit)
        let sorted = pins.enumerated().sorted {
            ($0.element.position.x, $0.offset) < ($1.element.position.x, $1.offset)
        }
        let split = edits.placement.leftCount(pins: pins, width: image.width)
        let rows = try sorted.enumerated().map { rank, entry in
            let (index, pin) = entry
            try Task.checkCancellation()
            let height = try FeedbackText.height(pin.note, scale: unit)
            let move = edits.moves[pin.id]
            return Row(
                index: index, pin: pin, ordinate: move?.ordinate ?? pin.position.y,
                left: move?.left ?? (rank < split), height: height)
        }
        let left = rows.filter(\.left)
        let right = rows.filter { !$0.left }
        let leftWidth = left.isEmpty ? 0 : column
        let width = inset * 2 + image.width + leftWidth + (right.isEmpty ? 0 : column)
        let body = max(image.height, Self.span(left, unit), Self.span(right, unit))
        canvas = CGSize(width: width, height: inset * 2 + header + body)
        let top = inset + header
        source = CGRect(
            x: inset + leftWidth, y: top + floor((body - image.height) / 2),
            width: image.width, height: image.height)
        arrange(left, xPos: inset, top: top, height: body)
        arrange(right, xPos: source.maxX + ceil(34 * unit), top: top, height: body)
    }

    private static func span(_ rows: [Row], _ scale: CGFloat) -> CGFloat {
        rows.reduce(0) { $0 + $1.height + ceil(12 * scale) } + ceil(8 * scale)
    }

    private mutating func arrange(_ rows: [Row], xPos: CGFloat, top: CGFloat, height: CGFloat) {
        let ordered = rows.sorted { ($0.ordinate, $0.index) < ($1.ordinate, $1.index) }
        let gap = ceil(12 * scale)
        let width = floor(274 * scale)
        var remaining = Self.span(rows, scale) - ceil(8 * scale) - gap
        var cursor = top + floor(10 * scale)
        for row in ordered {
            let target = floor(source.minY + row.ordinate - row.height / 2)
            let origin = min(max(cursor, target), top + height - floor(10 * scale) - remaining)
            let rect = CGRect(x: xPos, y: origin, width: width, height: row.height)
            items.append(Item(id: row.pin.id, number: row.index + 1, frame: rect))
            cursor = rect.maxY + gap
            remaining -= row.height + gap
        }
    }

    func flipped(_ frame: CGRect) -> CGRect {
        CGRect(x: frame.minX, y: canvas.height - frame.maxY, width: frame.width, height: frame.height)
    }
}
