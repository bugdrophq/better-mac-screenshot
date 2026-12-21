import CoreGraphics
import Foundation
import Testing

@testable import BetterMacScreenshot

@MainActor
struct ReportReviewTests {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)

    func sample() async throws -> InboxModel {
        let model = InboxModel(store: InboxStore(directory: directory))
        await model.startReport("Checkout")
        for (index, note) in ["Cart", "Delivery", "Excluded"].enumerated() {
            if index == 2 { model.collect(nil) }
            let context = try #require(
                CGContext(
                    data: nil, width: 400 + index, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            let image = try #require(context.makeImage())
            var shot = Shot.live(image, region: false)
            shot.pins = [.init(position: CGPoint(x: 25, y: 25), note: "  ")]
            shot.pins.append(.init(position: CGPoint(x: 100, y: 90), note: note))
            if index == 1 {
                shot.pins.append(.init(position: CGPoint(x: 240, y: 90), note: "Check tax."))
            }
            model.edit(shot)
            await model.save()
        }
        let report = try #require(model.snapshot.reports.first)
        model.browse(report.id)
        await model.revise(report, members: Array(report.members.reversed()))
        await model.prepareReview()
        return model
    }

    @Test("Review preserves order, note numbering and original PNG dimensions")
    func preview() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let review = try #require(model.review)
        #expect(model.preventsCapture)
        #expect(review.pages.map(\.id) == model.filter?.members)
        #expect(review.pages.map(\.notes) == [["Delivery", "Check tax."], ["Cart"]])
        #expect(review.pages.map(\.number) == [1, 2])
        let image = try await review.pages[0].preview()
        #expect(image.width == 401 && image.height == 300)
        let id = review.pages[1].id
        await model.editReviewed(id)
        #expect(model.review == nil && model.editing)
        #expect(model.draft.id == id)
        model.draft.pins[0].note = "New text"
        await model.save()
        #expect(model.selection == [id])
        #expect(throws: ReviewError.self) { try review.version.validate(model.snapshot) }
        await model.prepareReview()
        #expect(model.review?.pages[1].notes == ["New text"])
    }

    @Test("A changed title, membership or order invalidates an older review")
    func stale() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let review = try #require(model.review)
        let report = review.version.report
        let renamed = ReportSummary(id: report.id, title: "Changed", members: report.members)
        let reordered = ReportSummary(id: report.id, title: report.title, members: Array(report.members.reversed()))
        let empty = ReportSummary(id: report.id, title: report.title, members: [])
        for changed in [renamed, reordered, empty] {
            var state = model.snapshot
            state.reports = [changed]
            #expect(throws: ReviewError.self) { try review.version.validate(state) }
        }
        let store = model.store
        _ = try await store.delete([review.pages[0].id])
        await #expect(throws: ReviewError.self) { try await store.review(review.version) }
        model.closeReview()
        await model.prepareReview()
        #expect(model.problem != nil && model.review == nil)
        #expect(model.filter?.members == [review.pages[1].id])
        model.problem = nil
        await model.prepareReview()
        #expect(model.review?.pages.map(\.id) == [review.pages[1].id])
    }
}
