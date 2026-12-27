import SwiftUI

struct ReportOrderView: View {
    @Bindable var model: InboxModel
    let report: ReportSummary
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @GestureState private var drag: ReportDrag?
    @State private var column = CGSize.zero

    private var selected: UUID? {
        model.selection.first.flatMap { report.members.contains($0) ? $0 : nil }
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Text(report.members.count == 1 ? "1 screenshot" : "\(report.members.count) screenshots")
                        .font(.headline)
                    Spacer()
                    Button("Add", systemImage: "plus") { model.reportSheet = .add }
                        .disabled(model.snapshot.captures.allSatisfy { report.members.contains($0.id) })
                }
                .padding(14)
                rows
                controls
            }
            .frame(width: 254)
            .background(model.palette.surface)
            Divider()
            detail
        }
        .onChange(of: report.members, initial: true) {
            if selected == nil { model.selection = Set(report.members.prefix(1)) }
        }
        .alert("Delete Report?", isPresented: $model.confirmDeleteReport) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Report", role: .destructive) {
                Task { await model.deleteReport(report) }
            }
        } message: {
            Text("Delete “\(report.title)”? Screenshots and exported copies will stay where they are.")
        }
        .sheet(item: $model.reportSheet) { sheet in
            ReportSheetView(model: model, report: report, sheet: sheet)
        }
    }

    private var rows: some View {
        let items = Dictionary(uniqueKeysWithValues: model.visible.map { ($0.id, $0) })
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(report.members.enumerated()), id: \.element) { index, id in
                        row(items[id], index: index, id: id)
                            .id(id)
                    }
                }
                .padding(.horizontal, 8)
            }
            .coordinateSpace(name: "reportColumn")
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                column = $0
            }
            .onChange(of: selected) { if let selected { proxy.scrollTo(selected) } }
            .onChange(of: report.members) { if let selected { proxy.scrollTo(selected) } }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: report.members)
        .onDeleteCommand { remove() }
    }

    private func edit(_ item: CaptureSummary?, fromPreview: Bool = false) {
        guard let item else { return }
        Task { await model.editReportMember(item, in: report.id, fromPreview: fromPreview) }
    }

    private func row(_ item: CaptureSummary?, index: Int, id: UUID) -> some View {
        let active = selected == id
        let description = item.map { "\($0.region ? "Region" : "Window"), \($0.commentCountLabel)" } ?? "Unavailable"
        let button = Button {
            model.selection = [id]
        } label: {
            HStack(spacing: 9) {
                Text((index + 1).formatted()).font(.headline.monospacedDigit())
                if let item {
                    ReportImage(store: model.store, item: item, small: true)
                        .frame(width: 82, height: 54)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.region ? "Region" : "Window").fontWeight(.medium)
                        Text(item.commentCountLabel).font(.caption)
                    }
                } else {
                    Label("Unavailable", systemImage: "exclamationmark.triangle")
                }
                Spacer(minLength: 0)
                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .frame(height: ReportDrag.height - 4)
            .background(model.palette.accent.opacity(active ? 0.15 : 0), in: .rect(cornerRadius: 8))
            .overlay(alignment: .leading) {
                if active { Capsule().fill(model.palette.accent).frame(width: 3, height: 32) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Screenshot \(index + 1) of \(report.members.count)")
        .simultaneousGesture(TapGesture(count: 2).onEnded { edit(item) })
        .accessibilityActions {
            if let item { Button("Edit") { edit(item) } }
        }
        .accessibilityValue(description)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityAction(named: "Move earlier") { move(id, by: -1) }
        .accessibilityAction(named: "Move later") { move(id, by: 1) }
        return button.frame(height: ReportDrag.height)
            .opacity(drag?.source == index ? 0.55 : 1)
            .overlay(alignment: (drag?.source ?? 0) < index ? .bottom : .top) {
                if drag?.target == index, drag?.source != index {
                    Capsule().fill(model.palette.accent).frame(height: 3)
                }
            }
            .simultaneousGesture(reorder(index, id: id))
    }

    private func reorder(_ index: Int, id: UUID) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named("reportColumn"))
            .updating($drag) { value, state, _ in
                state = dropTarget(index, value)
            }
            .onEnded { value in
                guard let drop = dropTarget(index, value), index != drop.target,
                    report.members.indices.contains(index), report.members[index] == id
                else { return }
                var members = report.members
                members.insert(members.remove(at: index), at: drop.target)
                model.selection = [id]
                Task { await model.revise(report, members: members) }
            }
    }

    private func dropTarget(_ index: Int, _ value: DragGesture.Value) -> ReportDrag? {
        guard CGRect(origin: .zero, size: column).contains(value.location) else { return nil }
        return ReportDrag(index, translation: value.translation.height, count: report.members.count)
    }

    @ViewBuilder private var detail: some View {
        if let selected, let item = model.visible.first(where: { $0.id == selected }) {
            VStack(spacing: 14) {
                HStack {
                    Text(item.date.formatted()).foregroundStyle(model.palette.muted)
                    Spacer()
                    Button("Edit", systemImage: "pencil") { Task { await model.openSelection() } }
                        .keyboardShortcut(.return, modifiers: [])
                }
                ReportImage(store: model.store, item: item, small: false) {
                    edit(item, fromPreview: true)
                }
                .id(item.revision)
            }
            .padding(20)
        } else if selected != nil {
            ContentUnavailableView("Screenshot unavailable", systemImage: "photo.badge.exclamationmark")
        } else {
            ContentUnavailableView(
                report.members.isEmpty ? "No Screenshots in Report" : "Select a Screenshot",
                systemImage: "photo.stack")
        }
    }

    private var controls: some View {
        HStack {
            let index = selected.flatMap { report.members.firstIndex(of: $0) }
            Button("Move earlier", systemImage: "arrow.up") { if let selected { move(selected, by: -1) } }
                .keyboardShortcut("[")
                .disabled(index == nil || index == 0)
                .help("Move earlier (⌘[)")
            Button("Move later", systemImage: "arrow.down") { if let selected { move(selected, by: 1) } }
                .keyboardShortcut("]")
                .disabled(index == nil || index == report.members.count - 1)
                .help("Move later (⌘])")
            Spacer()
            Button("Remove from Report", systemImage: "minus.circle") { remove() }
                .keyboardShortcut(.delete, modifiers: .command)
                .help("Remove from Report")
        }
        .labelStyle(.iconOnly)
        .disabled(selected == nil)
        .padding(12)
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let index = report.members.firstIndex(of: id),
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

private struct ReportDrag {
    static let height: CGFloat = 74
    let source: Int
    let target: Int

    init(_ source: Int, translation: CGFloat, count: Int) {
        self.source = source
        target = min(count - 1, max(0, source + Int((translation / Self.height).rounded())))
    }
}
