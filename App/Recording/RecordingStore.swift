#if DEBUG
    import CryptoKit
    import Darwin
    import Foundation

    enum RecordingStoreError: Error, Equatable {
        case busy, changed, unsafePath, damaged, missing
    }

    /// Prototype only. The caller supplies a dedicated, private directory it owns.
    /// Readers follow a single atomic pointer. Orphan revisions never become recovery candidates.
    struct RecordingStore: Sendable {
        enum Stage { case beforePublish, afterPublish }
        let root: URL
        var checkpoint: @Sendable (Stage) throws -> Void = { _ in }

        private struct Snapshot: Codable {
            let project: RecordingProject
            let digests: [Data]
        }

        private struct Pointer: Codable {
            let revision: UUID
            let digest: Data
        }

        func open(_ id: UUID) throws -> RecordingProject {
            try read(id).project
        }

        func media(_ segment: UUID, in project: RecordingProject) throws -> Data {
            let snapshot = try current(project)
            guard let index = snapshot.project.segments.firstIndex(where: { $0.id == segment }) else {
                throw RecordingStoreError.missing
            }
            return try verified(file(segment, "mov", in: project.id), digest: snapshot.digests[index])
        }

        /// Only append can introduce a new source. Its ID can never replace existing bytes.
        func append(
            _ segment: RecordingSegment, bytes: Data, to prior: RecordingProject?, marks: [RecordingMark]? = nil
        ) throws -> RecordingProject {
            try locked {
                let previous = try prior.map(current)
                let id = previous?.project.id ?? UUID()
                var edits = previous?.project.edits ?? RecordingEdits()
                if let marks { edits.marks = marks }
                let project = RecordingProject(
                    version: edits.marks == nil ? 1 : 2, id: id, revision: UUID(),
                    segments: (previous?.project.segments ?? []) + [segment],
                    edits: edits)
                _ = try project.timeline()
                guard !bytes.isEmpty else { throw RecordingStoreError.damaged }
                if previous == nil {
                    try FileManager.default.createDirectory(
                        at: directory(id), withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                }
                let url = file(segment.id, "mov", in: id)
                let digest = Data(SHA256.hash(data: bytes))
                // A retry may reuse a fully staged orphan only when its digest matches.
                if !FileManager.default.fileExists(atPath: url.path) {
                    try bytes.write(to: url, options: .withoutOverwriting)
                }
                _ = try verified(url, digest: digest)
                return try publish(project, digests: (previous?.digests ?? []) + [digest])
            }
        }

        func save(_ edits: RecordingEdits, to prior: RecordingProject) throws -> RecordingProject {
            try locked {
                let snapshot = try current(prior)
                let next = RecordingProject(
                    version: edits.marks == nil ? 1 : 2, id: prior.id, revision: UUID(),
                    segments: snapshot.project.segments, edits: edits)
                _ = try next.timeline()
                return try publish(next, digests: snapshot.digests)
            }
        }

        func playbackFiles(for project: RecordingProject) throws -> [URL] {
            let verified = try current(project)
            guard verified.project == project, project.edits.cuts.isEmpty, project.edits.mutes.isEmpty
            else { throw RecordingStoreError.changed }
            return project.segments.map { file($0.id, "mov", in: project.id) }
        }

        private func current(_ expected: RecordingProject) throws -> Snapshot {
            let snapshot = try read(expected.id)
            guard snapshot.project.revision == expected.revision else { throw RecordingStoreError.changed }
            return snapshot
        }

        private func publish(_ project: RecordingProject, digests: [Data]) throws -> RecordingProject {
            let data = try JSONEncoder().encode(Snapshot(project: project, digests: digests))
            let pointer = Pointer(revision: project.revision, digest: Data(SHA256.hash(data: data)))
            let url = file(project.revision, "json", in: project.id)
            try data.write(to: url, options: .withoutOverwriting)
            _ = try verified(url, digest: pointer.digest)
            try checkpoint(.beforePublish)
            try JSONEncoder().encode(pointer).write(
                to: directory(project.id).appendingPathComponent("current"),
                options: .atomic)
            try checkpoint(.afterPublish)
            return project
        }

        private func read(_ id: UUID) throws -> Snapshot {
            try check(root, type: .typeDirectory)
            try check(directory(id), type: .typeDirectory)
            let head = directory(id).appendingPathComponent("current")
            try check(head, type: .typeRegular)
            let decoder = JSONDecoder()
            let pointer = try decoder.decode(Pointer.self, from: Data(contentsOf: head))
            let data = try verified(file(pointer.revision, "json", in: id), digest: pointer.digest)
            let snapshot = try decoder.decode(Snapshot.self, from: data)
            let project = snapshot.project
            guard project.id == id, project.revision == pointer.revision,
                snapshot.digests.count == project.segments.count
            else { throw RecordingStoreError.damaged }
            _ = try project.timeline()
            for (segment, digest) in zip(project.segments, snapshot.digests) {
                _ = try verified(file(segment.id, "mov", in: id), digest: digest)
            }
            return snapshot
        }

        private func directory(_ id: UUID) -> URL {
            root.appendingPathComponent(id.uuidString, isDirectory: true)
        }

        private func file(_ key: UUID, _ suffix: String, in id: UUID) -> URL {
            directory(id).appendingPathComponent(key.uuidString).appendingPathExtension(suffix)
        }

        private func verified(_ url: URL, digest: Data) throws -> Data {
            try check(url, type: .typeRegular)
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            guard Data(SHA256.hash(data: data)) == digest else { throw RecordingStoreError.damaged }
            return data
        }

        private func check(_ url: URL, type: FileAttributeType) throws {
            let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attrs[.type] as? FileAttributeType == type,
                type != .typeRegular || attrs[.referenceCount] as? Int == 1
            else {
                throw RecordingStoreError.unsafePath
            }
        }

        private func locked<T>(_ work: () throws -> T) throws -> T {
            let descriptor = Darwin.open(root.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
            guard descriptor >= 0 else { throw RecordingStoreError.unsafePath }
            defer { close(descriptor) }
            guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw RecordingStoreError.busy }
            return try work()
        }
    }
#endif
