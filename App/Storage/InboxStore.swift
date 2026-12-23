import Foundation
import SwiftData

enum InboxError: LocalizedError {
    case image, version, missing, title

    var errorDescription: String? {
        switch self {
        case .image: "The screenshot could not be read or written."
        case .version: "This screenshot needs a newer version of the app."
        case .missing: "The screenshot or report is no longer available."
        case .title: "Enter a report title."
        }
    }
}

struct InboxSnapshot: Sendable {
    var captures: [CaptureSummary] = []
    var reports: [ReportSummary] = []
}

/// Each operation owns one context. Failed writes leave no pending edits in the next operation.
actor InboxStore {
    private let directory: URL
    private var container: ModelContainer?

    // Existing libraries keep their original location across product renames.
    static let defaultDirectory = URL.applicationSupportDirectory.appending(path: "BetterMacScreenshot")

    init(directory: URL = InboxStore.defaultDirectory) {
        self.directory = directory
    }

    private func context() throws -> ModelContext {
        if let container { return ModelContext(container) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let schema = Schema([StoredCapture.self, CaptureContent.self, StoredReport.self])
        let config = ModelConfiguration(
            "Inbox", schema: schema, url: directory.appending(path: "Inbox.store"), cloudKitDatabase: .none
        )
        let database = try ModelContainer(for: schema, configurations: [config])
        container = database
        return ModelContext(database)
    }

    private func captures(_ context: ModelContext) throws -> [StoredCapture] {
        try context.fetch(FetchDescriptor<StoredCapture>(sortBy: [SortDescriptor(\.capturedAt, order: .reverse)]))
    }

    private func reports(_ context: ModelContext) throws -> [StoredReport] {
        try context.fetch(FetchDescriptor<StoredReport>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
    }

    private func capture(_ id: UUID, in context: ModelContext) throws -> StoredCapture? {
        let query = FetchDescriptor<StoredCapture>(predicate: #Predicate { $0.id == id })
        return try context.fetch(query).first
    }

    private func snapshot(_ context: ModelContext) throws -> InboxSnapshot {
        try InboxSnapshot(captures: captures(context).map(\.summary), reports: reports(context).map(\.summary))
    }

    func loadForLaunch() throws -> (snapshot: InboxSnapshot, existingLibrary: Bool) {
        // Opening a SwiftData container creates its store. Leave a fresh directory
        // untouched so relaunching during setup is not mistaken for an upgrade.
        if container == nil {
            do {
                let entries = try FileManager.default.contentsOfDirectory(atPath: directory.path)
                guard entries.contains("Inbox.store") else { return (InboxSnapshot(), false) }
            } catch CocoaError.fileReadNoSuchFile {
                return (InboxSnapshot(), false)
            }
        }
        return try (snapshot(context()), true)
    }

    func load() throws -> InboxSnapshot {
        try loadForLaunch().snapshot
    }

    func open(_ id: UUID, thumbnail: Bool = false) throws -> Shot {
        try Task.checkCancellation()
        let context = try context()
        guard let item = try capture(id, in: context) else { throw InboxError.missing }
        return try item.open(thumbnail: thumbnail)
    }

    func save(_ shot: Shot, editing: Bool, reportID: UUID?) throws -> InboxSnapshot {
        let context = try context()
        var cleaned = shot
        cleaned.pins.removeAll { $0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if editing {
            guard let item = try capture(shot.id, in: context) else { throw InboxError.missing }
            try item.update(cleaned)
        } else {
            if let reportID {
                guard let report = try reports(context).first(where: { $0.id == reportID })
                else { throw InboxError.missing }
                report.members.append(shot.id)
            }
            context.insert(try StoredCapture(cleaned))
        }
        let result = try snapshot(context)
        try context.save()
        return result
    }

    func startReport(_ title: String, selection: Set<UUID>) throws -> (InboxSnapshot, UUID) {
        let context = try context()
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw InboxError.title }
        let ids = try captures(context).reversed().map(\.id).filter(selection.contains)
        guard ids.count == selection.count else { throw InboxError.missing }
        let report = StoredReport(title: name, members: ids)
        context.insert(report)
        let result = try snapshot(context)
        try context.save()
        return (result, report.id)
    }

    func revise(_ original: ReportSummary, title: String, members: [UUID]) throws -> InboxSnapshot {
        let context = try context()
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw InboxError.title }
        guard let report = try reports(context).first(where: { $0.id == original.id }),
            report.summary == original, Set(members).count == members.count,
            try Set(members).isSubset(of: Set(captures(context).map(\.id)))
        else { throw InboxError.missing }
        report.title = name
        report.members = members
        let result = try snapshot(context)
        try context.save()
        return result
    }

    func deleteReport(_ original: ReportSummary) throws -> InboxSnapshot {
        let context = try context()
        guard let report = try reports(context).first(where: { $0.id == original.id }),
            report.summary == original
        else { throw ReviewError.changed }
        context.delete(report)
        let result = try snapshot(context)
        try context.save()
        return result
    }

    func delete(_ ids: Set<UUID>) throws -> InboxSnapshot {
        let context = try context()
        for report in try reports(context) where !ids.isDisjoint(with: report.members) {
            report.members.removeAll(where: ids.contains)
        }
        for item in try captures(context) where ids.contains(item.id) {
            context.delete(item)
        }
        let result = try snapshot(context)
        try context.save()
        return result
    }
}
