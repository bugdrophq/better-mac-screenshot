import AppKit
import PDFKit
import Testing

@testable import BetterMacScreenshot

extension InboxStoreTests {
    @MainActor
    @Test(
        "A1/A2/A8/B10 Equal-sized captures, rapid opens, repeated save and linked deletion",
        arguments: [0, 50, 150, 500])
    func campaignSelection(delay: Int) async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let fixture = PixelRedactionTests()
        let sourceShot = try fixture.sample(0)
        let otherShot = try fixture.sample(1)
        for candidate in [sourceShot, otherShot] { _ = try await store.save(candidate, editing: false, reportID: nil) }
        let (_, rid) = try await store.startReport("Pair", selection: [sourceShot.id, otherShot.id])
        let model = InboxModel(store: store)
        await model.load()
        let edit = model.openSelection
        for index in 0..<10 {
            let id = index % 2 == 0 ? otherShot.id : sourceShot.id
            model.browse(index % 4 < 2 ? nil : rid)
            model.selection = [sourceShot.id, otherShot.id]
            await edit()
            #expect(!model.editing)
            model.selection = [id == otherShot.id ? sourceShot.id : otherShot.id]
            model.selection = [id]
            if index < 2 { try await Task.sleep(for: .milliseconds(delay)) }
            let pendingOpen = Task { await edit() }
            await edit()
            await pendingOpen.value
            try #require(model.editing && model.draft.id == id)
            model.discard()
        }
        model.browse(nil)
        model.selection = [otherShot.id]
        await edit()
        model.draft.masks = [.init(rect: fixture.first)]
        let consent = RedactionConsent(model.draft, editing: true, destination: nil, reports: model.snapshot.reports)
        let token = model.draft.writeID
        let repeatSave = Task { await model.save(consent: consent) }
        await model.save(consent: consent)
        await repeatSave.value
        #expect(!model.editing && model.problem == nil)
        let saved = try await store.open(otherShot.id)
        #expect(saved.revision == token && saved.masks.isEmpty)
        let original = try await store.open(sourceShot.id)
        #expect(try fixture.pixels(#require(original.image)) == fixture.pixels(#require(sourceShot.image)))
        model.selection = [sourceShot.id, otherShot.id]
        model.confirmDelete = true
        await edit()
        model.confirmDelete = false
        #expect(model.snapshot.captures.count == 2)
        model.selection = [otherShot.id]
        await model.deleteSelection()
        let last = try await InboxStore(directory: directory).load()
        #expect(last.captures.map(\.id) == [sourceShot.id] && last.reports.first?.members == [sourceShot.id])
    }

    @Test("A9/A10/B7/B9 stale membership, two different secrets, no resurrection after note edits")
    func campaignConsent() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixture = PixelRedactionTests()
        let store = InboxStore(directory: directory)
        let second = InboxStore(directory: directory)
        var pair = [UUID]()
        for color: CGFloat in [0, 1] {
            var item = try fixture.sample(color)
            item.pins = [.init(position: CGPoint(x: 40, y: 40), note: "QASecret737")]
            item.marks = [.init(tool: .arrow, points: [CGPoint(x: 450, y: 240), CGPoint(x: 510, y: 300)])]
            _ = try await store.save(item, editing: false, reportID: nil)
            pair.append(item.id)
        }
        let (_, first) = try await store.startReport("One", selection: Set(pair))
        let (both, _) = try await store.startReport("Two", selection: Set(pair))
        var draft = try await store.open(pair[1])
        draft.masks = [.init(rect: fixture.first)]
        let prior = RedactionConsent(draft, editing: true, destination: nil, reports: both.reports)
        #expect(prior.links.count == 2 && prior.message.contains("2 linked reports"))
        let originalReport = try #require(both.reports.first { $0.id == first })
        let reordered = try await second.revise(
            originalReport, title: originalReport.title, members: Array(originalReport.members.reversed()))
        await #expect(throws: InboxError.changed) {
            try await store.save(draft, editing: true, reportID: nil, consent: prior)
        }
        #expect(try await store.open(pair[1]).revision == draft.revision)
        var reference: [UInt8]?
        for id in pair {
            var candidate = try await store.open(id)
            candidate.masks = [.init(rect: fixture.first)]
            let consent = RedactionConsent(candidate, editing: true, destination: nil, reports: reordered.reports)
            _ = try await store.save(candidate, editing: true, reportID: nil, consent: consent)
            var edited = try await second.open(id)
            #expect(edited.pins[0].note == "QASecret737")
            let bytes = try fixture.pixels(#require(edited.image))
            if let reference { #expect(bytes.elementsEqual(reference)) } else { reference = bytes }
            edited.pins[0].note = "Revised"
            edited.marks = []
            _ = try await second.save(edited, editing: true, reportID: nil)
            var clean = try await store.open(id)
            clean.pins = []
            _ = try await store.save(clean, editing: true, reportID: nil)
            let reopened = try await InboxStore(directory: directory).open(id)
            #expect(try fixture.pixels(#require(reopened.image)).elementsEqual(bytes))
            #expect(reopened.masks.isEmpty && reopened.pins.isEmpty && reopened.marks.isEmpty)
        }
        let list = try await store.load()
        #expect(list.reports == reordered.reports)
        try await verifySanitizedFolders(store, list)
    }

    private func verifySanitizedFolders(_ store: InboxStore, _ list: InboxSnapshot) async throws {
        let dir = directory.appending(path: "Output")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        for report in list.reports {
            let review = try await store.review(ReportVersion(report, in: list))
            let pdf = try await PDFRenderer().render(review)
            let document = try #require(PDFDocument(data: pdf.data))
            let text = try #require(document.string)
            #expect(document.pageCount == 2 && text.contains(report.title))
            for secret in ["QASecret737", "Revised"] {
                #expect(!text.contains(secret) && pdf.data.range(of: Data(secret.utf8)) == nil)
            }
            let url = try await store.export(review, into: dir)
            let markdown = try String(contentsOf: url.appending(path: "report.md"), encoding: .utf8)
            #expect(!markdown.contains("QASecret737") && !markdown.contains("Revised"))
            #expect(markdown.contains("images/001.png") && markdown.contains("images/002.png"))
            let data = try Data(contentsOf: url.appending(path: "images/001.png"))
            #expect(try Data(contentsOf: url.appending(path: "images/002.png")) == data)
            #expect(data.range(of: Data("QASecret737".utf8)) == nil)
        }
    }

    @Test("A11/B4 pending and accepted copies corner both sides of the expiry boundary")
    func campaignExpiry() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let fixture = PixelRedactionTests()
        let sourceShot = try fixture.sample(1)
        let list = try await store.save(sourceShot, editing: false, reportID: nil)
        let item = try #require(list.captures.first)
        let files = TransferFiles(parent: directory)
        let delivered = try await store.dragPNG(item, files: files)
        let original = try Data(contentsOf: delivered)
        try await files.finish(delivered, accepted: true)
        let pending = try await store.dragPNG(item, files: files)
        let when = try #require(
            delivered.deletingLastPathComponent().resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate)
        let restart = TransferFiles(parent: directory)
        try await restart.resumeCleanup(now: when.addingTimeInterval(595))
        #expect(!FileManager.default.fileExists(atPath: pending.path))
        #expect(try Data(contentsOf: delivered) == original)
        try await restart.resumeCleanup(now: when.addingTimeInterval(600))
        #expect(!FileManager.default.fileExists(atPath: delivered.path))
    }
}

extension InboxStoreTests {
    @Test(
        "A11 committing during sourceShot blocked drag then retrying after refusal or delivery",
        arguments: [false, true])
    func campaignActiveDrag(accepted: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let files = TransferFiles(parent: directory)
        let fixture = PixelRedactionTests()
        let sourceShot = try fixture.sample(1)
        let initial = try await store.save(sourceShot, editing: false, reportID: nil)
        let item = try #require(initial.captures.first)
        let (linked, _) = try await store.startReport("Pair", selection: [sourceShot.id])
        let report = try #require(linked.reports.first)
        let review = try await store.review(ReportVersion(report, in: linked))
        let pdf = try await PDFRenderer().render(review)
        let old = try await pdf.stage(in: store, files: files)
        let url = try await store.dragPNG(item, files: files)
        let prior = try Data(contentsOf: url)
        let late = try await files.ticket([sourceShot.id])
        try #require(files.claims.begin(url))
        var draft = try await store.open(sourceShot.id)
        draft.masks = [.init(rect: fixture.first)]
        let confirmation = RedactionConsent(draft, editing: true, destination: nil, reports: linked.reports)
        await #expect(throws: InboxError.busy) {
            try await store.save(draft, editing: true, reportID: nil, consent: confirmation, files: files)
        }
        #expect(try await store.open(sourceShot.id).revision == item.revision)
        try await files.finish(url, accepted: accepted)
        let updated = try await store.save(draft, editing: true, reportID: nil, consent: confirmation, files: files)
        #expect(!FileManager.default.fileExists(atPath: old.path) && !pdf.matches(updated))
        #expect(FileManager.default.fileExists(atPath: url.path) == accepted)
        if accepted { #expect(try Data(contentsOf: url) == prior) }
        await #expect(throws: InboxError.changed) { try await files.stage(prior, filename: "late.png", ticket: late) }
        let fresh = try await store.dragPNG(#require(updated.captures.first), files: files)
        #expect(try Data(contentsOf: fresh) != prior)
        let freshReview = try await store.review(ReportVersion(report, in: updated))
        #expect(try Data(contentsOf: fresh) == freshReview.pages[0].png)
        try await files.finish(fresh, accepted: false)
    }

    @Test(
        "A12 recover replacement corner disk full before commit and lost reply after commit", arguments: [false, true])
    func campaignLostWrite(committed: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixture = PixelRedactionTests()
        let normal = InboxStore(directory: directory)
        let sourceShot = try fixture.sample(1)
        _ = try await normal.save(sourceShot, editing: false, reportID: nil)
        let (list, _) = try await normal.startReport("Linked", selection: [sourceShot.id])
        let writer = InboxStore(
            directory: directory,
            write: { context in
                if committed { try context.save() }
                throw CocoaError(.fileWriteOutOfSpace)
            })
        var candidate = try await writer.open(sourceShot.id)
        candidate.masks = [.init(rect: fixture.first)]
        let consent = RedactionConsent(candidate, editing: true, destination: nil, reports: list.reports)
        await #expect(throws: InboxError.unverified) {
            try await writer.save(candidate, editing: true, reportID: nil, consent: consent)
        }
        let reader = InboxStore(directory: directory)
        let recovered = try await reader.loadForLaunch().snapshot
        #expect(recovered.reports == list.reports && recovered.captures.count == 1)
        let actual = try await reader.open(sourceShot.id)
        #expect(actual.revision == (committed ? candidate.writeID : candidate.revision))
        let expected = committed ? try candidate.sanitized() : sourceShot
        #expect(try fixture.pixels(#require(actual.image)).elementsEqual(fixture.pixels(#require(expected.image))))
        let retry = try await reader.save(candidate, editing: true, reportID: nil, consent: consent)
        #expect(retry.reports == list.reports && retry.captures.count == 1)
        let final = try await reader.open(sourceShot.id)
        #expect(final.revision == candidate.writeID)
        _ = try PixelRedactions([fixture.first], size: fixture.size).verifiedPNG(final)
    }

    @MainActor
    @Test("B8 delayed preview cannot overwrite a new selection or mask", arguments: [0, 50, 150, 500])
    func campaignSwitch(delay: Int) async throws {
        let fixture = PixelRedactionTests()
        let model = CaptureModel()
        var source = try fixture.sample(1)
        source.masks = [.init(rect: fixture.first)]
        model.edit(source)
        let request = Task { try await PNGRenderer().prepareExport(source) }
        let other = try fixture.sample(0)
        model.edit(other)
        try await Task.sleep(for: .milliseconds(delay))
        let stale = try await request.value
        var deliveries = 0
        await #expect(throws: CocoaError.self) { try await model.publish(stale) { deliveries += 1 } }
        model.edit(source)
        model.draft.masks = [.init(rect: fixture.second)]
        await #expect(throws: CocoaError.self) { try await model.publish(stale) { deliveries += 1 } }
        let fresh = try await PNGRenderer().prepareExport(model.draft)
        try await model.publish(fresh) { deliveries += 1 }
        #expect(deliveries == 1)
    }
}
