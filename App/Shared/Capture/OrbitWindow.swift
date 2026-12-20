import SwiftUI

/// Local events on our own transparent windows only. No global event tap or Accessibility access.
@MainActor
final class OrbitWindow: NSWindow {
    private let display: CGDirectDisplayID
    private let displayFrame: CGRect
    private weak var session: LiveSession?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init?(screen: NSScreen, session: LiveSession, studio: CaptureModel, start: Date) {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let identifier = screen.deviceDescription[key] as? CGDirectDisplayID else { return nil }
        display = identifier
        displayFrame = CGDisplayBounds(identifier)
        self.session = session
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        hasShadow = false
        backgroundColor = .clear
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        acceptsMouseMovedEvents = true
        isExcludedFromWindowsMenu = true
        animationBehavior = .none
        let layer = LiveOverlay(session: session, display: display, frame: displayFrame, start: start)
            .environment(studio)
            .environment(\.colorScheme, studio.dark ? .dark : .light)
        let host = NSHostingView(rootView: layer)
        host.sizingOptions = []
        contentView = host
        setFrame(screen.frame, display: true)
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    override func sendEvent(_ event: NSEvent) {
        guard let session else { return super.sendEvent(event) }
        switch event.type {
        case .keyDown:
            if event.keyCode == 53 {
                session.cancel()
            } else if event.modifierFlags.contains(.command) {
                super.sendEvent(event)
            }
        case .rightMouseDown: session.cancel()
        case .mouseMoved, .leftMouseDown, .leftMouseDragged, .leftMouseUp:
            let point = event.locationInWindow
            let local = CGPoint(x: point.x, y: self.frame.height - point.y)
            session.pointer(event.type, at: local, display: display, frame: displayFrame)
        default: super.sendEvent(event)
        }
    }

    func highlightUnderPointer() {
        let point = mouseLocationOutsideOfEventStream
        let local = CGPoint(x: point.x, y: frame.height - point.y)
        if CGRect(origin: .zero, size: frame.size).contains(local) {
            session?.pointer(.mouseMoved, at: local, display: display, frame: displayFrame)
        }
    }
}
