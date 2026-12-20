import SwiftUI

struct ExportStudy: View {
    @Environment(Studio.self) private var studio
    @State private var markdown = false
    @State private var notes = true

    private var single: Shot? { studio.shots.first { $0.id == studio.standalone } }

    var body: some View {
        VStack {
            HStack {
                if single != nil {
                    Toggle("Include comments", isOn: $notes)
                } else {
                    Picker("Format", selection: $markdown) {
                        Text("Preview").tag(false)
                        Text("Markdown").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 170)
                }
                Spacer()
                Label("Preview only", systemImage: "eye")
                    .foregroundStyle(studio.palette.muted)
            }
            .padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let single {
                        ReviewImage(shot: single, showNotes: notes)
                    } else if markdown {
                        Text(source).font(.body.monospaced()).textSelection(.enabled)
                    } else {
                        Text(studio.title).font(.largeTitle.bold())
                        Text(studio.introduction)
                        ForEach(Array(studio.reportShots.enumerated()), id: \.element.id) { index, shot in
                            Divider()
                            Text("\(index + 1). \(shot.title)").font(.title2.bold())
                            ReviewImage(shot: shot, showNotes: true)
                        }
                    }
                }
                .padding(30)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(studio.palette.surface, in: .rect(cornerRadius: 14))
            }
        }
        .frame(maxWidth: 658)
        .padding(22)
    }

    private var source: String {
        var lines = ["# \(studio.title)", studio.introduction]
        for (index, shot) in studio.reportShots.enumerated() {
            let name = shot.title
            let prefix = String(format: "%02d", index + 1)
            lines.append("## \(index + 1). \(name)")
            lines.append(
                "![\(name)](images/\(prefix)-\(name.lowercased().replacingOccurrences(of: " ", with: "-")).png)")
            lines.append(shot.pins.enumerated().map { "\($0.offset + 1). \($0.element.note)" }.joined(separator: "\n"))
        }
        return lines.joined(separator: "\n\n")
    }
}
