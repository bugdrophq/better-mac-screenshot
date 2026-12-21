import SwiftUI

struct ReportReviewView: View {
    let model: InboxModel
    let review: ReportReview

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button("Back", systemImage: "chevron.left") { model.closeReview() }
                    .keyboardShortcut(.cancelAction)
                Text("Review").font(.title2.bold())
                Spacer()
                Text(review.pages.count == 1 ? "1 screenshot" : "\(review.pages.count) screenshots")
                    .foregroundStyle(model.palette.muted)
            }
            .padding(20)
            .background(model.palette.surface)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    Text(verbatim: review.version.report.title)
                        .font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    ForEach(review.pages) { page in
                        ReviewPageView(page: page) {
                            Task { await model.editReviewed(page.id) }
                        }
                        Divider()
                    }
                }
                .frame(maxWidth: 840, alignment: .leading)
                .padding(32)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct ReviewPageView: View {
    let page: ReviewedPage
    let edit: () -> Void
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Screenshot \(page.number)").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Edit", systemImage: "pencil", action: edit)
                    .accessibilityLabel("Edit screenshot \(page.number)")
            }
            Color.clear
                .aspectRatio(CGFloat(page.width) / CGFloat(page.height), contentMode: .fit)
                .overlay {
                    if let image {
                        Image(decorative: image, scale: 1)
                            .resizable().scaledToFit()
                            .accessibilityLabel("Annotated screenshot \(page.number)")
                    } else if failed {
                        Label("Preview unavailable", systemImage: "photo.badge.exclamationmark")
                    } else {
                        ProgressView()
                    }
                }
                .task {
                    do {
                        let rendered = try await page.preview()
                        try Task.checkCancellation()
                        image = rendered
                    } catch {
                        if !Task.isCancelled { failed = true }
                    }
                }
                .onDisappear { image = nil }
            ReportComments(notes: page.notes)
        }
    }
}
