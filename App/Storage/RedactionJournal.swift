import CryptoKit
import Foundation
import SwiftData

/// An interrupted write may leave either complete revision. No image, comment
/// text or title is copied to this marker. Unknown state keeps the store closed.
struct RedactionJournal: Codable {
    struct State: Codable, Equatable {
        let revision: UUID?
        let pixels: Data?
        let annotations: Data?
        let membership: [UUID: [UUID]]

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.revision == rhs.revision && lhs.membership == rhs.membership
                && lhs.pixels == rhs.pixels && lhs.annotations == rhs.annotations
        }

        init(id: UUID, item: StoredCapture?, reports: [ReportSummary]) throws {
            if let item {
                guard let content = item.content else { throw InboxError.image }
                pixels = Data(SHA256.hash(data: content.png))
                annotations = Data(SHA256.hash(data: content.annotations))
            } else {
                pixels = nil
                annotations = nil
            }
            revision = item?.revision
            membership = Dictionary(
                uniqueKeysWithValues: reports.filter { $0.members.contains(id) }.map { ($0.id, $0.members) })
        }
    }

    let id: UUID
    let before: State
    let after: State

    static func url(in directory: URL) -> URL {
        directory.appending(path: ".redaction-in-progress")
    }

    func begin(in directory: URL) throws {
        try JSONEncoder().encode(self).write(to: Self.url(in: directory), options: .atomic)
    }

    static func clear(in directory: URL) throws {
        try FileManager.default.removeItem(at: url(in: directory))
    }

    static func recover(in directory: URL, context: ModelContext, locked: Bool) throws -> UUID? {
        let url = url(in: directory)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let lock = locked ? nil : try LibraryLock(directory)
        defer { lock?.release() }
        do {
            let journal = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
            let id = journal.id
            let item = try context.fetch(FetchDescriptor<StoredCapture>(predicate: #Predicate { $0.id == id })).first
            let reports = try context.fetch(FetchDescriptor<StoredReport>()).map(\.summary)
            let current = try State(id: id, item: item, reports: reports)
            guard current == journal.before || current == journal.after else { throw InboxError.unverified }
            if let item {
                let decoded = try item.open(thumbnail: false)
                guard decoded.pins.count == item.pinCount else { throw InboxError.unverified }
            }
            try clear(in: directory)
            return current == journal.before ? journal.after.revision : nil
        } catch {
            throw InboxError.unverified
        }
    }
}
