import Foundation

/// A private URL per drag. A sibling marker distinguishes a preparation from a
/// delivered copy without putting metadata in the recipient's folder.
actor TransferFiles {
    static let shared: TransferFiles = {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return TransferFiles(parent: URL.temporaryDirectory.appending(component: UUID().uuidString))
        }
        return TransferFiles(parent: FixtureSession.id.map(FixtureSession.directory) ?? URL.temporaryDirectory)
    }()
    nonisolated let claims = DragClaims()
    private let folder: URL
    private let lifetime: TimeInterval = 600
    private var prepared: [URL: Set<UUID>] = [:]
    private var abandoned = Set<URL>()
    private var changing = Set<UUID>()
    private var generations: [UUID: Int] = [:]
    private var recovered = false
    private let remove: @Sendable (URL) throws -> Void

    init(
        parent: URL,
        remove: @escaping @Sendable (URL) throws -> Void = { try FileManager.default.removeItem(at: $0) }
    ) {
        folder = parent.appending(path: "BugDropTransfers", directoryHint: .isDirectory)
        self.remove = remove
    }

    struct Ticket: Sendable {
        let generations: [UUID: Int]
    }

    func ticket(_ ids: Set<UUID>) throws -> Ticket {
        guard changing.isDisjoint(with: ids) else { throw InboxError.busy }
        return Ticket(generations: Dictionary(uniqueKeysWithValues: ids.map { ($0, generations[$0, default: 0]) }))
    }

    /// Invalidate in-flight renderers before removing their staged attachments.
    /// The actor can reenter while the library transaction is running.
    func modifying<T: Sendable>(_ ids: Set<UUID>, perform: @Sendable () async throws -> T) async throws -> T {
        guard changing.isDisjoint(with: ids) else { throw InboxError.busy }
        if !recovered { try resumeCleanup() }
        changing.formUnion(ids)
        defer { changing.subtract(ids) }
        for id in ids { generations[id, default: 0] += 1 }
        for (url, sources) in prepared where !ids.isDisjoint(with: sources) {
            try revoke(url)
        }
        return try await perform()
    }

    func stage(_ data: Data, filename: String, ticket: Ticket) throws -> URL {
        try Task.checkCancellation()
        if !recovered { try resumeCleanup() }
        let sources = Set(ticket.generations.keys)
        guard try self.ticket(sources).generations == ticket.generations else { throw InboxError.changed }
        let directory = folder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let url = directory.appending(component: filename)
        guard url.deletingLastPathComponent().standardizedFileURL.path == directory.path,
            !filename.contains("/"), !filename.contains("\0"), filename != ".", filename != "..", !filename.isEmpty
        else { throw CocoaError(.fileWriteInvalidFileName) }
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        prepared[url] = sources
        do {
            try Data().write(to: marker(directory), options: .withoutOverwriting)
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            try Task.checkCancellation()
            claims.register(url)
            return url
        } catch {
            try revoke(url)
            throw error
        }
    }

    func finish(_ url: URL, accepted: Bool) throws {
        let directory = url.deletingLastPathComponent()
        guard prepared[url] != nil, owns(directory) else { return }
        if accepted {
            do {
                try FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: directory.path)
                do { try remove(marker(directory)) } catch CocoaError.fileNoSuchFile {
                    // A previous attempt already removed the marker.
                }
                expire(directory, after: lifetime)
            } catch CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile {
                try discard(directory)
            }
        } else {
            try discard(directory)
        }
        claims.end(url)
        abandoned.remove(url)
        prepared[url] = nil
    }

    func resumeCleanup(now: Date = .now) throws {
        for url in abandoned { try finish(url, accepted: false) }
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isDirectoryKey, .isSymbolicLinkKey]
        let contents: [URL]
        do {
            contents = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))
        } catch CocoaError.fileReadNoSuchFile {
            recovered = true
            return
        }
        let live = Set(prepared.keys.map { $0.deletingLastPathComponent().path })
        for directory in contents where owns(directory) && !live.contains(directory.path) {
            let values = try directory.resourceValues(forKeys: keys)
            guard values.isDirectory == true, values.isSymbolicLink != true, let date = values.contentModificationDate
            else { continue }
            let remaining = lifetime - now.timeIntervalSince(date)
            if remaining <= 0 || contents.contains(where: { $0.path == marker(directory).path }) {
                try discard(directory)
            } else {
                expire(directory, after: min(lifetime, remaining))
            }
        }
        recovered = true
    }

    func revoke(_ url: URL) throws {
        guard prepared[url] != nil else { return }
        try claims.withdraw(url)
        abandoned.insert(url)
        do { try finish(url, accepted: false) } catch {
            recovered = false
            throw error
        }
    }

    func abandon(_ url: URL) {
        do { try revoke(url) } catch {
            // Keep the entry registered so a conflicting edit has to remove it first.
            Task {
                do {
                    try await Task.sleep(for: .seconds(5))
                    if abandoned.contains(url) { try finish(url, accepted: false) }
                } catch {
                    recovered = false
                }
            }
        }
    }

    private func marker(_ directory: URL) -> URL {
        folder.appending(component: ".pending-" + directory.lastPathComponent)
    }

    private func discard(_ directory: URL) throws {
        for file in [directory, marker(directory)] {
            do { try remove(file) } catch CocoaError.fileNoSuchFile { continue }
            guard !FileManager.default.fileExists(atPath: file.path) else { throw CocoaError(.fileWriteUnknown) }
        }
    }

    private func owns(_ directory: URL) -> Bool {
        UUID(uuidString: directory.lastPathComponent) != nil
            && directory.deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path
    }

    private func expire(_ directory: URL, after interval: TimeInterval) {
        Task {
            do {
                try await Task.sleep(for: .seconds(interval))
                try discard(directory)
            } catch {
                recovered = false
            }
        }
    }
}

extension InboxStore {
    func dragPNG(_ item: CaptureSummary, files: TransferFiles = .shared) async throws -> URL {
        let ticket = try await files.ticket([item.id])
        let shot = try open(item)
        let rendered = try await PNGRenderer().render(shot, request: .marksOnly)
        let name = "Screenshot-\(UUID().uuidString.prefix(8)).png"
        let url = try await files.stage(rendered.data, filename: name, ticket: ticket)
        do {
            try Task.checkCancellation()
            guard try load().captures.contains(where: { $0.id == item.id && $0.revision == item.revision })
            else { throw InboxError.missing }
            return url
        } catch {
            try await files.revoke(url)
            throw error
        }
    }

    func open(_ summary: CaptureSummary, thumbnail: Bool = false) throws -> Shot {
        let shot = try open(summary.id, thumbnail: thumbnail)
        guard shot.revision == summary.revision else { throw InboxError.changed }
        return shot
    }
}
