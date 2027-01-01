#if DEBUG
    import CryptoKit
    import Foundation
    import Testing

    @testable import BetterMacScreenshot

    struct RecordingStoreTests {
        private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        private var store: RecordingStore { RecordingStore(root: directory.appendingPathComponent("Recordings")) }
        private let bytes = Data("synthetic media".utf8)
        private let edits = RecordingEdits(mutes: [.init(start: 1, end: 10)])

        private func segment() -> RecordingSegment {
            RecordingSegment(id: UUID(), width: 96, height: 64, duration: 25, tracks: [.video, .system])
        }

        private func start() throws -> RecordingProject {
            try FileManager.default.createDirectory(at: store.root, withIntermediateDirectories: true)
            return try store.append(segment(), bytes: bytes, to: nil)
        }

        @Test func writers() throws {
            defer { try? FileManager.default.removeItem(at: directory) }
            let first = try start()
            let reader = store
            let other = store
            var writer = store
            writer.checkpoint = { stage in
                if stage == .beforePublish {
                    let previous = try reader.open(first.id)
                    #expect(previous == first)
                    #expect(throws: RecordingStoreError.busy) { try other.save(RecordingEdits(), to: first) }
                }
            }
            let saved = try writer.save(edits, to: first)
            #expect(saved.revision != first.revision)
            #expect(throws: RecordingStoreError.changed) { try other.save(RecordingEdits(), to: first) }
            #expect(try store.open(first.id) == saved)
            #expect(try store.media(first.segments[0].id, in: saved) == bytes)
        }

        @Test func beforeAndAfterCommit() throws {
            defer { try? FileManager.default.removeItem(at: directory) }
            let first = try start()
            let next = segment()
            var writer = store
            writer.checkpoint = { if $0 == .beforePublish { throw CocoaError(.fileWriteOutOfSpace) } }
            #expect(throws: CocoaError.self) { try writer.append(next, bytes: bytes, to: first) }
            #expect(try store.open(first.id) == first)
            #expect(throws: RecordingStoreError.missing) { try store.media(next.id, in: first) }
            #expect(throws: RecordingStoreError.damaged) { try store.append(next, bytes: Data([1]), to: first) }
            let resumed = try store.append(next, bytes: bytes, to: first)
            writer.checkpoint = { if $0 == .beforePublish { throw CocoaError(.fileWriteNoPermission) } }
            #expect(throws: CocoaError.self) { try writer.save(edits, to: resumed) }
            #expect(try store.open(first.id) == resumed)
            writer.checkpoint = { if $0 == .afterPublish { throw CancellationError() } }
            #expect(throws: CancellationError.self) { try writer.save(edits, to: resumed) }
            let latest = try store.open(first.id)
            #expect(latest.edits == edits)
            #expect(latest.segments == resumed.segments)
            #expect(throws: RecordingStoreError.changed) { try store.save(RecordingEdits(), to: resumed) }
        }

        @Test func corruptionIsNeverRolledBack() throws {
            defer { try? FileManager.default.removeItem(at: directory) }
            let first = try start()
            let latest = try store.save(edits, to: first)
            let folder = store.root.appendingPathComponent(first.id.uuidString)
            let manifest = folder.appendingPathComponent(latest.revision.uuidString + ".json")
            let unknown = Data("future version".utf8)
            try unknown.write(to: manifest)
            #expect(throws: RecordingStoreError.damaged) { try store.open(first.id) }
            #expect(throws: RecordingStoreError.damaged) { try store.save(RecordingEdits(), to: first) }
            #expect(try Data(contentsOf: manifest) == unknown)
            let pointer = folder.appendingPathComponent("current")
            try Data("../../unrelated".utf8).write(to: pointer)
            #expect(throws: DecodingError.self) { try store.open(first.id) }
        }

        @Test func missingReplacedOrLinkedMedia() throws {
            defer { try? FileManager.default.removeItem(at: directory) }
            let first = try start()
            let files = FileManager.default
            let folder = store.root.appendingPathComponent(first.id.uuidString)
            let media = folder.appendingPathComponent(first.segments[0].id.uuidString + ".mov")
            let inbox = directory.appendingPathComponent("Screenshots")
            try files.createDirectory(at: inbox, withIntermediateDirectories: false)
            let image = inbox.appendingPathComponent("fixture.png")
            try bytes.write(to: image)
            let digest = try SHA256.hash(data: Data(contentsOf: image))
            try Data([1]).write(to: media)
            #expect(throws: RecordingStoreError.damaged) { try store.open(first.id) }
            try files.removeItem(at: media)
            #expect(throws: CocoaError.self) { try store.open(first.id) }
            try files.createSymbolicLink(at: media, withDestinationURL: image)
            #expect(throws: RecordingStoreError.unsafePath) { try store.save(edits, to: first) }
            try files.removeItem(at: media)
            try files.linkItem(at: image, to: media)
            #expect(throws: RecordingStoreError.unsafePath) { try store.open(first.id) }
            #expect(try files.contentsOfDirectory(atPath: inbox.path) == ["fixture.png"])
            #expect(try SHA256.hash(data: Data(contentsOf: image)) == digest)
        }

        @Test func linkedDirectories() throws {
            defer { try? FileManager.default.removeItem(at: directory) }
            let project = try start()
            let files = FileManager.default
            let folder = store.root.appendingPathComponent(project.id.uuidString)
            let outside = directory.appendingPathComponent("outside")
            try files.moveItem(at: folder, to: outside)
            try files.createSymbolicLink(at: folder, withDestinationURL: outside)
            #expect(throws: RecordingStoreError.unsafePath) { try store.open(project.id) }
            let alias = directory.appendingPathComponent("alias")
            try files.createSymbolicLink(at: alias, withDestinationURL: store.root)
            let unsafe = RecordingStore(root: alias)
            #expect(throws: RecordingStoreError.unsafePath) { try unsafe.append(segment(), bytes: bytes, to: nil) }
        }
    }
#endif
