import SwiftUI

@MainActor
@Observable
final class ShelfController: NSObject {
    weak var model: InboxModel?
    weak var host: NSWindow?
    private var panel: NSPanel?
    private var lastOrigin: CGPoint?
    private var latest: CaptureSummary?
    private var restorePinned = false
    var visible: Bool { panel != nil && latest == nil }
    var showing: Bool { panel != nil }

    func contains(_ item: CaptureSummary) -> Bool {
        latest?.revision == item.revision && model?.snapshot.captures.contains { $0.revision == item.revision } == true
    }

    func suspend() {
        restorePinned = pinned && visible
        hide()
    }

    func saved(_ item: CaptureSummary) {
        defer { restorePinned = false }
        guard host != nil, !visible, !NSApp.isHidden else { return }
        if restorePinned && pinned {
            present()
        } else if ShelfSettings.shared.enabled {
            present(item)
        }
    }

    var pinned = false
    var reveal: (() -> Void)?

    func toggle() {
        guard model?.sharing == false else { return }
        if visible { hide() } else { present() }
    }

    private func present(_ item: CaptureSummary? = nil) {
        guard let model, model.loaded, !model.preventsCapture, !model.live.busy,
            host?.attachedSheet == nil, NSApp.modalWindow == nil, let screen = Self.pointerScreen
        else { return }
        hide()
        latest = item
        let frame = Self.frame(in: screen.visibleFrame, origin: lastOrigin, thumbnail: item != nil)
        let panel = ShelfPanel(
            contentRect: frame, styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered, defer: false)
        panel.title = item == nil ? "Screenshot Shelf" : "Saved Screenshot"
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isRestorable = false
        if let item {
            panel.contentView = hosting(SavedThumbnail(model: model, item: item))
        } else {
            panel.contentView = hosting(ShelfView(model: model))
        }
        panel.setFrame(frame, display: false)
        self.panel = panel
        if NSApp.isHidden {
            host?.orderOut(nil)
            NSApp.unhideWithoutActivation()
            host?.orderOut(nil)
        }
        panel.orderFrontRegardless()
        NotificationCenter.default.addObserver(
            self, selector: #selector(applicationHiding(_:)), name: NSApplication.willHideNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(displayChanged(_:)), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
    }

    private func hosting<Content: View>(_ content: Content) -> NSView {
        let view = NSHostingView(rootView: content)
        view.sizingOptions = []
        return view
    }

    func hide() {
        guard let panel else { return }
        if visible { lastOrigin = panel.frame.origin }
        latest = nil
        NotificationCenter.default.removeObserver(self, name: NSApplication.willHideNotification, object: nil)
        NotificationCenter.default.removeObserver(
            self, name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        panel.orderOut(nil)
        panel.contentView = nil
        self.panel = nil
    }

    func move(with event: NSEvent) {
        panel?.performDrag(with: event)
        clampPanel()
    }

    @objc private func applicationHiding(_: Notification) { hide() }
    @objc private func displayChanged(_: Notification) { clampPanel() }

    private func clampPanel() {
        guard let panel, let screen = panel.screen ?? Self.pointerScreen else { return }
        panel.setFrame(
            Self.frame(in: screen.visibleFrame, origin: panel.frame.origin, thumbnail: latest != nil), display: true)
    }

    private static var pointerScreen: NSScreen? {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    }

    static func frame(in visible: CGRect, origin: CGPoint?, thumbnail: Bool = false) -> CGRect {
        let safe = visible.insetBy(dx: 12, dy: 12)
        if thumbnail {
            let width = min(safe.width, 182)
            return CGRect(x: safe.maxX - width, y: safe.minY, width: width, height: min(146, safe.height))
        }
        let size = CGSize(width: min(536, safe.width), height: min(158, safe.height))
        let point = origin ?? CGPoint(x: safe.midX - size.width / 2, y: safe.minY + 10)
        let horizontal = min(max(point.x, safe.minX), safe.maxX - size.width)
        let vertical = min(max(point.y, safe.minY), safe.maxY - size.height)
        return CGRect(origin: CGPoint(x: horizontal, y: vertical), size: size)
    }

    func showInbox(report: ReportSummary? = nil, capture: UUID? = nil) {
        guard let model, !model.preventsCapture, !model.sharing, !model.live.busy else { return }
        hide()
        model.browse(report?.id)
        if let capture { model.selection = [capture] }
        reveal?()
        if let report, !report.members.isEmpty { model.startReview() }
    }

    func finishDrag(_ accepted: Bool) {
        model?.sharing = false
        if latest != nil && !ShelfSettings.shared.enabled { hide() }
        if accepted && (!pinned || latest != nil) { hide() }
    }
}

private final class ShelfPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
