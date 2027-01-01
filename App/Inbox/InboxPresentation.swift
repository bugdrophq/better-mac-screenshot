import Foundation

extension InboxModel {
    var discardMessage: String? {
        if verifyingSave { return "This discards only the open draft. The saved version is still unknown." }
        guard !draft.masks.isEmpty else { return nil }
        return reopening ? "The saved original will remain unchanged." : "Nothing will be added to the inbox."
    }

    var committedDraft: Bool {
        snapshot.captures.contains { $0.id == draft.id && $0.revision == draft.writeID }
    }

    func checkRedactionSave() async {
        guard verifyingSave, !working, !sharing else { return }
        await load()
        guard loaded else { return }
        if committedDraft {
            discard()
        } else if snapshot.captures.first(where: { $0.id == draft.id })?.revision == draft.revision {
            verifyingSave = false
        } else {
            problem = InboxError.changed.localizedDescription
        }
    }

    var active: ReportSummary? { snapshot.reports.first { $0.id == activeID } }
    var filter: ReportSummary? { snapshot.reports.first { $0.id == filterID } }
    var destination: String? { reopening ? nil : active?.title }

    var consent: RedactionConsent? {
        guard !draft.masks.isEmpty else { return nil }
        return RedactionConsent(draft, editing: reopening, destination: activeID, reports: snapshot.reports)
    }

    var visible: [CaptureSummary] {
        guard let filter else { return snapshot.captures }
        let byID = Dictionary(uniqueKeysWithValues: snapshot.captures.map { ($0.id, $0) })
        return filter.members.compactMap { byID[$0] }
    }

    var affectedReports: [String] {
        snapshot.reports.filter { !selection.isDisjoint(with: $0.members) }.map(\.title)
    }

    var showPinHint: Bool {
        editing && !reopening && tool == .pin && draft.pins.isEmpty && welcome?.offers(.pin) == true
    }

    func editReportMember(_ item: CaptureSummary, in reportID: UUID, fromPreview: Bool = false) async {
        guard !preventsCapture, !live.busy, filter?.id == reportID,
            !fromPreview || selection == [item.id],
            visible.contains(where: { $0.id == item.id && $0.revision == item.revision })
        else { return }
        selection = [item.id]
        await open(item.id)
    }

    func editReviewed(_ id: UUID) async {
        guard let review, review.version.report.members.contains(id), !working else { return }
        closeReview()
        selection = [id]
        await open(id)
    }

    func capture() {
        guard !preventsCapture else { return }
        #if DEBUG && FIXTURE_ONLY
            if let demo = RecordingDemo.current {
                demo.enter(.screenshot, model: self)
                return
            }
        #endif
        prepareForCapture()
        live.begin(self)
    }
}
