import Foundation
import SwiftData

struct ReportSummary: Identifiable, Sendable, Equatable {
    let id: UUID
    let title: String
    let members: [UUID]
}

@Model
final class StoredReport {
    @Attribute(.unique) var id: UUID
    var title: String
    var createdAt: Date
    var members: [UUID]

    init(title: String, members: [UUID]) {
        id = UUID()
        self.title = title
        self.members = members
        createdAt = .now
    }

    var summary: ReportSummary { ReportSummary(id: id, title: title, members: members) }
}
