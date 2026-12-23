import CoreText
import Foundation

enum FeedbackText {
    private static func string(
        _ text: String, size: CGFloat, color: CGColor, bold: Bool = false
    ) -> NSAttributedString {
        let font = CTFontCreateWithName((bold ? "HelveticaNeue-Bold" : "HelveticaNeue-Medium") as CFString, size, nil)
        var attributes: [NSAttributedString.Key: Any] = [:]
        attributes[NSAttributedString.Key(kCTFontAttributeName as String)] = font
        attributes[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = color
        return NSAttributedString(string: text, attributes: attributes)
    }

    static func height(_ text: String, scale: CGFloat) throws -> CGFloat {
        let attributed = string(text, size: 20 * scale, color: Ink.graphite.cgColor)
        let setter = CTFramesetterCreateWithAttributedString(attributed)
        var fit = CFRange()
        let limit = CGSize(width: floor(194 * scale), height: 1_000_000)
        let measured = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil, limit, &fit)
        guard fit.length == attributed.length else { throw PNGRenderer.Failure.tooLarge }
        return ceil(max(60 * scale, measured.height + 32 * scale))
    }

    static func draw(_ text: String, scale: CGFloat, color: CGColor, rect: CGRect, in context: CGContext) throws {
        let attributed = string(text, size: 20 * scale, color: color)
        let setter = CTFramesetterCreateWithAttributedString(attributed)
        let area = CGRect(
            x: rect.minX + 54 * scale, y: rect.minY + 8 * scale,
            width: floor(194 * scale), height: rect.height - 24 * scale)
        let frame = CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: area, transform: nil), nil)
        guard CTFrameGetVisibleStringRange(frame).length == attributed.length else {
            throw PNGRenderer.Failure.tooLarge
        }
        context.textMatrix = .identity
        CTFrameDraw(frame, context)
    }

    static func label(
        _ text: String, size: CGFloat, color: CGColor, rect: CGRect,
        centered: Bool = true, in context: CGContext
    ) {
        let attributed = string(text, size: size, color: color, bold: true)
        let full = CTLineCreateWithAttributedString(attributed)
        let dots = CTLineCreateWithAttributedString(string("…", size: size, color: color, bold: true))
        let line = CTLineCreateTruncatedLine(full, rect.width, .end, dots) ?? full
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        context.saveGState()
        context.clip(to: rect)
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: centered ? rect.midX - bounds.midX : rect.minX, y: rect.midY - bounds.midY)
        CTLineDraw(line, context)
        context.restoreGState()
    }
}
