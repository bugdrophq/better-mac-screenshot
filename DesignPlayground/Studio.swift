import SwiftUI

@MainActor
@Observable
final class Studio: CaptureModel {
    enum Study: String, CaseIterable {
        case capture = "Capture"
        case annotate = "Annotate"
        case inbox = "Inbox"
        case report = "Report"
        case export = "Export"

        var icon: String {
            switch self {
            case .capture: "viewfinder"
            case .annotate: "mappin.and.ellipse"
            case .inbox: "tray"
            case .report: "doc.text"
            case .export: "square.and.arrow.up"
            }
        }
    }

    var study = Study.capture
    enum CaptureMode: String, CaseIterable {
        case live = "Live"
        case desktop = "Desktop"
        case compare = "Compare"
    }

    var mode = CaptureMode.live
    var hasLiveContent: Bool {
        mode == .live || draft.image != nil || shots.contains { $0.image != nil }
    }
    var replay = 0
    var sample = Shot.Page.checkout
    var shots = Shot.examples
    var selection: Set<UUID> = []
    var report: [UUID] = []
    var title = "Checkout review"
    var introduction = "Monthly plan · Narrow window"
    var collecting = false
    var standalone: UUID?
    var reportShots: [Shot] { report.compactMap { id in shots.first { $0.id == id } } }

    override init() {
        super.init()
        draft = Shot.examples[0]
        report = shots.map(\.id)
    }

    func capture(_ rect: CGRect) {
        edit(Shot(page: sample, crop: rect, desktopRegion: true))
    }

    override var preventsCapture: Bool { editing || study == .annotate }

    override func prepareForCapture() {
        study = .capture
        mode = .live
    }

    override func revealEditor() {
        study = .annotate
    }

    func save() {
        draft.pins.removeAll { $0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if let index = shots.firstIndex(where: { $0.id == draft.id }) {
            shots[index] = draft
        } else {
            shots.append(draft)
            if collecting { report.append(draft.id) }
        }
        selection = [draft.id]
        study = collecting ? .capture : .inbox
        editing = false
        live.returnToReviewer()
    }

    func discard() {
        draft = shots.first { $0.id == draft.id } ?? Shot(page: sample)
        study = .capture
        editing = false
        live.returnToReviewer()
    }

    func startReport() {
        report = []
        title = "New review"
        introduction = ""
        if mode == .compare { mode = .desktop }
        collecting = true
        selection = []
        study = .capture
    }

    func reviewSelection() {
        report = shots.filter { selection.contains($0.id) }.map(\.id)
        collecting = false
        selection = []
        standalone = nil
        study = .report
    }
}
