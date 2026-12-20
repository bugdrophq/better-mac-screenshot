import SwiftUI

enum ReportSheet: String, Identifiable {
    case rename, add
    var id: String { rawValue }
}

struct ReportSheetView: View {
    let model: InboxModel
    let report: ReportSummary
    let sheet: ReportSheet
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var selection = Set<UUID>()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(sheet == .rename ? "Rename Report" : "Add Screenshots").font(.title2.bold())
            if sheet == .rename {
                TextField("Report title", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .onAppear { title = report.title }
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 190))], spacing: 12) {
                        ForEach(model.snapshot.captures.filter { !report.members.contains($0.id) }) { item in
                            Button {
                                if !selection.insert(item.id).inserted { selection.remove(item.id) }
                            } label: {
                                VStack {
                                    ReportImage(store: model.store, item: item, small: true).frame(height: 116)
                                    HStack {
                                        Image(
                                            systemName: selection.contains(item.id) ? "checkmark.circle.fill" : "circle"
                                        )
                                        Text(item.date.formatted()).lineLimit(1)
                                    }
                                }
                                .padding(8)
                                .background(
                                    model.palette.accent.opacity(selection.contains(item.id) ? 0.14 : 0),
                                    in: .rect(cornerRadius: 10)
                                )
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(item.date.formatted()), \(item.commentCountLabel)")
                            .accessibilityAddTraits(selection.contains(item.id) ? .isSelected : [])
                        }
                    }
                }
                .frame(height: 300)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(sheet == .rename ? "Rename" : "Add") {
                    let members = report.appending(selection, from: model.snapshot.captures)
                    let name = sheet == .rename ? title : report.title
                    dismiss()
                    Task { await model.revise(report, members: members, title: name) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(
                    sheet == .rename ? title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : selection.isEmpty
                )
            }
        }
        .frame(width: sheet == .rename ? 340 : 480)
        .padding(24)
    }
}

extension ReportSummary {
    func appending(_ selection: Set<UUID>, from captures: [CaptureSummary]) -> [UUID] {
        let additions = selection.subtracting(members)
        return members + captures.reversed().map(\.id).filter(additions.contains)
    }
}
