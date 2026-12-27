import SwiftUI

struct SavedThumbnail: View {
    let model: InboxModel
    let item: CaptureSummary
    let hint: Bool
    private var previewHeight: CGFloat { hint ? 76 : 96 }
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hovering = false
    @State private var appeared = false
    @State private var shot: Shot?
    @State private var failed = false
    private var paused: Bool { hovering || model.sharing || voiceOver }
    private var shelf: ShelfController { model.shelf }

    var body: some View {
        VStack(spacing: 6) {
            Button(action: shelf.toggle) {
                preview
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open shelf, latest screenshot")
            .overlay {
                FileDrag(
                    label: "Drag annotated PNG or open shelf",
                    prepare: { try await model.store.dragPNG(item) },
                    valid: { shelf.contains(item) && !model.preventsCapture && !model.live.busy },
                    clicked: shelf.toggle,
                    started: { model.sharing = true },
                    ended: shelf.finishDrag)
            }
            Button(action: shelf.toggle) {
                VStack(spacing: 2) {
                    if hint { Text("Drag to share").foregroundStyle(model.palette.ink) }
                    HStack(spacing: 5) {
                        Label("Open Shelf", systemImage: "tray.full")
                        if hint && GlobalShortcut.shelf.active {
                            Text(GlobalShortcut.shelf.chord.display)
                        }
                    }
                }
            }
            .buttonStyle(.plain).font(.caption.bold()).foregroundStyle(model.palette.accent)
            .accessibilityLabel("Open Shelf")
            .accessibilityValue(hint && GlobalShortcut.shelf.active ? GlobalShortcut.shelf.chord.display : "")
            .accessibilityHint(hint ? "Drag the screenshot to share it." : "")
        }
        .padding(10)
        .background(model.palette.surface, in: .rect(cornerRadius: 14))
        .overlay(alignment: .topTrailing) {
            Button("Dismiss thumbnail", systemImage: "xmark.circle.fill") { shelf.hide() }
                .labelStyle(.iconOnly).buttonStyle(.plain)
                .font(.title2).foregroundStyle(model.palette.ink, model.palette.surface)
                .help("Dismiss thumbnail")
        }
        .padding(3)
        .onHover { hovering = $0 }
        .offset(y: appeared || reduce ? 0 : 8)
        .onAppear {
            if hint { model.welcome?.dismiss(.shelf) }
            withAnimation(reduce ? nil : .easeOut(duration: 0.18)) { appeared = true }
        }
        .task { await load() }
        .task(id: paused) { await expire() }
        .onChange(of: ShelfSettings.shared.enabled) {
            if !ShelfSettings.shared.enabled && !model.sharing { shelf.hide() }
        }
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7).fill(model.palette.ink.opacity(0.06))
            if let shot, shot.revision == item.revision {
                ShotArtwork(shot: shot, scale: min(156 / shot.crop.width, previewHeight / shot.crop.height))
                    .environment(model as CaptureModel)
                    .accessibilityHidden(true)
            } else if failed {
                Image(systemName: "exclamationmark.triangle")
            }
        }
        .frame(width: 156, height: previewHeight)
        .clipShape(.rect(cornerRadius: 7))
    }

    private func load() async {
        do {
            shot = try await model.store.open(item, thumbnail: true)
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    private func expire() async {
        guard !paused else { return }
        do { try await Task.sleep(for: .seconds(6)) } catch { return }
        guard !Task.isCancelled, !paused, shelf.contains(item) else { return }
        shelf.hide()
    }
}
