import CoreText
import Foundation
import ImageIO

struct ReportPDF: Sendable {
    let version: ReportVersion
    let filename: String
    let data: Data

    func matches(_ snapshot: InboxSnapshot) -> Bool {
        (try? version.validate(snapshot)) != nil
    }

    func stage(in store: InboxStore, files: TransferFiles = .shared) async throws -> URL {
        let ticket = try await files.ticket(Set(version.report.members))
        try version.validate(await store.load())
        let url = try await files.stage(data, filename: filename, ticket: ticket)
        do {
            try Task.checkCancellation()
            try version.validate(await store.load())
            return url
        } catch {
            try await files.revoke(url)
            throw error
        }
    }
}

actor PDFRenderer {
    private let pageSize = CGRect(x: 0, y: 0, width: 612, height: 792)
    private let ink = CGColor(gray: 0.15, alpha: 1)
    private let accent = CGColor(red: 0.74, green: 0.22, blue: 0.15, alpha: 1)

    func render(_ review: ReportReview) throws -> ReportPDF {
        try Task.checkCancellation()
        let buffer = NSMutableData()
        var bounds = pageSize
        guard let consumer = CGDataConsumer(data: buffer),
            let context = CGContext(consumer: consumer, mediaBox: &bounds, nil)
        else { throw InboxError.image }
        for page in review.pages {
            try Task.checkCancellation()
            try draw(page, title: review.version.report.title, in: context)
        }
        context.closePDF()
        try Task.checkCancellation()
        return ReportPDF(version: review.version, filename: review.folderName + ".pdf", data: buffer as Data)
    }

    private func draw(_ page: ReviewedPage, title: String, in context: CGContext) throws {
        guard let source = CGImageSourceCreateWithData(page.png as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw ReviewError.page(page.number, "Invalid image.") }
        let text = NSMutableAttributedString()
        text.append(styled(title, size: 19, bold: true))
        for (index, note) in page.notes.enumerated() {
            text.append(styled("\n\n\(index + 1).  ", size: 13, bold: true))
            text.append(styled(note, size: 13))
        }
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        var offset = 0
        repeat {
            try Task.checkCancellation()
            context.beginPDFPage(nil)
            defer { context.endPDFPage() }
            let suffix = offset == 0 ? "" : "   ·   CONTINUED"
            let header = styled("SCREENSHOT  \(page.number)" + suffix, size: 11, bold: true)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: 36, y: 752)
            CTLineDraw(CTLineCreateWithAttributedString(header), context)
            let top = offset == 0 ? drawImage(image, in: context) - 20 : 726
            let rect = CGRect(x: 36, y: 36, width: 540, height: top - 36)
            let frame = CTFramesetterCreateFrame(
                framesetter, CFRange(location: offset, length: 0), CGPath(rect: rect, transform: nil), nil)
            let length = CTFrameGetVisibleStringRange(frame).length
            guard length > 0 else { throw ReviewError.page(page.number, "Couldn’t fit the comments.") }
            CTFrameDraw(frame, context)
            offset += length
        } while offset < text.length
    }

    private func drawImage(_ image: CGImage, in context: CGContext) -> CGFloat {
        let scale = min(540 / CGFloat(image.width), 477 / CGFloat(image.height))
        let width = CGFloat(image.width) * scale
        let height = CGFloat(image.height) * scale
        let rect = CGRect(x: pageSize.midX - width / 2, y: 730 - height, width: width, height: height)
        context.draw(image, in: rect)
        return rect.minY
    }

    private func styled(_ text: String, size: CGFloat, bold: Bool = false) -> NSAttributedString {
        let font = CTFontCreateWithName((bold ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
        let fontKey = NSAttributedString.Key(kCTFontAttributeName as String)
        let colorKey = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
        return NSAttributedString(string: text, attributes: [fontKey: font, colorKey: bold ? accent : ink])
    }
}
