import SwiftUI

@Observable
@MainActor
final class InboxModel: CaptureModel {
    let store: InboxStore
    let shelf = ShelfController()
    var welcome: WelcomeState?
    var didSaveCapture: ((CaptureSummary) -> Void)?
    private(set) var snapshot = InboxSnapshot() {
        didSet {
            if let pdf, !pdf.matches(snapshot) { self.pdf = nil }
            if let review, (try? review.version.validate(snapshot)) == nil { closeReview() }
        }
    }
    private(set) var pdf: ReportPDF?

    func remember(_ document: ReportPDF) throws {
        try document.version.validate(snapshot)
        pdf = document
    }

    private(set) var working = false
    private(set) var loaded = false
    private(set) var loadFailed = false
    private(set) var activeID: UUID?
    private(set) var filterID: UUID?
    private(set) var reopening = false
    var selection = Set<UUID>()
    var problem: String?
    var showAccess = false
    private(set) var review: ReportReview?
    private(set) var exportedFolder: String?
    private(set) var exportTask: Task<Void, Never>?
    var reportSheet: ReportSheet?
    var showReport = false
    private(set) var reviewTask: Task<Void, Never>?
    var confirmDeleteReport = false
    var confirmDelete = false
    var confirmDiscard = false
    var verifyingSave = false

    init(store: InboxStore = InboxStore()) {
        self.store = store
        super.init()
        shelf.model = self
    }

    override var preventsCapture: Bool {
        welcome?.blocksCommands == true || sharing || review != nil || editing || working || reportSheet != nil
            || showReport
            || confirmDelete || confirmDiscard
            || confirmDeleteReport || problem != nil
    }

    override func publish(_ shot: Shot, perform: @MainActor () async throws -> Void) async throws {
        let lock = try await store.lockForPublication(shot)
        defer { lock?.release() }
        guard !working, !verifyingSave else { throw InboxError.busy }
        try await super.publish(shot, perform: perform)
    }

    override func prepareForCapture() {
        showAccess = true
    }

    override func selectionWillBegin() { shelf.suspend() }
    override func selectionDidStop() { shelf.resume() }

    func browse(_ id: UUID?) {
        filterID = id
        selection.removeAll()
    }

    func collect(_ id: UUID?) {
        activeID = id
        if let id { browse(id) }
    }

    func load() async {
        guard !loaded, !working else { return }
        working = true
        defer { working = false }
        loadFailed = false
        do {
            let launch = try await store.loadForLaunch()
            snapshot = launch.snapshot
            loaded = true
            welcome?.loaded(existingLibrary: launch.existingLibrary)
        } catch {
            loadFailed = true
            problem = "Couldn’t open the inbox. \(error.localizedDescription)"
        }
    }

    // SwiftUI can reuse a Return shortcut after the selected row changes.
    func openSelection() async {
        guard selection.count == 1, let id = selection.first, visible.contains(where: { $0.id == id }) else { return }
        await open(id)
    }

    func open(_ id: UUID) async {
        guard !preventsCapture, !live.busy else { return }
        working = true
        defer { working = false }
        do {
            let shot = try await store.open(id)
            reopening = true
            edit(shot)
        } catch {
            problem = "Couldn’t open the screenshot. \(error.localizedDescription)"
        }
    }

    func save(consent: RedactionConsent? = nil) async {
        guard editing, !working, !sharing, !verifyingSave else { return }
        working = true
        var saved: CaptureSummary?
        defer {
            working = false
            if let saved { didSaveCapture?(saved) }
        }
        do {
            snapshot = try await store.save(draft, editing: reopening, reportID: activeID, consent: consent)
            loaded = true
            if !reopening && filterID != nil { browse(activeID) }
            if !reopening {
                welcome?.dismiss(.capture)
                welcome?.dismiss(.pin)
                saved = snapshot.captures.first { $0.id == draft.id }
            }
            selection = [draft.id]
            closeEditor()
        } catch let error as InboxError where [.unverified, .changed, .missing].contains(error) {
            snapshot = InboxSnapshot()
            do {
                try await refreshLibrary()
            } catch {
                loaded = false
                loadFailed = true
            }
            if consent != nil && error == .unverified {
                verifyingSave = loadFailed
                if committedDraft {
                    closeEditor()
                    return
                }
            }
            problem = error.localizedDescription
        } catch {
            problem = "Couldn’t save. Your edits are still open. \(error.localizedDescription)"
        }
    }

    func discard() {
        guard !working, !sharing else { return }
        closeEditor()
        shelf.resume()
    }

    private func closeEditor() {
        verifyingSave = false
        editing = false
        reopening = false
        draft = Shot()
        live.returnToReviewer()
    }

}

extension InboxModel {
    func startReport(_ title: String) async {
        guard !working, !sharing else { return }
        working = true
        defer { working = false }
        do {
            let (updated, id) = try await store.startReport(title, selection: selection)
            snapshot = updated
            loaded = true
            if selection.isEmpty {
                collect(id)
            } else {
                browse(id)
            }
        } catch {
            problem = "Couldn’t start the report. \(error.localizedDescription)"
        }
    }

    func revise(_ report: ReportSummary, members: [UUID], title: String? = nil) async {
        guard !sharing, !working, !editing, !live.busy, filterID == report.id else { return }
        working = true
        defer { working = false }
        do {
            snapshot = try await store.revise(report, title: title ?? report.title, members: members)
            selection.formIntersection(members)
        } catch {
            problem = "Couldn’t update the report. \(error.localizedDescription)"
        }
    }

    func startReview() {
        guard reviewTask == nil, !preventsCapture, !live.busy else { return }
        reviewTask = Task {
            defer { reviewTask = nil }
            await prepareReview()
        }
    }

    func prepareReview() async {
        guard !preventsCapture, !live.busy, let filter else { return }
        working = true
        defer { working = false }
        do {
            let version = try ReportVersion(filter, in: snapshot)
            let prepared = try await store.review(version)
            try Task.checkCancellation()
            review = prepared
        } catch is CancellationError {
            return
        } catch ReviewError.changed {
            await refreshChangedReport()
        } catch {
            problem = error.localizedDescription
        }
    }

    private func refreshLibrary() async throws {
        snapshot = try await store.load()
        if filterID != nil && filter == nil { browse(nil) }
        if active == nil { activeID = nil }
        selection.formIntersection(visible.map(\.id))
        loaded = true
        loadFailed = false
    }

    func refreshChangedReport() async {
        closeReview()
        do {
            try await refreshLibrary()
            problem = ReviewError.changed.localizedDescription
        } catch {
            problem = "Couldn’t refresh the report. \(error.localizedDescription)"
        }
    }

    func closeReview() {
        review = nil
        exportedFolder = nil
    }

    func exportReport(to parent: URL) {
        guard let review, !working, !sharing else { return }
        working = true
        exportedFolder = nil
        exportTask = Task {
            defer {
                working = false
                exportTask = nil
            }
            do {
                let folder = try await store.export(review, into: parent)
                exportedFolder = folder.lastPathComponent
            } catch is CancellationError {
                return
            } catch ReviewError.changed {
                await refreshChangedReport()
            } catch {
                problem = "Couldn’t export the report. \(error.localizedDescription)"
            }
        }
    }

    func deleteReport(_ report: ReportSummary) async {
        guard filterID == report.id, review == nil, !editing, !working, !live.busy else { return }
        working = true
        defer { working = false }
        do {
            snapshot = try await store.deleteReport(report)
            if activeID == report.id { collect(nil) }
            browse(nil)
        } catch ReviewError.changed {
            await refreshChangedReport()
        } catch {
            problem = "Couldn’t delete the report. \(error.localizedDescription)"
        }
    }

    func deleteSelection() async {
        guard filterID == nil, !working, !sharing, !selection.isEmpty else { return }
        working = true
        defer { working = false }
        do {
            snapshot = try await store.delete(selection)
            selection.removeAll()
        } catch {
            problem = "Couldn’t delete the selection. \(error.localizedDescription)"
        }
    }
}
