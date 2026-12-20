import SwiftUI

struct StartReportView: View {
    let model: InboxModel
    @State private var title = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(model.selection.isEmpty ? "Start Report" : "Create Report").font(.title2.bold())
            TextField("Report title", text: $title)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(model.selection.isEmpty ? "Start" : "Create") {
                    dismiss()
                    Task { await model.startReport(title) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 380)
    }
}
