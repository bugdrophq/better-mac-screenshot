import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The preview, pasteboard and file all use this same flattened, full-resolution result.
struct AnnotatedPNG: Sendable {
    let layout: FeedbackLayout?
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
        case comments(FeedbackStyle, dark: Bool, edits: FeedbackEdits = FeedbackEdits())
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

    static func bitmap(width: Int, height: Int) throws -> CGContext {
        guard width > 0, height > 0, width <= 100_000_000 / height,
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { throw Failure.tooLarge }
        return context
    }

    func render(_ input: Shot, request: Request, redactions: [CGRect] = []) throws -> AnnotatedPNG {
        guard input.masks.isEmpty, !input.redactionInterrupted else { throw PixelRedactions.Failure.invalid }
        let shot = redactions.isEmpty ? input : try PixelRedactions(redactions, size: input.crop.size).replacing(input)
        guard let source = shot.image else { throw Failure.missingImage }
        let pins = shot.commentedPins
        let size = CGSize(width: source.width, height: source.height)
        let layout: FeedbackLayout?
        if case .comments(let style, let dark, let edits) = request, !pins.isEmpty {
            layout = try FeedbackLayout(image: size, pins: pins, style: style, dark: dark, edits: edits)
        } else {
            layout = nil
        }
        let width = Int(layout?.canvas.width ?? size.width)
        let height = Int(layout?.canvas.height ?? size.height)
        let context = try Self.bitmap(width: width, height: height)

        try Task.checkCancellation()
        layout?.background(in: context)
        let imageRect = layout.map { $0.flipped($0.source) } ?? CGRect(origin: .zero, size: size)
        draw(source, marks: shot.marks, in: imageRect, context: context)
        try drawPins(pins, in: imageRect, layout: layout, context: context)
        try Task.checkCancellation()
        guard let image = context.makeImage() else { throw Failure.encoding }
        return AnnotatedPNG(layout: layout, image: image, data: try Self.encode(image))
    }

    static func encode(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw Failure.encoding }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw Failure.encoding }
        return try flattened(data as Data)
    }

    // ImageIO can emit EXIF even for a newly rendered bitmap. Remove whole ancillary
    // chunks from our own encoder output, preserving color information and pixel data.
    private static func flattened(_ encoded: Data) throws -> Data {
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

    private func drawPins(_ pins: [Shot.Pin], in frame: CGRect, layout: FeedbackLayout?, context: CGContext) throws {
        let radius = min(18 * (layout?.scale ?? 1), min(frame.width, frame.height) / 2)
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
                context.setStrokeColor(layout?.accent ?? Ink.coral.cgColor)
                context.setLineWidth(2)
                context.strokePath()
            }
        }
        try layout?.drawComments(pins, centers: centers, in: context)
        for (index, center) in centers.enumerated() {
            Self.badge(index + 1, at: center, radius: radius, layout: layout, in: context)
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

    private static func badge(
        _ number: Int, at center: CGPoint, radius: CGFloat, layout: FeedbackLayout?, in context: CGContext
    ) {
        context.saveGState()
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.setFillColor(Ink.white.cgColor)
        context.fillEllipse(in: rect)
        context.setFillColor(layout?.accent ?? Ink.coral.cgColor)
        let rim = layout.map { min(radius / 4, 1.5 * $0.scale) } ?? 1.5
        context.fillEllipse(in: rect.insetBy(dx: rim, dy: rim))
        let fontSize = radius * min(1.05, 2.4 / CGFloat(String(number).count))
        let label = text(String(number), size: fontSize, color: layout?.dark == true ? .graphite : .white)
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

}
