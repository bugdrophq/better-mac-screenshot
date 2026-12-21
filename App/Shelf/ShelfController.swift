import SwiftUI

@MainActor
@Observable
final class ShelfController: NSObject {
    weak var model: InboxModel?
    weak var host: NSWindow?
    private var panel: NSPanel?
    private var lastOrigin: CGPoint?
    private(set) var visible = false
    var pinned = false
    var reveal: (() -> Void)?

    func toggle() {
        guard model?.sharing == false else { return }
        if visible { hide() } else { present() }
    }

    private func present() {
        guard let model, model.loaded, !model.preventsCapture, !model.live.busy,
            host?.attachedSheet == nil, NSApp.modalWindow == nil, let screen = Self.pointerScreen
        else { return }
        let frame = Self.frame(in: screen.visibleFrame, origin: lastOrigin)
        let panel = ShelfPanel(
            contentRect: frame, styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered, defer: false)
        panel.title = "Screenshot Shelf"
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isRestorable = false
        let hostView = NSHostingView(rootView: ShelfView(model: model))
        hostView.sizingOptions = []
        panel.contentView = hostView
        panel.setFrame(frame, display: false)
        self.panel = panel
        visible = true
        if NSApp.isHidden {
            host?.orderOut(nil)
            NSApp.unhideWithoutActivation()
            host?.orderOut(nil)
        }
        panel.orderFrontRegardless()
        NotificationCenter.default.addObserver(
            self, selector: #selector(hide), name: NSApplication.willHideNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(clampPanel), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
    }

    @objc func hide() {
        guard let panel else { return }
        lastOrigin = panel.frame.origin
        NotificationCenter.default.removeObserver(self, name: NSApplication.willHideNotification, object: nil)
        NotificationCenter.default.removeObserver(
            self, name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        panel.orderOut(nil)
        panel.contentView = nil
        self.panel = nil
        visible = false
    }

    func move(with event: NSEvent) {
        panel?.performDrag(with: event)
        clampPanel()
    }

    @objc private func clampPanel() {
        guard let panel, let screen = panel.screen ?? Self.pointerScreen else { return }
        panel.setFrame(Self.frame(in: screen.visibleFrame, origin: panel.frame.origin), display: true)
    }

    private static var pointerScreen: NSScreen? {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    }

    static func frame(in visible: CGRect, origin: CGPoint?) -> CGRect {
        let safe = visible.insetBy(dx: 12, dy: 12)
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
        if accepted && !pinned { hide() }
    }
}

private final class ShelfPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
