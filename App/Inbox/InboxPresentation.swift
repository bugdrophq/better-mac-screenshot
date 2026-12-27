import Foundation

extension InboxModel {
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

    func capture() {
        guard !preventsCapture else { return }
        prepareForCapture()
        live.begin(self)
    }
}
