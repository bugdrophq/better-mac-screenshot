import CoreGraphics
import Foundation
import ImageIO

extension Shot {
    struct Mask: Identifiable, Equatable, Sendable {
        let id = UUID()
        var rect: CGRect

        var handles: [CGPoint] {
            let far = CGPoint(x: rect.maxX, y: rect.maxY)
            return [rect.origin, CGPoint(x: far.x, y: rect.minY), far, CGPoint(x: rect.minX, y: far.y)]
        }
    }

    func sanitized() throws -> Shot {
        guard !redactionInterrupted, !masks.isEmpty else { throw PixelRedactions.Failure.invalid }
        let plan = try PixelRedactions(masks.map(\.rect), size: crop.size)
        var result = try plan.replacing(self)
        result.previewMasks = masks
        result.masks.removeAll()
        return result
    }
}

extension PixelRedactions {
    /// Verify the actual encoded base before allowing a destructive commit.
    func verifiedPNG(_ shot: Shot) throws -> Data {
        guard let image = shot.image else { throw PNGRenderer.Failure.missingImage }
        let png = try PNGRenderer.encode(image)
        guard let source = CGImageSourceCreateWithData(png as CFData, nil), CGImageSourceGetCount(source) == 1,
            let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil),
            decoded.width == image.width, decoded.height == image.height
        else { throw PNGRenderer.Failure.encoding }
        let buffer = try PNGRenderer.bitmap(width: image.width, height: image.height)
        buffer.draw(decoded, in: CGRect(origin: .zero, size: size))
        guard let pixels = buffer.data else { throw PNGRenderer.Failure.encoding }
        for area in areas {
            try Task.checkCancellation()
            var black = [UInt8](repeating: 0, count: Int(area.width) * 4)
            for index in stride(from: 3, to: black.count, by: 4) { black[index] = 255 }
            for row in Int(area.minY)..<Int(area.maxY) {
                let line = pixels.advanced(by: row * buffer.bytesPerRow + Int(area.minX) * 4)
                guard memcmp(line, black, black.count) == 0 else { throw PNGRenderer.Failure.encoding }
            }
        }
        return png
    }
}

extension PNGRenderer {
    func prepareExport(_ shot: Shot) throws -> Shot {
        guard !shot.redactionInterrupted, shot.previewMasks.isEmpty else { throw PixelRedactions.Failure.invalid }
        guard !shot.masks.isEmpty else { return shot }
        guard shot.revision == nil else { throw PixelRedactions.Failure.invalid }
        return try shot.sanitized()
    }
}
