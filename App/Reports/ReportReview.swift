import Foundation
import ImageIO

struct ReportVersion: Sendable {
    let report: ReportSummary
    let revisions: [UUID]

    init(_ report: ReportSummary, in snapshot: InboxSnapshot) throws {
        guard !report.members.isEmpty, snapshot.reports.contains(report),
            Set(report.members).count == report.members.count
        else { throw ReviewError.changed }
        let revisions = Dictionary(uniqueKeysWithValues: snapshot.captures.map { ($0.id, $0.revision) })
        self.report = report
        self.revisions = try report.members.map {
            guard let revision = revisions[$0] else { throw ReviewError.changed }
            return revision
        }
    }

    func validate(_ snapshot: InboxSnapshot) throws {
        guard try ReportVersion(report, in: snapshot).revisions == revisions else { throw ReviewError.changed }
    }
}

enum ReviewError: LocalizedError {
    case changed
    case page(Int, String)

    var errorDescription: String? {
        switch self {
        case .changed: "This report changed or a screenshot is missing. Reopen the report and review it again."
        case .page(let number, let detail): "Screenshot \(number) couldn’t be prepared. \(detail)"
        }
    }
}

struct ReviewedPage: Identifiable, Sendable {
    let id: UUID
    let number: Int
    let png: Data
    let width: Int
    let height: Int
    let notes: [String]

    func preview() async throws -> CGImage {
        try await Task.detached(priority: .userInitiated) { [png] in
            var options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true]
            options[kCGImageSourceThumbnailMaxPixelSize] = 2400
            options[kCGImageSourceShouldCacheImmediately] = true
            guard let source = CGImageSourceCreateWithData(png as CFData, nil),
                let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            else { throw InboxError.image }
            return image
        }.value
    }
}

struct ReportReview: Sendable {
    let version: ReportVersion
    let pages: [ReviewedPage]
}

extension InboxStore {
    func review(_ version: ReportVersion) async throws -> ReportReview {
        try version.validate(load())
        let renderer = PNGRenderer()
        var pages: [ReviewedPage] = []
        for (index, id) in version.report.members.enumerated() {
            try Task.checkCancellation()
            do {
                var shot = try open(id)
                shot.pins.removeAll { $0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                let rendered = try await renderer.render(shot, comments: false)
                pages.append(
                    ReviewedPage(
                        id: id, number: index + 1, png: rendered.data,
                        width: rendered.image.width, height: rendered.image.height, notes: shot.pins.map(\.note)))
            } catch {
                try Task.checkCancellation()
                throw ReviewError.page(index + 1, error.localizedDescription)
            }
        }
        try Task.checkCancellation()
        try version.validate(load())
        return ReportReview(version: version, pages: pages)
    }
}
