// Standalone Debug test. Run with the command in docs/recording-prototype.md.
import CryptoKit
import Foundation

@main
struct RecordingRecovery {
    private struct Receipt: Codable {
        let project: RecordingProject
        let digest: Data
    }

    static func main() async throws {
        let arguments = CommandLine.arguments
        if arguments.count == 3 {
            let directory = URL(fileURLWithPath: arguments[2], isDirectory: true)
            if arguments[1] == "interrupt" {
                try interrupt(directory)
            } else if arguments[1] == "resume" {
                try await resume(directory)
            } else {
                throw RecordingError.invalidProject
            }
            return
        }
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: root) }
        for (action, status) in [("interrupt", Int32(87)), ("resume", Int32(0))] {
            let child = Process()
            child.executableURL = URL(fileURLWithPath: arguments[0])
            child.arguments = [action, root.path]
            try child.run()
            child.waitUntilExit()
            guard child.terminationReason == .exit, child.terminationStatus == status else {
                throw RecordingWriterError.failed
            }
        }
        print("Verified interruption, fresh-process recovery, 1,830 decoded frames, editing and recreation.")
    }

    private static func writer(_ directory: URL) throws -> RecordingWriter {
        try RecordingWriter(scratch: directory, width: 96, height: 64, microphone: true, system: true)
    }

    private static func interrupt(_ root: URL) throws {
        let store = RecordingStore(root: root)
        let first = try writer(root)
        try RecordingFixture.write(1800, to: first, mic: true, system: true)
        let (segment, bytes) = try first.finish()
        let project = try store.append(segment, bytes: bytes, to: nil)
        let receipt = Receipt(project: project, digest: Data(SHA256.hash(data: bytes)))
        try JSONEncoder().encode(receipt).write(
            to: root.appendingPathComponent("receipt"), options: .withoutOverwriting)
        let unfinished = try writer(root)
        try RecordingFixture.write(18, to: unfinished, mic: true, system: true)
        withExtendedLifetime(unfinished) { _exit(87) }
    }

    private static func resume(_ root: URL) async throws {
        let store = RecordingStore(root: root)
        let receipt = try JSONDecoder().decode(
            Receipt.self, from: Data(contentsOf: root.appendingPathComponent("receipt")))
        let prior = try store.open(receipt.project.id)
        guard prior == receipt.project, prior.segments.count == 1 else { throw RecordingStoreError.changed }
        let next = try writer(root)
        try RecordingFixture.write(30, to: next, mic: true, system: true)
        let (segment, bytes) = try next.finish()
        let joined = try store.append(segment, bytes: bytes, to: prior)
        let edits = RecordingEdits(mutes: [.init(start: 0, end: Int64(RecordingProject.timescale))])
        let edited = try store.save(edits, to: joined)
        let reopened = try store.open(prior.id)
        guard reopened == edited, reopened.edits == edits, reopened.segments.count == 2 else {
            throw RecordingStoreError.changed
        }
        for (source, count) in zip(reopened.segments, [1800, 30]) {
            let data = try store.media(source.id, in: reopened)
            let expected = count == 1800 ? receipt.digest : Data(SHA256.hash(data: bytes))
            guard Data(SHA256.hash(data: data)) == expected else { throw RecordingStoreError.damaged }
            let url = root.appendingPathComponent(UUID().uuidString + ".mov")
            try data.write(to: url, options: .withoutOverwriting)
            try await RecordingFixture.verify(url, segment: source, count: count)
        }
        try recreate(in: root, segment: segment, bytes: bytes)
    }

    private static func recreate(in root: URL, segment: RecordingSegment, bytes: Data) throws {
        let directory = root.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let store = RecordingStore(root: directory)
        let first = try store.append(segment, bytes: bytes, to: nil)
        try FileManager.default.removeItem(at: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let second = try store.append(segment, bytes: bytes, to: nil)
        guard first.id != second.id, try store.open(second.id) == second else { throw RecordingStoreError.changed }
        do {
            _ = try store.save(RecordingEdits(), to: first)
            throw RecordingStoreError.changed
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return
        }
    }
}
