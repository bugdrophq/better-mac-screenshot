import SwiftUI

struct InboxCard: View {
    @Environment(CaptureModel.self) private var model
    @State private var thumbnail: Shot?
    @State private var unavailable = false
    let item: CaptureSummary
    let store: InboxStore
    let selected: Bool
    let select: () -> Void
    let toggle: () -> Void
    let open: () -> Void

    var body: some View {
        Button(action: select) { card }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded { open() })
            .accessibilityLabel(item.region ? "Region" : "Window")
            .accessibilityValue("\(item.date.formatted()), \(item.commentCountLabel), \(item.width) by \(item.height)")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityAction(named: Text(selected ? "Deselect" : "Add to selection"), toggle)
            .accessibilityAction(named: "Edit", open)
            .help("\(item.width) × \(item.height) px")
            .task(id: item.revision) { await loadThumbnail() }
            .onDisappear { thumbnail = nil }
    }

    private var card: some View {
        VStack(spacing: 0) {
            preview
                .frame(height: 144)
                .background(model.palette.ink.opacity(0.045))
            HStack {
                Image(systemName: item.region ? "viewfinder" : "macwindow")
                Text(item.date, style: .time).monospacedDigit()
                Spacer()
                if item.pinCount > 0 {
                    Label(item.pinCount.formatted(), systemImage: "bubble.left")
                }
            }
            .foregroundStyle(model.palette.muted)
            .padding(12)
        }
        .background(model.palette.surface, in: .rect(cornerRadius: 12))
        .clipShape(.rect(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    selected ? model.palette.accent : model.palette.ink.opacity(0.1),
                    lineWidth: selected ? 2 : 1)
        }
        .overlay(alignment: .topTrailing) {
            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(model.palette.onAccent, model.palette.accent)
                    .padding(8)
            }
        }
        .contentShape(.rect)
    }

    private func loadThumbnail() async {
        thumbnail = nil
        unavailable = false
        do {
            let shot = try await store.open(item, thumbnail: true)
            try Task.checkCancellation()
            thumbnail = shot
        } catch {
            if !Task.isCancelled { unavailable = true }
        }
    }

    private var preview: some View {
        GeometryReader { proxy in
            ZStack {
                if unavailable {
                    Label("Preview unavailable", systemImage: "photo.badge.exclamationmark")
                } else if let thumbnail, thumbnail.revision == item.revision {
                    let scale = min(proxy.size.width / thumbnail.crop.width, proxy.size.height / thumbnail.crop.height)
                    ShotArtwork(shot: thumbnail, scale: scale)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

extension CaptureSummary {
    var commentCountLabel: String {
        pinCount == 1 ? "1 comment" : "\(pinCount.formatted()) comments"
    }
}
