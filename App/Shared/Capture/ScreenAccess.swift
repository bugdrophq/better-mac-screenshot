import CoreGraphics
import Foundation
import Observation

/// A Settings toggle may still belong to a different build. Check this process directly.
@MainActor
@Observable
final class ScreenAccess {
    private var preflight: () -> Bool
    private var preferences: UserDefaults?
    private static let requestKey = "screenCaptureRequested.v1"
    private let request: () -> Bool
    private(set) var requested = false
    private(set) var canRetry = false
    private(set) var granted = false

    init(
        preflight: @escaping () -> Bool = { CGPreflightScreenCaptureAccess() },
        request: @escaping () -> Bool = { CGRequestScreenCaptureAccess() }
    ) {
        self.preflight = preflight
        self.request = request
    }

    // Only remember the user's request. The current process must verify the grant.
    func rememberRequests(in defaults: UserDefaults) {
        preferences = defaults
        requested = defaults.bool(forKey: Self.requestKey)
        canRetry = requested
    }

    // Restoring an earlier request must not strand users after a macOS privacy reset.
    func retryRequest() {
        guard canRetry, !refresh() else { return }
        canRetry = false
        requested = false
        requestAccess()
    }

    #if FIXTURE_ONLY
        func simulateApproval() {
            preflight = { true }
            refresh()
        }
    #endif

    @discardableResult
    func refresh() -> Bool {
        granted = preflight()
        return granted
    }

    @discardableResult
    func requestAccess() -> Bool {
        if refresh() { return true }
        guard !requested else { return false }
        requested = true
        preferences?.set(true, forKey: Self.requestKey)
        _ = request()
        return refresh()
    }
}
