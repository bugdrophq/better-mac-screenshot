import Foundation
import PDFKit
import Testing

@testable import BetterMacScreenshot

extension ReportReviewTests {
    @Test("PDF pages preserve review order and expire when a linked shot changes")
    func reportPDF() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let review = try #require(model.review)
        let pdf = try await PDFRenderer().render(review)
        let document = try #require(PDFDocument(data: pdf.data))
        #expect(document.pageCount == 2)
        let first = try #require(document.page(at: 0)?.string)
        #expect(first.contains("Delivery") && first.contains("Check tax.") && first.contains("Checkout"))
        #expect(document.page(at: 1)?.string?.contains("Cart") == true)
        #expect(document.string?.contains("Excluded") == false)
        try model.remember(pdf)
        model.closeReview()
        #expect(model.pdf != nil)
        let files = TransferFiles(parent: directory)
        let url = try await pdf.stage(in: model.store, files: files)
        #expect(try Data(contentsOf: url) == pdf.data)
        await model.open(review.pages[0].id)
        await model.save()
        #expect(model.pdf == nil)
        await #expect(throws: ReviewError.self) { try await pdf.stage(in: model.store, files: files) }
        #expect(try Data(contentsOf: url) == pdf.data)
    }

    @Test("Long Unicode comments paginate without clipping and PDF generation can be cancelled")
    func longPDF() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let review = try #require(model.review)
        let page = review.pages[0]
        let boundary = ReviewedPage(
            id: page.id, number: 1, png: page.png, width: page.width, height: page.height,
            notes: [Array(repeating: "Line", count: 9).joined(separator: "\n")])
        let pair = ReportReview(version: review.version, pages: [boundary, review.pages[1]])
        let short = try await PDFRenderer().render(pair)
        #expect(PDFDocument(data: short.data)?.pageCount == 2)
        let notes = [String(repeating: "Check total · café 日本語\n", count: 160) + "Last line"]
        let long = ReviewedPage(
            id: page.id, number: 1, png: page.png, width: page.width, height: page.height, notes: notes)
        let input = ReportReview(version: review.version, pages: [long, review.pages[1]])
        let rendered = try await PDFRenderer().render(input)
        let doc = try #require(PDFDocument(data: rendered.data))
        #expect(doc.pageCount > 3)
        #expect(doc.string?.contains("Last line") == true)
        #expect(doc.string?.contains("café") == true)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await PDFRenderer().render(input)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
