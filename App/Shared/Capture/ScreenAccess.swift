import CoreGraphics
import Observation

/// A Settings toggle may still belong to a different build. Check this process directly.
@MainActor
@Observable
final class ScreenAccess {
    private let preflight: () -> Bool
    private let request: () -> Bool
    private(set) var requested = false
    private(set) var granted = false

    init(
        preflight: @escaping () -> Bool = { CGPreflightScreenCaptureAccess() },
        request: @escaping () -> Bool = { CGRequestScreenCaptureAccess() }
    ) {
        self.preflight = preflight
        self.request = request
    }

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
        _ = request()
        return refresh()
    }
}
