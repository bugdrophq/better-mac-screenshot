import SwiftUI

struct ShelfShot: View {
    let model: InboxModel
    let item: CaptureSummary
    @State private var shot: Shot?
    @State private var unavailable = false

    var body: some View {
        Button {
            model.shelf.showInbox(capture: item.id)
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7).fill(model.palette.ink.opacity(0.06))
                    if let shot, shot.revision == item.revision {
                        ShelfArtwork(model: model, shot: shot)
                    } else if unavailable {
                        Image(systemName: "exclamationmark.triangle")
                    }
                }
                .frame(width: 108, height: 64)
                .clipShape(.rect(cornerRadius: 7))
                Text(item.date, style: .time).font(.caption.monospacedDigit())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Screenshot \(item.date.formatted()), \(item.commentCountLabel)")
        .accessibilityHint("Show in inbox")
        .overlay {
            FileDrag(
                label: "Drag annotated PNG or click to show in inbox",
                prepare: { try await model.store.dragPNG(item) },
                valid: {
                    !model.preventsCapture && !model.live.busy
                        && model.snapshot.captures.contains { $0.revision == item.revision }
                },
                clicked: { model.shelf.showInbox(capture: item.id) },
                started: { model.sharing = true },
                ended: model.shelf.finishDrag)
        }
        .task {
            do {
                shot = try await model.store.open(item, thumbnail: true)
            } catch {
                if !Task.isCancelled { unavailable = true }
            }
        }
    }
}

struct ShelfArtwork: View {
    let model: InboxModel
    let shot: Shot

    var body: some View {
        ShotArtwork(shot: shot, scale: min(108 / shot.crop.width, 64 / shot.crop.height))
            .environment(model as CaptureModel)
            .accessibilityHidden(true)
    }
}
