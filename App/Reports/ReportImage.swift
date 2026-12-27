import SwiftUI

struct ReportImage: View {
    let store: InboxStore
    let item: CaptureSummary
    let small: Bool
    var edit: (() -> Void)?
    @State private var shot: Shot?
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let shot, shot.revision == item.revision {
                GeometryReader { proxy in
                    let scale = min(proxy.size.width / shot.crop.width, proxy.size.height / shot.crop.height)
                    ShotArtwork(shot: shot, scale: scale)
                        .allowsHitTesting(false)
                        .overlay {
                            if let edit {
                                Color.clear.contentShape(.rect)
                                    .onTapGesture(count: 2, perform: edit)
                            }
                        }
                        .accessibilityHidden(true)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .frame(minHeight: small ? 0 : 120)
                .clipShape(.rect(cornerRadius: small ? 4 : 8))
                if !small && !shot.pins.isEmpty {
                    ScrollView {
                        ReportComments(notes: shot.pins.map(\.note))
                    }
                    .frame(maxHeight: 126)
                }
            } else if failed {
                Label("Screenshot unavailable", systemImage: "photo.badge.exclamationmark")
                    .labelStyle(.iconOnly)
                    .help("Screenshot unavailable")
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: item.revision) {
            shot = nil
            failed = false
            do {
                let image = try await store.open(item, thumbnail: small)
                try Task.checkCancellation()
                shot = image
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

struct ReportComments: View {
    let notes: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(notes.enumerated()), id: \.offset) { index, note in
                HStack(alignment: .top, spacing: 10) {
                    PinBadge(number: index + 1, size: 20, selected: false)
                    Text(verbatim: note).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Pin \(index + 1), \(note)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
