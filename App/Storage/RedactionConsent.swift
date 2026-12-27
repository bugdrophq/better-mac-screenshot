import Foundation

struct RedactionConsent: Equatable, Sendable {
    let writeID: UUID
    let masks: [Shot.Mask]
    let pins: [Shot.Pin]
    let marks: [Shot.Mark]
    let editing: Bool
    let links: [ReportSummary]

    init(_ shot: Shot, editing: Bool, destination: UUID?, reports: [ReportSummary]) {
        writeID = shot.writeID
        masks = shot.masks
        pins = shot.pins
        marks = shot.marks
        self.editing = editing
        links = reports.filter { editing ? $0.members.contains(shot.id) : $0.id == destination }.map { report in
            guard !editing else { return report }
            return ReportSummary(id: report.id, title: report.title, members: report.members.filter { $0 != shot.id })
        }
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.writeID == rhs.writeID && lhs.editing == rhs.editing && lhs.links == rhs.links
            && lhs.masks == rhs.masks && lhs.pins == rhs.pins && lhs.marks == rhs.marks
    }

    var message: String {
        var text = "This can’t be undone."
        if editing, !links.isEmpty {
            text += links.count == 1 ? " This updates 1 linked report." : " This updates \(links.count) linked reports."
        } else if let report = links.first {
            text += " This adds the screenshot to “\(report.title)”."
        }
        return text + " Check comments and titles separately. Earlier copies may still contain the original."
    }
}

struct Replacement {
    var shot: Shot
    var png: Data?
    var before: RedactionJournal.State?

    init(
        _ input: Shot, consent: RedactionConsent?, editing: Bool, destination: UUID?,
        existing: StoredCapture?, reports: [ReportSummary]
    ) throws {
        guard !input.redactionInterrupted else { throw PixelRedactions.Failure.invalid }
        shot = input
        shot.pins = input.commentedPins
        if input.masks.isEmpty {
            guard consent == nil else { throw InboxError.changed }
            return
        }
        let required = RedactionConsent(input, editing: editing, destination: destination, reports: reports)
        guard consent == required else { throw InboxError.changed }
        if editing {
            guard let existing, existing.revision == input.revision || existing.revision == input.writeID
            else { throw InboxError.changed }
            if existing.revision != input.writeID { shot.image = try existing.open(thumbnail: false).image }
        }
        before = try RedactionJournal.State(id: input.id, item: existing, reports: reports)
        let plan = try PixelRedactions(input.masks.map(\.rect), size: input.crop.size)
        shot = try shot.sanitized()
        png = try plan.verifiedPNG(shot)
    }
}

extension Replacement {
    func verifyRetry(
        _ item: StoredCapture, editing: Bool, reportID: UUID?, reports: [ReportSummary]
    ) throws {
        let saved = try item.open(thumbnail: false)
        guard saved.pins == shot.pins, saved.marks == shot.marks, editing == (shot.revision != nil)
        else { throw InboxError.changed }
        if editing, png == nil {
            guard let output = saved.image, let input = shot.image,
                try PNGRenderer.encode(input) == PNGRenderer.encode(output)
            else { throw InboxError.changed }
        }
        if !editing {
            let links = reports.filter { $0.members.contains(shot.id) }.map(\.id)
            guard links == [reportID].compactMap({ $0 }),
                try StoredCapture(shot, verifiedPNG: png).content?.png == item.content?.png
            else { throw InboxError.changed }
        }
    }
}
