import Foundation
import SwiftData

enum InboxError: LocalizedError, Equatable {
    case image, version, missing, title, changed, busy, unverified

    var errorDescription: String? {
        switch self {
        case .changed: "This screenshot changed. Reopen it before editing again."
        case .busy: "Another save is in progress. Try again."
        case .unverified: "Couldn’t verify the save. Retry without changing the draft or reopen the inbox."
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
    let directory: URL
    private let readback: @Sendable (URL) throws -> ModelContext
    private var unverified = Set<UUID>()
    private var thumbnailContainer: ModelContainer?

    // Existing libraries keep their original location across product renames.
    static let defaultDirectory = URL.applicationSupportDirectory.appending(path: "BetterMacScreenshot")

    init(
        directory: URL = InboxStore.defaultDirectory,
        readback: @escaping @Sendable (URL) throws -> ModelContext = InboxStore.reader
    ) {
        self.readback = readback
        self.directory = directory
    }

    private func context() throws -> ModelContext {
        thumbnailContainer = nil
        return try Self.reader(directory)
    }

    // Reuse the container only for adjacent thumbnail reads. Never cache a
    // context, image or managed record. Every other operation drops the reader.
    private func thumbnailReader() throws -> ModelContext {
        if let thumbnailContainer { return ModelContext(thumbnailContainer) }
        let reader = try context()
        thumbnailContainer = reader.container
        return reader
    }

    private static func reader(_ directory: URL) throws -> ModelContext {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let schema = Schema([StoredCapture.self, CaptureContent.self, StoredReport.self])
        let config = ModelConfiguration(
            "Inbox", schema: schema, url: directory.appending(path: "Inbox.store"), cloudKitDatabase: .none
        )
        let database = try ModelContainer(for: schema, configurations: [config])
        let context = ModelContext(database)
        context.autosaveEnabled = false
        return context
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
        do {
            let entries = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            guard entries.contains("Inbox.store") else { return (InboxSnapshot(), false) }
        } catch CocoaError.fileReadNoSuchFile {
            return (InboxSnapshot(), false)
        }
        return try (snapshot(context()), true)
    }

    func load() throws -> InboxSnapshot {
        try loadForLaunch().snapshot
    }

    func open(_ id: UUID, thumbnail: Bool = false) throws -> Shot {
        try Task.checkCancellation()
        let context = try thumbnail ? thumbnailReader() : context()
        guard let item = try capture(id, in: context) else { throw InboxError.missing }
        return try item.open(thumbnail: thumbnail)
    }

    func save(
        _ shot: Shot, editing: Bool, reportID: UUID?, files: TransferFiles = .shared
    ) async throws -> InboxSnapshot {
        guard editing else { return try persist(shot, editing: false, reportID: reportID) }
        return try await files.modifying([shot.id]) {
            try await self.persist(shot, editing: true, reportID: reportID)
        }
    }

    private func persist(_ shot: Shot, editing: Bool, reportID: UUID?) throws -> InboxSnapshot {
        let lock = try LibraryLock(directory)
        defer { lock.release() }
        let context = try context()
        var cleaned = shot
        cleaned.pins = shot.commentedPins
        let existing = try capture(shot.id, in: context)
        if let existing, existing.revision == shot.writeID {
            // A retry after a lost acknowledgement must never append the shot twice.
            try verifyRetry(existing, shot: cleaned, editing: editing, reportID: reportID, in: context)
            let result = try snapshot(context)
            unverified.remove(shot.writeID)
            return result
        }
        guard !unverified.contains(shot.writeID) else { throw InboxError.changed }
        let item: StoredCapture
        if editing {
            guard let existing else { throw InboxError.missing }
            guard existing.revision == shot.revision else { throw InboxError.changed }
            item = existing
            try item.update(cleaned)
        } else {
            guard existing == nil, shot.revision == nil else { throw InboxError.changed }
            if let reportID {
                guard let report = try reports(context).first(where: { $0.id == reportID }),
                    !report.members.contains(shot.id)
                else { throw InboxError.missing }
                report.members.append(shot.id)
            }
            item = try StoredCapture(cleaned)
            context.insert(item)
        }
        item.revision = shot.writeID
        return try commit(item, shot: cleaned, in: context)
    }

    private func commit(_ item: StoredCapture, shot: Shot, in context: ModelContext) throws -> InboxSnapshot {
        let expected = try reports(context).map(\.summary)
        guard let png = item.content?.png, let notes = item.content?.annotations else { throw InboxError.image }
        try context.save()
        do {
            let reader = try readback(directory)
            let result = try snapshot(reader)
            guard let saved = try capture(shot.id, in: reader), saved.revision == shot.writeID,
                saved.content?.annotations == notes, saved.content?.png == png,
                saved.pinCount == shot.pins.count, result.reports == expected
            else { throw InboxError.unverified }
            return result
        } catch {
            unverified.insert(shot.writeID)
            throw InboxError.unverified
        }
    }

    private func verifyRetry(
        _ item: StoredCapture, shot: Shot, editing: Bool, reportID: UUID?, in context: ModelContext
    ) throws {
        let saved = try item.open(thumbnail: false)
        guard saved.pins == shot.pins, saved.marks == shot.marks, editing == (shot.revision != nil)
        else { throw InboxError.changed }
        if !editing {
            let links = try reports(context).filter { $0.members.contains(shot.id) }.map(\.id)
            guard links == [reportID].compactMap({ $0 }),
                try StoredCapture(shot).content?.png == item.content?.png
            else { throw InboxError.changed }
        }
    }

    func startReport(_ title: String, selection: Set<UUID>) throws -> (InboxSnapshot, UUID) {
        let lock = try LibraryLock(directory)
        defer { lock.release() }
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
        let lock = try LibraryLock(directory)
        defer { lock.release() }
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
        let lock = try LibraryLock(directory)
        defer { lock.release() }
        let context = try context()
        guard let report = try reports(context).first(where: { $0.id == original.id }),
            report.summary == original
        else { throw ReviewError.changed }
        context.delete(report)
        let result = try snapshot(context)
        try context.save()
        return result
    }

    func delete(_ ids: Set<UUID>, files: TransferFiles = .shared) async throws -> InboxSnapshot {
        try await files.modifying(ids) { try await self.removeCaptures(ids) }
    }

    private func removeCaptures(_ ids: Set<UUID>) throws -> InboxSnapshot {
        let lock = try LibraryLock(directory)
        defer { lock.release() }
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
