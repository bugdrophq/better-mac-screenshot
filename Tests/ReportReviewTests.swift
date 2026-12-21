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

extension ReportReviewTests {
    @Test("Deleting a draft keeps shared captures, another active report and exported files")
    func deleteDraft() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let review = try #require(model.review)
        let folder = try await model.store.export(review, into: directory)
        let first = review.version.report
        model.closeReview()
        model.browse(nil)
        model.selection = Set(first.members)
        await model.startReport("Keep collecting")
        let other = try #require(model.filter)
        model.collect(other.id)
        model.browse(first.id)
        await model.deleteReport(first)
        #expect(model.activeID == other.id && model.filterID == nil)
        #expect(model.selection.isEmpty && model.snapshot.reports == [other])
        model.browse(other.id)
        await model.deleteReport(other)
        #expect(model.activeID == nil)
        let reloaded = try await InboxStore(directory: directory).load()
        #expect(reloaded.reports.isEmpty && reloaded.captures.count == 3)
        for page in review.pages {
            let url = folder.appending(path: "images").appending(path: page.filename)
            #expect(try Data(contentsOf: url) == page.png)
            let saved = try await model.store.open(page.id)
            #expect(saved.pins.map(\.note) == page.notes)
        }
    }

    @Test("Stale draft deletion refreshes the changed report and requires a new choice")
    func staleDeletion() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        model.closeReview()
        let original = try #require(model.filter)
        _ = try await model.store.revise(original, title: "New title", members: original.members)
        await model.deleteReport(original)
        #expect(model.problem != nil && model.filter?.title == "New title")
        #expect(model.snapshot.captures.count == 3)
    }

    @Test("Cancel a large review, retry, and export all pages in order")
    func largeReview() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = InboxModel(store: InboxStore(directory: directory))
        await model.startReport("Large report")
        let context = try #require(
            CGContext(
                data: nil, width: 1440, height: 900, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try #require(context.makeImage())
        for number in 1...24 {
            var shot = Shot.live(image, region: true)
            shot.pins = [.init(position: CGPoint(x: 200, y: 300), note: "Screen \(number)")]
            model.edit(shot)
            await model.save()
        }
        model.startReview()
        let task = try #require(model.reviewTask)
        task.cancel()
        await task.value
        #expect(model.reviewTask == nil && model.review == nil && model.problem == nil && !model.working)
        model.startReview()
        await model.reviewTask?.value
        let review = try #require(model.review)
        #expect(review.pages.count == 24)
        let folder = try await model.store.export(review, into: directory)
        for (index, page) in review.pages.enumerated() {
            #expect(page.notes == ["Screen \(index + 1)"])
            let url = folder.appending(path: "images").appending(path: page.filename)
            #expect(try Data(contentsOf: url) == page.png)
        }
    }
}
