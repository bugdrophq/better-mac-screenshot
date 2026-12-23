import Foundation

/// A new file per drag keeps the receiver independent of edits and subsequent drops.
actor TransferFiles {
    static let shared = TransferFiles(
        parent: FixtureSession.id.map(FixtureSession.directory) ?? URL.temporaryDirectory)
    private let folder: URL
    private let lifetime: TimeInterval = 600

    init(parent: URL) {
        folder = parent.appending(path: "BugDropTransfers", directoryHint: .isDirectory)
    }

    func stage(_ data: Data, filename: String) throws -> URL {
        try Task.checkCancellation()
        let directory = folder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let url = directory.appending(component: filename)
        guard url.deletingLastPathComponent().standardizedFileURL.path == directory.path,
            !filename.contains("/"), !filename.contains("\0"), filename != ".", filename != "..", !filename.isEmpty
        else { throw CocoaError(.fileWriteInvalidFileName) }
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        do {
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            try Task.checkCancellation()
            return url
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    func finish(_ url: URL, accepted: Bool) {
        let directory = url.deletingLastPathComponent()
        guard owns(directory) else { return }
        if accepted {
            // Some apps read the URL asynchronously after the drag session finishes.
            try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: directory.path)
            expire(directory, after: lifetime)
        } else {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    func resumeCleanup(now: Date = .now) {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isDirectoryKey, .isSymbolicLinkKey]
        guard
            let contents = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: Array(keys))
        else { return }
        for directory in contents where owns(directory) {
            guard let values = try? directory.resourceValues(forKeys: keys),
                values.isDirectory == true, values.isSymbolicLink != true,
                let date = values.contentModificationDate
            else { continue }
            let remaining = lifetime - now.timeIntervalSince(date)
            if remaining <= 0 {
                try? FileManager.default.removeItem(at: directory)
            } else {
                expire(directory, after: min(lifetime, remaining))
            }
        }
    }

    private func owns(_ directory: URL) -> Bool {
        UUID(uuidString: directory.lastPathComponent) != nil
            && directory.deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path
    }

    private func expire(_ directory: URL, after interval: TimeInterval) {
        Task {
            do { try await Task.sleep(for: .seconds(interval)) } catch { return }
            try? FileManager.default.removeItem(at: directory)
        }
    }
}

extension InboxStore {
    func dragPNG(_ item: CaptureSummary, files: TransferFiles = .shared) async throws -> URL {
        let shot = try open(item.id)
        let rendered = try await PNGRenderer().render(shot, request: .marksOnly)
        // Keep the persistent library identifier out of recipient-facing filenames.
        let url = try await files.stage(rendered.data, filename: "Screenshot-\(UUID().uuidString.prefix(8)).png")
        do {
            try Task.checkCancellation()
            guard try load().captures.contains(where: { $0.id == item.id && $0.revision == item.revision })
            else { throw InboxError.missing }
            return url
        } catch {
            await files.finish(url, accepted: false)
            throw error
        }
    }
}
