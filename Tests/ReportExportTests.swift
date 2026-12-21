import Foundation
import Testing

@testable import BetterMacScreenshot

extension ReportReviewTests {
    @Test("An exported report opens offline after moving, with only the reviewed PNGs")
    func offline() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let review = try #require(model.review)
        let files = FileManager.default
        let parent = directory.appending(path: "Exports")
        try files.createDirectory(at: parent, withIntermediateDirectories: false)
        let existing = parent.appending(path: "Checkout")
        try files.createDirectory(at: existing, withIntermediateDirectories: false)
        let url = try await model.store.export(review, into: parent)
        #expect(url.lastPathComponent == "Checkout 2")
        #expect(try files.contentsOfDirectory(atPath: existing.path).isEmpty)
        let moved = directory.appending(path: "Offline copy")
        try files.moveItem(at: url, to: moved)
        let names = try files.contentsOfDirectory(atPath: moved.path).sorted()
        #expect(names == ["images", "report.md"])
        let images = try files.contentsOfDirectory(atPath: moved.appending(path: "images").path).sorted()
        #expect(images == ["001.png", "002.png"])
        let markdown = try String(contentsOf: moved.appending(path: "report.md"), encoding: .utf8)
        #expect(!markdown.contains("Excluded"))
        #expect(markdown.contains("1. Delivery\n2. Check tax."))
        #expect(markdown.contains("1. Cart"))
        let document = try AttributedString(markdown: markdown)
        let links = document.runs.compactMap(\.imageURL).map(\.relativeString)
        #expect(links == ["images/001.png", "images/002.png"])
        for (link, page) in zip(links, review.pages) {
            let bytes = try Data(contentsOf: moved.appending(path: link))
            #expect(bytes == page.png)
        }
    }

    @Test("A failed second image and mid-write cancellation leave no output and allow retry")
    func partial() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let review = try #require(model.review)
        let store = model.store
        let parent = directory.appending(path: "Output")
        let files = FileManager.default
        try files.createDirectory(at: parent, withIntermediateDirectories: false)
        await #expect(throws: CocoaError.self) {
            try await store.export(review, into: parent) { data, url in
                if url.lastPathComponent == "002.png" { throw CocoaError(.fileWriteOutOfSpace) }
                try data.write(to: url)
            }
        }
        #expect(try files.contentsOfDirectory(atPath: parent.path).isEmpty)
        let exporting = Task.detached {
            try await store.export(review, into: parent) { data, url in
                try data.write(to: url)
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        await #expect(throws: CancellationError.self) { try await exporting.value }
        #expect(try files.contentsOfDirectory(atPath: parent.path).isEmpty)
        model.exportReport(to: parent)
        await model.exportTask?.value
        #expect(model.exportedFolder == "Checkout")
        #expect(try files.contentsOfDirectory(atPath: parent.path) == ["Checkout"])
    }

    @Test("Stale exports stop before writing and require another review")
    func staleExport() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let review = try #require(model.review)
        _ = try await model.store.delete([review.pages[0].id])
        let parent = directory.appending(path: "Output")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
        model.exportReport(to: parent)
        await model.exportTask?.value
        #expect(model.review == nil && model.problem != nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: parent.path).isEmpty)
    }

    @Test("Pasted markup stays literal and a title cannot name a parent path")
    func pastedText() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        model.closeReview()
        let report = try #require(model.filter)
        await model.revise(report, members: report.members, title: "../../[Checkout](bad)")
        await model.open(report.members[0])
        model.draft.pins[0].note = "![external](https://example.invalid/test.png)\n# Next <img src=x>"
        model.draft.pins[1].note = "1. First\n3. Third\nExpected\n===\n    # A"
        await model.save()
        await model.prepareReview()
        let review = try #require(model.review)
        #expect(!review.folderName.contains("/") && !review.folderName.hasPrefix("."))
        let document = try AttributedString(markdown: review.markdown)
        #expect(document.runs.compactMap(\.imageURL).count == 2)
        #expect(document.runs.compactMap(\.link).isEmpty)
        let text = String(document.characters)
        #expect(text.contains("# Next <img src=x>"))
        #expect(text.contains("1. First") && text.contains("3. Third") && text.contains("==="))
        #expect(text.contains("https://example.invalid/test.png"))
        #expect(text.contains("    # A"))
        model.closeReview()
        let renamed = try #require(model.filter)
        await model.revise(renamed, members: renamed.members, title: "Checkout.app")
        await model.prepareReview()
        #expect(model.review?.folderName == "Checkout.app Report")
    }
}
