import AppKit
import Testing

@testable import BetterMacScreenshot

@MainActor
struct FeedbackWorkflowTests {
    private func annotate(_ model: InboxModel, region: Bool) throws {
        let context = try #require(
            CGContext(
                data: nil, width: 800, height: 500, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try #require(context.makeImage())
        model.edit(.live(image, region: region))
        let editor = EditorSession(model: model)
        editor.viewport.resize(CGSize(width: 440, height: 290), backing: 2)
        editor.addPin(at: CGPoint(x: 100, y: 100))
        editor.type(region ? "Explain tax" : "Show delivery date", for: try #require(editor.selection))
        editor.choose(.draw)
        editor.style(ink: .blue, width: 9)
        editor.begin(at: editor.viewport.display(CGPoint(x: 100, y: 100)))
        editor.drag(to: editor.viewport.display(CGPoint(x: 300, y: 300)))
        editor.end(at: editor.viewport.display(CGPoint(x: 400, y: 200)))
        editor.undo()
        editor.redo()
    }

    @Test("A session survives restart and exports matching freehand pixels in both delivery formats")
    func feedback() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = InboxModel(store: InboxStore(directory: root))
        await model.startReport("Checkout")
        try annotate(model, region: false)
        await model.save()
        try annotate(model, region: true)
        let draft = model.draft
        let renderer = PNGRenderer()
        let card = try await renderer.render(draft, request: .comments(.card, dark: false))
        let png = try await renderer.render(draft, request: .marksOnly)
        #expect(card.image.width > png.image.width)
        await model.save()
        let file = root.appending(path: "Total.png")
        try await png.write(to: file)

        let reopened = InboxModel(store: InboxStore(directory: root))
        await reopened.load()
        #expect(reopened.activeID == nil && reopened.snapshot.captures.count == 2)
        await reopened.open(draft.id)
        #expect(reopened.draft.marks == draft.marks && reopened.draft.pins == draft.pins)
        reopened.discard()
        let report = try #require(reopened.snapshot.reports.first)
        reopened.browse(report.id)
        await reopened.revise(report, members: Array(report.members.reversed()))
        reopened.startReview()
        await reopened.reviewTask?.value
        let review = try #require(reopened.review)
        #expect(review.pages.map(\.notes) == [["Explain tax"], ["Show delivery date"]])
        #expect(review.pages[0].png == png.data)
        let capture = try #require(reopened.snapshot.captures.first { $0.id == draft.id })
        let transfer = try await reopened.store.dragPNG(capture, files: TransferFiles(parent: root))
        #expect(try Data(contentsOf: transfer) == png.data)
        let folder = try await reopened.store.export(review, into: root)
        let moved = root.appending(path: "Offline")
        try FileManager.default.moveItem(at: folder, to: moved)
        let markdown = try String(contentsOf: moved.appending(path: "report.md"), encoding: .utf8)
        let links = try AttributedString(markdown: markdown).runs.compactMap(\.imageURL).map(\.relativeString)
        #expect(links == ["images/001.png", "images/002.png"])
        for url in [file, moved.appending(path: "images/001.png")] {
            let bitmap = try #require(NSBitmapImageRep(data: Data(contentsOf: url)))
            #expect(bitmap.pixelsWide == 800 && bitmap.pixelsHigh == 500)
            #expect(bitmap.colorAt(x: 200, y: 200)?.blueComponent ?? 0 > 0.6)
        }
    }
}

extension FeedbackWorkflowTests {
    @Test(
        "Both report entry points preserve the reviewed delivery after linked edits and deletion",
        arguments: [true, false])
    func lifecycle(startFirst: Bool) async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = InboxModel(store: InboxStore(directory: root))
        if startFirst { await model.startReport("Checkout") }
        for region in [false, true] {
            try annotate(model, region: region)
            await model.save()
        }
        if startFirst {
            model.collect(nil)
        } else {
            model.selection = Set(model.snapshot.captures.map(\.id))
            await model.startReport("Checkout")
        }
        let reopened = InboxModel(store: InboxStore(directory: root))
        await reopened.load()
        let report = try #require(reopened.snapshot.reports.first)
        reopened.browse(report.id)
        #expect(reopened.activeID == nil && report.members.count == 2)
        await reopened.prepareReview()
        let review = try #require(reopened.review)
        #expect(review.pages.map(\.notes) == [["Show delivery date"], ["Explain tax"]])
        let pdf = try await PDFRenderer().render(review)
        try reopened.remember(pdf)
        let folder = try await reopened.store.export(review, into: root)
        let selected = review.pages[0].id
        await reopened.editReviewed(selected)
        reopened.draft.pins[0].note = "Move the delivery date"
        await reopened.save()
        #expect(reopened.pdf == nil)
        await reopened.prepareReview()
        #expect(reopened.review?.pages.first?.notes == ["Move the delivery date"])
        reopened.closeReview()
        reopened.browse(nil)
        reopened.selection = [selected]
        #expect(reopened.affectedReports == ["Checkout"])
        await reopened.deleteSelection()
        #expect(reopened.snapshot.reports.first?.members == [review.pages[1].id])
        #expect(try Data(contentsOf: folder.appending(path: "images/001.png")) == review.pages[0].png)
        #expect(try String(contentsOf: folder.appending(path: "report.md"), encoding: .utf8) == review.markdown)
    }
}
