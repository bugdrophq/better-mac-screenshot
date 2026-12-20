import SwiftUI

struct ReportOrderView: View {
    let model: InboxModel
    let report: ReportSummary

    private var selected: UUID? {
        model.selection.first.flatMap { report.members.contains($0) ? $0 : nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            if report.members.isEmpty {
                ContentUnavailableView("No Screenshots in Report", systemImage: "photo.stack")
            } else {
                List(selection: Binding(get: { selected }, set: { model.selection = $0.map { [$0] } ?? [] })) {
                    ForEach(Array(report.members.enumerated()), id: \.element) { index, id in
                        HStack {
                            Text((index + 1).formatted()).monospacedDigit()
                            if let item = model.visible.first(where: { $0.id == id }) {
                                Text(item.date.formatted())
                                Spacer()
                                Text(item.commentCountLabel)
                            } else {
                                Label("Screenshot unavailable", systemImage: "exclamationmark.triangle")
                            }
                        }
                        .tag(id)
                    }
                }
                .onDeleteCommand { remove() }
                controls
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var controls: some View {
        HStack {
            let index = selected.flatMap { report.members.firstIndex(of: $0) }
            Button("Earlier", systemImage: "arrow.up") { move(-1) }
                .disabled(index == nil || index == 0)
            Button("Later", systemImage: "arrow.down") { move(1) }
                .disabled(index == nil || index == report.members.count - 1)
            Spacer()
            Button("Edit") {
                if let selected { Task { await model.open(selected) } }
            }
            Button("Remove from Report", systemImage: "minus.circle") { remove() }
                .keyboardShortcut(.delete, modifiers: .command)
        }
        .disabled(selected == nil)
        .padding(12)
    }

    private func move(_ offset: Int) {
        guard let selected, let index = report.members.firstIndex(of: selected),
            report.members.indices.contains(index + offset)
        else { return }
        var members = report.members
        members.swapAt(index, index + offset)
        Task { await model.revise(report, members: members) }
    }

    private func remove() {
        guard let selected else { return }
        let members = report.members.filter { $0 != selected }
        Task { await model.revise(report, members: members) }
    }
}
