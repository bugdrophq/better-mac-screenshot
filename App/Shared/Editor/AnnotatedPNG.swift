import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The preview, pasteboard and file all use this same flattened, full-resolution result.
struct AnnotatedPNG: Sendable {
    let image: CGImage
    let data: Data

    func write(to url: URL, createParent: Bool = false) async throws {
        try await Task.detached(priority: .userInitiated) {
            if createParent {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true)
            }
            try data.write(to: url, options: .atomic)
        }.value
    }
}

actor PNGRenderer {
    enum Request: Sendable, Equatable {
        case marksOnly
        case legend
    }

    enum Failure: LocalizedError {
        case missingImage, tooLarge, encoding, crowded

        var errorDescription: String? {
            switch self {
            case .missingImage: "No image is available."
            case .tooLarge: "This image is too large. Try exporting without comments."
            case .crowded: "Pins are too close together to export. Spread them out or remove some pins."
            case .encoding: "Couldn’t create the PNG."
            }
        }
    }

    func render(_ shot: Shot, request: Request) throws -> AnnotatedPNG {
        guard let source = shot.image else { throw Failure.missingImage }
        let pins = shot.commentedPins
        let legend = Legend(pins: request == .legend ? pins : [], width: source.width)
        let width = legend.width
        let height = source.height + legend.height
        guard height > 0, width <= 100_000_000 / height,
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { throw Failure.tooLarge }

        try Task.checkCancellation()
        let imageRect = CGRect(x: 0, y: legend.height, width: source.width, height: source.height)
        draw(source, marks: shot.marks, in: imageRect, context: context)
        try drawPins(pins, in: imageRect, context: context)
        legend.draw(in: context)
        try Task.checkCancellation()
        guard let image = context.makeImage() else { throw Failure.encoding }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw Failure.encoding }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw Failure.encoding }
        return AnnotatedPNG(image: image, data: try flattened(data as Data))
    }

    // ImageIO can emit EXIF even for a newly rendered bitmap. Remove whole ancillary
    // chunks from our own encoder output, preserving color information and pixel data.
    private func flattened(_ encoded: Data) throws -> Data {
        var offset = 8  // PNG signature
        var clean = Data()
        var start = 0
        while offset + 12 <= encoded.count {
            let length = encoded[offset..<(offset + 4)].reduce(0) { ($0 << 8) | Int($1) }
            let end = offset + 12 + length  // length, type, payload and checksum
            guard end <= encoded.count,
                let type = String(data: encoded[(offset + 4)..<(offset + 8)], encoding: .ascii)
            else { throw Failure.encoding }
            switch type {
            case "eXIf", "tEXt", "iTXt", "zTXt", "tIME":
                clean.append(encoded[start..<offset])
                start = end
            case "IEND":
                if start == 0 && end == encoded.count { return encoded }
                clean.append(encoded[start..<end])
                return clean
            default: break
            }
            offset = end
        }
        throw Failure.encoding
    }

    private func draw(_ image: CGImage, marks: [Shot.Mark], in frame: CGRect, context: CGContext) {
        context.draw(image, in: frame)
        context.saveGState()
        context.clip(to: frame)
        context.translateBy(x: frame.minX, y: frame.maxY)
        context.scaleBy(x: 1, y: -1)
        for mark in marks { mark.draw(in: context, scale: 1) }
        context.restoreGState()
    }

    private func drawPins(_ pins: [Shot.Pin], in frame: CGRect, context: CGContext) throws {
        let radius = min(18, min(frame.width, frame.height) / 2)
        let safe = frame.insetBy(dx: radius, dy: radius)
        var centers: [CGPoint] = []
        for pin in pins {
            try Task.checkCancellation()
            let target = CGPoint(x: frame.minX + pin.position.x, y: frame.maxY - pin.position.y)
            let desired = target.clamped(to: safe)
            let center = try placement(near: desired, in: safe, radius: radius, avoiding: centers)
            centers.append(center)
            if center != target {
                context.move(to: center)
                context.addLine(to: target)
                context.setStrokeColor(Ink.coral.cgColor)
                context.setLineWidth(2)
                context.strokePath()
            }
        }
        for (index, center) in centers.enumerated() {
            Self.badge(index + 1, at: center, radius: radius, in: context)
        }
    }

    private func placement(
        near point: CGPoint, in safe: CGRect, radius: CGFloat, avoiding used: [CGPoint]
    ) throws -> CGPoint {
        // Limit displacement so a crowded export cannot silently attach a note to a distant detail.
        let pitch = 2 * radius + 2
        for ring in 0...4 {
            let steps = max(1, ring * 12)
            for index in 0..<steps {
                let angle = 2 * CGFloat.pi * CGFloat(index) / CGFloat(steps)
                let offset = CGFloat(ring) * pitch
                let candidate = CGPoint(x: point.x + offset * cos(angle), y: point.y + offset * sin(angle))
                    .clamped(to: safe)
                if used.allSatisfy({ hypot($0.x - candidate.x, $0.y - candidate.y) >= 2 * radius }) {
                    return candidate
                }
            }
        }
        throw Failure.crowded
    }

    private static func badge(_ number: Int, at center: CGPoint, radius: CGFloat, in context: CGContext) {
        context.saveGState()
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.setFillColor(Ink.white.cgColor)
        context.fillEllipse(in: rect)
        context.setFillColor(Ink.coral.cgColor)
        context.fillEllipse(in: rect.insetBy(dx: 1.5, dy: 1.5))
        let fontSize = radius * min(1.05, 2.4 / CGFloat(String(number).count))
        let label = text(String(number), size: fontSize, color: .white)
        let line = CTLineCreateWithAttributedString(label)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: center.x - bounds.midX, y: center.y - bounds.midY)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    private static func text(_ string: String, size: CGFloat, color: Ink) -> NSAttributedString {
        let font = CTFontCreateWithName("HelveticaNeue-Medium" as CFString, size, nil)
        var attributes: [NSAttributedString.Key: Any] = [:]
        attributes[NSAttributedString.Key(kCTFontAttributeName as String)] = font
        attributes[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = color.cgColor
        return NSAttributedString(string: string, attributes: attributes)
    }

    private struct Legend {
        let width: Int
        let height: Int
        let rows: [(CTFramesetter, CGFloat)]

        init(pins: [Shot.Pin], width: Int) {
            let fullWidth = pins.isEmpty ? width : max(360, width)
            self.width = fullWidth
            let limit = CGSize(width: fullWidth - 88, height: 1_000_000)
            rows = pins.map { pin in
                let text = PNGRenderer.text(pin.note, size: 21, color: .graphite)
                let setter = CTFramesetterCreateWithAttributedString(text)
                let measured = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil, limit, nil)
                return (setter, max(32, ceil(measured.height) + 6))
            }
            height = rows.isEmpty ? 0 : 24 + rows.reduce(0) { $0 + Int($1.1) + 20 }
        }

        func draw(in context: CGContext) {
            guard height > 0 else { return }
            context.setFillColor(CGColor(srgbRed: 1, green: 0.99, blue: 0.97, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            var top = CGFloat(height) - 22
            for (index, row) in rows.enumerated() {
                PNGRenderer.badge(index + 1, at: CGPoint(x: 34, y: top - 14), radius: 15, in: context)
                let rect = CGRect(x: 64, y: top - row.1, width: CGFloat(width - 88), height: row.1)
                let path = CGPath(rect: rect, transform: nil)
                let frame = CTFramesetterCreateFrame(row.0, CFRange(), path, nil)
                context.textMatrix = .identity
                CTFrameDraw(frame, context)
                top -= row.1 + 20
            }
        }
    }
}
