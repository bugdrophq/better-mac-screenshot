import SwiftUI

struct InboxDay: Identifiable {
    let id: Date
    let captures: [CaptureSummary]

    static func groups(_ captures: [CaptureSummary], calendar: Calendar) -> [Self] {
        let days = Dictionary(grouping: captures) { calendar.startOfDay(for: $0.date) }
        return days.map { Self(id: $0.key, captures: $0.value) }.sorted { $0.id > $1.id }
    }

    func label(calendar: Calendar, now: Date) -> String {
        if calendar.isDate(id, inSameDayAs: now) { return String(localized: "Today") }
        let previous = calendar.date(byAdding: .day, value: -1, to: now)
        if let previous, calendar.isDate(id, inSameDayAs: previous) {
            return String(localized: "Yesterday")
        }
        return id.formatted(date: .long, time: .omitted)
    }
}

struct InboxGrid: View {
    @Bindable var model: InboxModel
    @Environment(\.calendar) private var calendar
    @State private var anchor: UUID?
    @State private var day = Date.now
    private let columns = [GridItem(.adaptive(minimum: 202, maximum: 314), spacing: 18)]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                    ForEach(InboxDay.groups(model.visible, calendar: calendar)) { section in
                        Section {
                            ForEach(section.captures) { item in
                                InboxCard(
                                    item: item, store: model.store, selected: model.selection.contains(item.id),
                                    select: { select(item.id) },
                                    toggle: { select(item.id, flags: .command) },
                                    open: { Task { await model.open(item.id) } }
                                )
                            }
                        } header: {
                            Text(section.label(calendar: calendar, now: day))
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)
                                .padding(.top, 6)
                        }
                    }
                }
                .padding(22)
            }
            selectionBar
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in day = .now }
        .onExitCommand { model.selection.removeAll() }
        .onDeleteCommand { if !model.selection.isEmpty { model.confirmDelete = true } }
        .alert(deleteTitle, isPresented: $model.confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { Task { await model.deleteSelection() } }
        } message: {
            Text(deletionMessage)
        }
    }

    private var deleteTitle: String {
        model.selection.count == 1 ? "Delete screenshot?" : "Delete \(model.selection.count) screenshots?"
    }

    private var deletionMessage: String {
        let reports = model.affectedReports
        if reports.isEmpty { return "This can’t be undone." }
        return "Also removed from \(reports.joined(separator: ", ")). This can’t be undone."
    }

    private var selectionBar: some View {
        HStack(spacing: 14) {
            Button("Select All") { model.selection = Set(model.visible.map(\.id)) }
                .keyboardShortcut("a")
            if !model.selection.isEmpty {
                Text("\(model.selection.count) selected").foregroundStyle(.secondary)
                Button("Clear") { model.selection.removeAll() }
                Spacer()
                Button("Delete", systemImage: "trash") { model.confirmDelete = true }
                    .keyboardShortcut(.delete, modifiers: .command)
                if model.selection.count == 1, let id = model.selection.first {
                    if let item = model.visible.first(where: { $0.id == id }) {
                        Label("Drag PNG", systemImage: "arrow.up.forward.square")
                            .foregroundStyle(model.palette.accent)
                            .padding(5)
                            .overlay {
                                FileDrag(
                                    label: "Drag annotated PNG",
                                    prepare: { try await model.store.dragPNG(item) },
                                    valid: {
                                        !model.preventsCapture && !model.live.busy
                                            && model.snapshot.captures.contains { $0.revision == item.revision }
                                    },
                                    started: { model.sharing = true },
                                    ended: { _ in model.sharing = false }
                                )
                                .id(item.revision)
                            }
                    }
                    Button("Edit") { Task { await model.openSelection() } }
                        .keyboardShortcut(.return, modifiers: [])
                }
                Button("Create Report") { model.showReport = true }
            } else {
                Spacer()
            }
        }
        .padding(.horizontal, 22)
        .frame(height: 42)
    }

    private func select(_ id: UUID, flags: NSEvent.ModifierFlags = NSEvent.modifierFlags) {
        if flags.contains(.shift), let anchor {
            let ids = model.visible.map(\.id)
            if let start = ids.firstIndex(of: anchor), let end = ids.firstIndex(of: id) {
                model.selection.formUnion(ids[min(start, end)...max(start, end)])
                return
            }
        }
        if flags.contains(.command) {
            if !model.selection.insert(id).inserted { model.selection.remove(id) }
        } else {
            model.selection = [id]
        }
        anchor = id
    }
}
