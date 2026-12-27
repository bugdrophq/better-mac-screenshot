import Darwin
import Foundation

/// All cooperating writers take this short, nonblocking lock before reading the
/// current revision. The kernel also closes it on unexpected process exit.
struct LibraryLock {
    private let descriptor: Int32

    init(_ directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let handle = Darwin.open(directory.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard handle >= 0 else { throw CocoaError(.fileReadUnknown) }
        guard flock(handle, LOCK_EX | LOCK_NB) == 0 else {
            close(handle)
            throw InboxError.busy
        }
        descriptor = handle
    }

    func release() {
        close(descriptor)
    }
}
