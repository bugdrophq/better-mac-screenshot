import Foundation
import Synchronization

/// AppKit starts a drag synchronously. Claiming and revoking a ready URL must
/// therefore be mutually exclusive without waiting on rendering or disk I/O.
final class DragClaims: Sendable {
    private enum State { case ready, active }
    private let entries = Mutex<[URL: State]>([:])

    func register(_ url: URL) {
        entries.withLock { $0[url] = .ready }
    }

    func begin(_ url: URL) -> Bool {
        entries.withLock {
            guard $0[url] == .ready else { return false }
            $0[url] = .active
            return true
        }
    }

    func withdraw(_ url: URL) throws {
        try entries.withLock {
            guard $0[url] != .active else { throw InboxError.busy }
            $0[url] = nil
        }
    }

    func end(_ url: URL) {
        entries.withLock { $0[url] = nil }
    }
}
