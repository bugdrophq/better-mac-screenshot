import PDFKit
import SwiftUI

struct PDFPreview: View {
    let model: InboxModel
    let review: ReportReview
    @Environment(\.dismiss) private var dismiss
    @State private var document: PDFDocument?
    @State private var result: ReportPDF?
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Text("PDF Preview").font(.headline)
                Spacer()
                if let result, document != nil {
                    Label("Drag PDF", systemImage: "arrow.up.forward.square")
                        .foregroundStyle(model.palette.accent)
                        .padding(5)
                        .overlay {
                            FileDrag(
                                label: "Drag reviewed PDF",
                                prepare: { try await result.stage(in: model.store) },
                                valid: {
                                    !model.sharing && !model.working && !model.editing && result.matches(model.snapshot)
                                },
                                started: { model.sharing = true }, ended: { _ in model.sharing = false })
                        }
                }
                Button(document == nil ? "Cancel" : "Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(model.sharing)
            }
            .padding(16)
            Divider()
            if let document {
                PDFCanvas(document: document)
            } else if let failure {
                ContentUnavailableView("PDF unavailable", systemImage: "doc", description: Text(failure))
            } else {
                ProgressView("Preparing PDF…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 520, idealWidth: 680, minHeight: 380, idealHeight: 590)
        .interactiveDismissDisabled(model.sharing)
        .task { await prepare() }
    }

    private func prepare() async {
        do {
            let renderer = PDFRenderer()
            let pdf = try await renderer.render(review)
            try pdf.version.validate(await model.store.load())
            try Task.checkCancellation()
            guard let preview = PDFDocument(data: pdf.data), preview.pageCount >= review.pages.count else {
                throw InboxError.image
            }
            try model.remember(pdf)
            result = pdf
            document = preview
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}

private struct PDFCanvas: NSViewRepresentable {
    let document: PDFDocument

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.document = document
        view.autoScales = true
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {}
}
