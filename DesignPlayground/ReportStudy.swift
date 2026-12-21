import SwiftUI

struct ReportStudy: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var active: UUID?

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(studio.reportShots) { shot in
                        section(shot)
                    }
                    Button("Add screenshot", systemImage: "plus") {
                        studio.collecting = true
                        studio.study = .capture
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
            .frame(width: 187)
            .background(studio.palette.canvas)
            Divider()
            document
        }
    }

    private func section(_ shot: Shot) -> some View {
        let chosen = shot.id == (active ?? studio.report.first)
        return VStack {
            Button {
                active = shot.id
            } label: {
                Thumbnail(shot: shot, width: 126, height: 80)
                    .overlay {
                        RoundedRectangle(cornerRadius: 5).stroke(studio.palette.accent, lineWidth: chosen ? 2 : 0)
                    }
            }
            .accessibilityLabel(shot.title)
            HStack {
                Text(shot.title).lineLimit(1)
                Spacer()
                Button("Move earlier", systemImage: "arrow.up") { move(shot.id, by: -1) }
                    .disabled(studio.report.first == shot.id)
                Button("Move later", systemImage: "arrow.down") { move(shot.id, by: 1) }
                    .disabled(studio.report.last == shot.id)
            }
            .font(.callout)
            .labelStyle(.iconOnly)
        }
        .buttonStyle(.plain)
        .padding(10)
        .background(studio.palette.surface, in: .rect(cornerRadius: 10))
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let index = studio.report.firstIndex(of: id),
            studio.report.indices.contains(index + offset)
        else { return }
        active = id
        withAnimation(studio.reduce || reduce ? nil : .easeOut(duration: 0.18)) {
            studio.report.swapAt(index, index + offset)
        }
    }

    private var document: some View {
        @Bindable var model = studio
        let selected = studio.reportShots.first { $0.id == active } ?? studio.reportShots.first
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    TextField("Report title", text: $model.title).font(.title.bold())
                    Button("Review Export") {
                        studio.standalone = nil
                        studio.study = .export
                    }
                    .primaryAction(studio.palette)
                    .disabled(selected == nil)
                }
                TextField("Introduction", text: $model.introduction, axis: .vertical)
                Divider()
                if let selected {
                    HStack {
                        Text(selected.title).font(.headline)
                        Spacer()
                        Button("Edit") { studio.edit(selected) }
                    }
                    ReviewImage(shot: selected, showNotes: true)
                }
            }
            .textFieldStyle(.plain)
            .padding(24)
        }
        .background(studio.palette.surface)
    }
}
