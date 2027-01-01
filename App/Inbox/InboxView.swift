import SwiftUI

struct InboxView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var model: InboxModel
    @State private var confirmation: RedactionConsent?
    @State private var shortcutVisible = false

    init(model: InboxModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Group {
            if let welcome = model.welcome, welcome.showing {
                WelcomeView(state: welcome)
            } else if model.editing {
                editor
            } else if let review = model.review {
                ReportReviewView(model: model, review: review)
            } else {
                #if DEBUG && FIXTURE_ONLY
                    if let demo = RecordingDemo.current {
                        RecordingHost(demo: demo, model: model) { library }
                    } else {
                        library
                    }
                #else
                    library
                #endif
            }
        }
        .frame(minWidth: 400, maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
        .background(model.palette.canvas)
        .foregroundStyle(model.palette.ink)
        .tint(model.palette.accent)
        .environment(model as CaptureModel)
        .onChange(of: scheme, initial: true) { model.dark = scheme == .dark }
        .disabled(model.working || model.live.busy)
        .overlay {
            if model.working {
                VStack(spacing: 12) {
                    ProgressView()
                    if let task = model.reviewTask {
                        Button("Cancel Review") { task.cancel() }.keyboardShortcut(.cancelAction)
                    } else if let task = model.exportTask {
                        Button("Cancel Export") { task.cancel() }.keyboardShortcut(.cancelAction)
                    }
                }
                .padding(16).background(.regularMaterial, in: .rect(cornerRadius: 12))
            }
        }
        .task { await model.load() }
        .onChange(of: model.welcome?.offers(.capture), initial: true) {
            if model.welcome?.offers(.capture) == true { model.live.access.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if model.welcome?.showing == true || model.showAccess || model.welcome?.offers(.capture) == true {
                model.live.access.refresh()
            }
        }
        .onChange(of: model.preventsCapture) {
            if model.preventsCapture && !model.sharing { model.shelf.hide() }
            if !model.preventsCapture { model.shelf.resume() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEndSheetNotification)) { note in
            guard let window = note.object as? NSWindow, window === model.shelf.host else { return }
            model.shelf.resume()
        }
        .sheet(isPresented: $model.showReport) { StartReportView(model: model) }
        .alert("Inbox", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK") { model.problem = nil }
        } message: {
            Text(model.problem ?? "")
        }
    }

    private var recovery: some View {
        VStack {
            Text("Couldn’t verify this save. Sharing is paused.").font(.headline)
            Button("Check Again") { Task { await model.checkRedactionSave() } }
            Button("Discard Draft", role: .destructive) { model.confirmDiscard = true }
        }
    }

    private var editor: some View {
        VStack(spacing: 0) {
            if let title = model.destination {
                Label(title, systemImage: "doc.text").lineLimit(1).padding(.top, 12)
            }
            CaptureEditor(
                save: {
                    if let consent = model.consent { confirmation = consent } else { Task { await model.save() } }
                },
                discard: { model.confirmDiscard = true }
            )
            .opacity(model.verifyingSave ? 0 : 1)
            .disabled(model.verifyingSave)
            .accessibilityHidden(model.verifyingSave)
            .overlay { if model.verifyingSave { recovery } }
            .overlay(alignment: .top) {
                if model.showPinHint && !model.verifyingSave {
                    FirstPinHint { model.welcome?.dismiss(.pin) }
                }
            }
            .onChange(of: model.draft.pins.isEmpty) {
                if !model.draft.pins.isEmpty { model.welcome?.dismiss(.pin) }
            }
        }
        .alert(
            "Redact permanently?",
            isPresented: Binding(
                get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }
            ), presenting: confirmation
        ) { consent in
            Button("Keep Editing", role: .cancel) {}.keyboardShortcut(.defaultAction)
            Button("Save & Redact", role: .destructive) { Task { await model.save(consent: consent) } }
        } message: { consent in
            Text(consent.message)
        }
        .alert("Discard changes?", isPresented: $model.confirmDiscard) {
            Button("Keep Editing", role: .cancel) {}
            Button("Discard", role: .destructive) { model.discard() }
        } message: {
            if let message = model.discardMessage { Text(message) }
        }
    }

}

extension InboxView {
    private var library: some View {
        VStack(spacing: 0) {
            if !model.snapshot.captures.isEmpty || !model.snapshot.reports.isEmpty {
                header
                Divider()
            }
            if model.showAccess && !model.live.access.granted {
                AccessBanner(access: model.live.access)
            } else if let message = model.live.message {
                HStack {
                    Label(message, systemImage: "exclamationmark.triangle")
                    Button("Dismiss", systemImage: "xmark", action: model.live.dismissMessage)
                        .labelStyle(.iconOnly)
                        .help("Dismiss capture error")
                }
                .padding(12)
            }
            if let report = model.filter {
                ReportOrderView(model: model, report: report)
                    .id(report.id)
            } else if model.visible.isEmpty {
                empty
            } else {
                InboxGrid(model: model)
            }
            Divider()
            footer
        }
    }

    private var empty: some View {
        VStack(spacing: 16) {
            if !model.loaded && model.loadFailed {
                Label("Inbox unavailable", systemImage: "exclamationmark.triangle").font(.title2.bold())
                Button("Retry") { Task { await model.load() } }
            } else if model.loaded {
                Image(systemName: "photo.stack")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(model.palette.accent)
                    .accessibilityHidden(true)
                if model.welcome?.offers(.capture) == true && model.live.access.granted {
                    Text("Ready to capture").font(.title2.bold())
                } else {
                    Text("No Screenshots").font(.title2.bold())
                }
                if model.snapshot.reports.isEmpty { actions }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var header: some View {
        HStack(spacing: 14) {
            if let filter = model.filter {
                Button("Inbox", systemImage: "chevron.left") { model.browse(nil) }
                    .buttonStyle(.plain)
                Text(filter.title).font(.title2.bold()).lineLimit(1)
                Menu("Report Actions", systemImage: "ellipsis.circle") {
                    Button("Rename Report…", systemImage: "pencil") { model.reportSheet = .rename }
                    Divider()
                    Button("Delete Report…", systemImage: "trash", role: .destructive) {
                        model.confirmDeleteReport = true
                    }
                }
                .labelStyle(.iconOnly)
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Report Actions")
                if filter.id != model.activeID {
                    Button("Resume") { model.collect(filter.id) }
                }
            } else {
                Label("Inbox", systemImage: "tray").font(.title2.bold())
            }
            Spacer()
            if let filter = model.filter {
                Button("Capture Screenshot", systemImage: "viewfinder") { model.capture() }
                    .labelStyle(.iconOnly)
                    .help("Capture Screenshot")
                Button("Review", systemImage: "doc.text.magnifyingglass") {
                    model.startReview()
                }
                .disabled(filter.members.isEmpty)
                .primaryAction(model.palette)
            } else {
                actions
            }
        }
        .padding(20)
        .background(model.palette.surface)
    }

    private var actions: some View {
        HStack(spacing: 14) {
            if model.filter == nil {
                Button("Start Report", systemImage: "doc.badge.plus") {
                    model.selection.removeAll()
                    model.showReport = true
                }
                .buttonStyle(.plain)
            }
            CaptureButton(model: model)
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            if !model.snapshot.reports.isEmpty {
                Menu("Reports", systemImage: "doc.on.doc") {
                    Button("All Screenshots") { model.browse(nil) }
                    Divider()
                    ForEach(model.snapshot.reports) { report in
                        Button("\(report.title) (\(report.members.count))") { model.browse(report.id) }
                    }
                }
                .fixedSize()
            }
            if let active = model.active {
                Button {
                    model.browse(active.id)
                } label: {
                    Label("Adding to \(active.title)", systemImage: "record.circle").lineLimit(1)
                }
                .buttonStyle(.plain)
                .foregroundStyle(model.palette.accent)
                Button("Stop") { model.collect(nil) }
            }
            Spacer()
            let shelfTitle = model.shelf.visible ? "Hide Shelf" : "Show Shelf"
            let binding = GlobalShortcut.shelf
            Button(shelfTitle, systemImage: "tray.full") {
                model.shelf.toggle()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .help(binding.active ? "\(shelfTitle) (\(binding.chord.display))" : shelfTitle)
            let shortcut = GlobalShortcut.shared
            let shortcutStatus = shortcut.active ? shortcut.chord.display : shortcut.enabled ? "Unavailable" : "Off"
            let shelfStatus = binding.active ? binding.chord.display : binding.enabled ? "Unavailable" : "Off"
            Button {
                shortcutVisible.toggle()
            } label: {
                Label(
                    (shortcut.enabled && !shortcut.active)
                        || (GlobalShortcut.shelf.enabled && !GlobalShortcut.shelf.active)
                        ? "Shortcut unavailable" : shortcut.active ? shortcut.chord.display : "Shortcut",
                    systemImage: "keyboard"
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Change shortcuts")
            .accessibilityValue("Capture \(shortcutStatus), shelf \(shelfStatus)")
            .help("Change shortcuts")
            .popover(isPresented: $shortcutVisible) { ShortcutControl().padding(20) }
        }
        .padding(.horizontal, 20)
        .frame(height: 44)
        .background(model.palette.surface)
    }
}

#Preview("Empty inbox") {
    let store = InboxStore(directory: URL.temporaryDirectory.appending(path: UUID().uuidString))
    InboxView(model: InboxModel(store: store)).frame(width: 760, height: 510)
}
