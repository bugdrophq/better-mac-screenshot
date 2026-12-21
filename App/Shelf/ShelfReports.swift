import SwiftUI

struct ShelfReports: View {
    let model: InboxModel

    var body: some View {
        VStack(spacing: 5) {
            if let pdf = model.pdf {
                Button {
                    model.shelf.showInbox(report: pdf.version.report)
                } label: {
                    card(pdf.version.report, ready: true)
                }
                .buttonStyle(.plain)
                .overlay {
                    FileDrag(
                        label: "Drag reviewed PDF",
                        prepare: { try await pdf.stage(in: model.store) },
                        valid: { !model.preventsCapture && !model.live.busy && pdf.matches(model.snapshot) },
                        clicked: { model.shelf.showInbox(report: pdf.version.report) },
                        started: { model.sharing = true },
                        ended: model.shelf.finishDrag)
                }
                .id(pdf.version.report.id)
            } else if let report = model.snapshot.reports.first {
                Button {
                    model.shelf.showInbox(report: report)
                } label: {
                    card(report, ready: false)
                }
                .buttonStyle(.plain)
                .help(report.members.isEmpty ? "Open empty draft" : "Review and preview the PDF before dragging")
            }
            Menu("Reports") {
                ForEach(model.snapshot.reports) { report in
                    Button(report.title) { model.shelf.showInbox(report: report) }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize().font(.caption)
        }
        .frame(width: 126)
    }

    private func card(_ report: ReportSummary, ready: Bool) -> some View {
        VStack(spacing: 6) {
            Label(
                ready ? "PDF" : report.members.isEmpty ? "Draft" : "Review",
                systemImage: ready ? "doc.richtext.fill" : "doc.text.magnifyingglass"
            )
            .font(.caption.bold())
            Text(verbatim: report.title).font(.headline).lineLimit(1).padding(.horizontal, 6)
        }
        .frame(width: 116, height: 62)
        .foregroundStyle(model.palette.onAccent)
        .background(model.palette.accent, in: .rect(cornerRadius: 8))
    }
}
