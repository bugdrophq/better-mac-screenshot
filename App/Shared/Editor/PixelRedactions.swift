import CoreGraphics
import Foundation

/// Source pixels, top-left origin, with exclusive right and bottom edges.
/// The UI and exporter both use these exact rectangles.
struct PixelRedactions: Sendable {
    let areas: [CGRect]
    let size: CGSize

    enum Failure: LocalizedError {
        case invalid, conflict

        var errorDescription: String? {
            switch self {
            case .invalid: "Draw a rectangle inside the screenshot."
            case .conflict: "Move or remove the highlighted annotations before redacting."
            }
        }
    }

    init(_ rectangles: [CGRect], size: CGSize) throws {
        guard size.width.isFinite, size.height.isFinite, size.width >= 1, size.height >= 1,
            size.width.rounded() == size.width, size.height.rounded() == size.height,
            size.width <= 100_000_000 / size.height
        else { throw PNGRenderer.Failure.tooLarge }
        self.size = size
        let bounds = CGRect(origin: .zero, size: size)
        areas = try rectangles.map { rect in
            guard rect.origin.x.isFinite, rect.origin.y.isFinite, rect.size.width.isFinite, rect.size.height.isFinite,
                rect.maxX.isFinite, rect.maxY.isFinite, !rect.standardized.isEmpty
            else { throw Failure.invalid }
            let clipped = rect.standardized.intersection(bounds)
            guard !clipped.isNull, !clipped.isEmpty else { throw Failure.invalid }
            return clipped.integral
        }
    }

    func conflicts(in shot: Shot) throws -> Set<UUID> {
        var ids = Set<UUID>()
        let anchors = CGRect(x: 0, y: 0, width: size.width.nextDown, height: size.height.nextDown)
        for pin in shot.pins {
            let pixel = pin.position.clamped(to: anchors)
            if areas.contains(where: { $0.contains(pixel) }) { ids.insert(pin.id) }
        }
        for mark in shot.marks {
            try Task.checkCancellation()
            if try mark.paints(in: areas) { ids.insert(mark.id) }
        }
        return ids
    }

    func replacing(_ shot: Shot) throws -> Shot {
        guard let source = shot.image, size == CGSize(width: source.width, height: source.height),
            size == shot.crop.size, !areas.isEmpty
        else { throw Failure.invalid }
        guard try conflicts(in: shot).isEmpty else { throw Failure.conflict }
        try Task.checkCancellation()
        let context = try PNGRenderer.bitmap(width: source.width, height: source.height)
        context.setBlendMode(.copy)
        context.interpolationQuality = .none
        context.draw(source, in: CGRect(origin: .zero, size: size))
        context.setShouldAntialias(false)
        context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        for area in areas {
            try Task.checkCancellation()
            context.fill(CGRect(x: area.minX, y: size.height - area.maxY, width: area.width, height: area.height))
        }
        guard let image = context.makeImage() else { throw PNGRenderer.Failure.encoding }
        var result = shot
        result.image = image
        return result
    }
}

extension Shot.Mark {
    /// Rasterize only candidate tiles, using the actual export stroke, including
    /// arrowhead wings, antialiased round caps, joins and single-point strokes.
    func paints(in areas: [CGRect]) throws -> Bool {
        let pad = max(1, thickness ?? 3) / 2 + 1
        let bounds = path().boundingBoxOfPath.insetBy(dx: -pad, dy: -pad).integral
        for area in areas {
            let overlap = area.intersection(bounds)
            if overlap.isEmpty || overlap.isNull { continue }
            for top in stride(from: Int(overlap.minY), to: Int(overlap.maxY), by: 512) {
                for left in stride(from: Int(overlap.minX), to: Int(overlap.maxX), by: 512) {
                    try Task.checkCancellation()
                    let tile = CGRect(x: left, y: top, width: 512, height: 512).intersection(overlap)
                    if try paints(tile) { return true }
                }
            }
        }
        return false
    }

    private func paints(_ tile: CGRect) throws -> Bool {
        // Include neighboring samples to avoid clipping the antialiased stroke at a tile edge.
        let border = 2
        let context = try PNGRenderer.bitmap(width: Int(tile.width) + 2 * border, height: Int(tile.height) + 2 * border)
        guard let data = context.data else { throw PNGRenderer.Failure.encoding }
        memset(data, 0, context.bytesPerRow * context.height)
        context.translateBy(x: CGFloat(border) - tile.minX, y: tile.maxY + CGFloat(border))
        context.scaleBy(x: 1, y: -1)
        draw(in: context, scale: 1)
        // Never inspect row padding. Compare only the painted RGBA samples.
        let count = Int(tile.width) * 4
        let blank = [UInt8](repeating: 0, count: count)
        for row in border..<(context.height - border) {
            let line = data.advanced(by: row * context.bytesPerRow + border * 4)
            if memcmp(line, blank, count) != 0 { return true }
        }
        return false
    }
}
