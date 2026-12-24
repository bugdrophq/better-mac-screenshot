import SwiftUI

@MainActor
@Observable
final class LiveSession: NSObject {
    private(set) var busy = false
    private(set) var committing = false
    private(set) var target: LiveTarget?
    private(set) var message: String?
    #if FIXTURE_ONLY
        let access = ScreenAccess(
            preflight: { CommandLine.arguments.contains("--sample-capture") }, request: { false })
    #elseif DEBUG
        // Unit tests exercise the permission boundary without a key window or desktop access.
        var access = ScreenAccess()
        var testSelection: (() -> Void)?
    #else
        let access = ScreenAccess()
    #endif
    private var reviewer: NSRunningApplication?
    private weak var studio: CaptureModel?
    private weak var reviewerHost: NSWindow?
    private weak var inboxWindow: NSWindow?
    private var overlays: [OrbitWindow] = []
    private var windows: [LiveTarget] = []
    private var anchor: CapturePress?
    private var work: Task<Void, Never>?

    override init() {
        super.init()
        let center = NotificationCenter.default
        for name in [NSApplication.didResignActiveNotification, NSApplication.didChangeScreenParametersNotification] {
            center.addObserver(self, selector: #selector(interrupted(_:)), name: name, object: nil)
        }
    }

    func dismissMessage() {
        message = nil
    }

    func triggerShortcut(_ model: CaptureModel, host: NSWindow) {
        guard !busy, !model.sharing else { return }
        let front = NSWorkspace.shared.frontmostApplication
        let previous = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        if model.preventsCapture {
            // Keep the unfinished capture intact, including any current text edit.
            model.revealEditor()
            show(host)
            return
        }
        model.prepareForCapture()
        message = nil
        guard access.refresh() else {
            show(host)
            return
        }
        model.selectionWillBegin()
        studio = model
        reviewer = previous
        reviewerHost = host
        busy = true
        inboxWindow = host
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        host.orderOut(nil)
        NSApp.activate()
        work = Task { [weak self] in
            for _ in 0..<40 {
                if NSApp.isActive { break }
                do { try await Task.sleep(for: .milliseconds(25)) } catch { return }
            }
            guard let self, !Task.isCancelled else { return }
            guard NSApp.isActive else {
                message = "Couldn’t activate selection. Try again."
                finish()
                return
            }
            present(model, host: host)
        }
    }

    private func show(_ host: NSWindow) {
        if NSApp.isHidden { NSApp.unhide(nil) }
        if host.isMiniaturized { host.deminiaturize(nil) }
        NSApp.activate()
        host.makeKeyAndOrderFront(nil)
    }

    @discardableResult
    func returnToReviewer() -> Bool {
        defer {
            reviewer = nil
            reviewerHost = nil
        }
        guard let reviewer, !reviewer.isTerminated, NSApp.isActive else { return false }
        NSApp.yieldActivation(to: reviewer)
        guard reviewer.activate() else { return false }
        reviewerHost?.orderOut(nil)
        return true
    }

    // Capture actions only check access. The Live view has a separate permission button.
    func begin(_ model: CaptureModel) {
        guard !busy, !model.preventsCapture else { return }
        let host = NSApp.keyWindow
        #if DEBUG && !FIXTURE_ONLY
            guard host != nil || testSelection != nil else { return }
        #else
            guard host != nil else { return }
        #endif
        message = nil
        guard access.refresh() else { return }
        #if DEBUG && !FIXTURE_ONLY
            if let testSelection {
                testSelection()
                return
            }
        #endif
        guard let host else { return }
        guard NSApp.isActive else {
            message = "Return to the app and select again."
            return
        }
        reviewer = nil
        model.selectionWillBegin()
        studio = model
        present(model, host: host)
    }

    private func present(_ model: CaptureModel, host: NSWindow) {
        let start = Date.now
        overlays = NSScreen.screens.compactMap {
            OrbitWindow(screen: $0, session: self, studio: model, start: start)
        }
        guard let first = overlays.first else {
            message = "No display available."
            finish()
            return
        }
        busy = true
        inboxWindow = host
        host.orderOut(nil)
        windows = LiveCapture.windows()
        for overlay in overlays {
            overlay.orderFrontRegardless()
            overlay.highlightUnderPointer()
        }
        first.makeKey()
    }

    func pointer(_ type: NSEvent.EventType, at local: CGPoint, display: CGDirectDisplayID, frame: CGRect) {
        guard busy, !committing else { return }
        let global = CGPoint(x: local.x + frame.minX, y: local.y + frame.minY)
        switch type {
        case .mouseMoved:
            if anchor == nil { target = hit(global) }
        case .leftMouseDown:
            windows = LiveCapture.windows()
            let current = hit(global)
            anchor = CapturePress(display: display, point: local, highlighted: target, current: current)
            target = current
        case .leftMouseDragged, .leftMouseUp:
            guard anchor?.display == display else { return }
            if type == .leftMouseUp { windows = LiveCapture.windows() }
            let current = hit(global)
            target = anchor?.selection(at: local, size: frame.size, current: current)
            if type == .leftMouseUp {
                anchor = nil
                if let target { commit(target, display: display) } else { target = current }
            }
        default: break
        }
    }

    private func hit(_ point: CGPoint) -> LiveTarget? {
        windows.first { candidate in
            guard case .window(_, let bounds) = candidate else { return false }
            return bounds.contains(point)
        }
    }

    private func positionEditor(for selection: LiveTarget, display: CGDirectDisplayID) {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let host = inboxWindow, !host.styleMask.contains(.fullScreen),
            let screen = NSScreen.screens.first(where: { $0.deviceDescription[key] as? CGDirectDisplayID == display }),
            let frame = selection.editorFrame(
                display: display, quartz: CGDisplayBounds(display), screen: screen.frame,
                visible: screen.visibleFrame, size: host.frame.size
            )
        else { return }
        host.setFrame(frame, display: false)
    }

    private func commit(_ selection: LiveTarget, display: CGDirectDisplayID) {
        committing = true
        work = Task { [weak self] in
            guard let self else { return }
            do {
                if studio?.reduce == false && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    try await Task.sleep(for: .milliseconds(100))
                }
                try Task.checkCancellation()
                for overlay in overlays { overlay.orderOut(nil) }
                let image = try await LiveCapture.image(for: selection)
                try Task.checkCancellation()
                positionEditor(for: selection, display: display)
                studio?.edit(.live(image, region: selection.isRegion))
            } catch {
                guard !Task.isCancelled else { return }
                if access.refresh() {
                    message = "Couldn’t capture that selection. Try again or drag a region."
                }
            }
            finish()
        }
    }

    @objc private func interrupted(_: Notification) {
        cancel()
    }

    func cancel() {
        guard busy else { return }
        work?.cancel()
        finish(cancelled: true)
    }

    private func finish(cancelled: Bool = false) {
        work = nil
        target = nil
        anchor = nil
        windows = []
        for overlay in overlays {
            overlay.orderOut(nil)
            overlay.contentView = nil
            overlay.close()
        }
        overlays = []
        busy = false
        committing = false
        if message != nil || !access.granted { reviewer = nil }
        defer {
            inboxWindow = nil
            if let studio, !studio.editing { studio.selectionDidStop() }
            studio = nil
        }
        if cancelled, reviewer != nil {
            inboxWindow?.orderBack(nil)
            if returnToReviewer() { return }
        }
        if let inboxWindow {
            if NSApp.isActive {
                show(inboxWindow)
            } else {
                inboxWindow.orderBack(nil)
            }
        }
    }
}
