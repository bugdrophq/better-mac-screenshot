#if DEBUG || FIXTURE_ONLY
    import AppKit

    /// Both QA processes use the same full window frames, including title bars.
    struct FixtureWindows {
        let inbox: CGRect
        let receiver: CGRect

        init(visible: CGRect) {
            let gap: CGFloat = 8
            let minimumInbox = CGSize(width: 760, height: 550)
            let minimumReceiver = CGSize(width: 210, height: 150)
            let width = min(780, visible.width, max(minimumInbox.width, visible.width - gap - minimumReceiver.width))
            let available = visible.width - width - gap
            let row = minimumReceiver.height + gap
            let stack = available < minimumReceiver.width && visible.height >= minimumInbox.height + row
            let height = min(630, visible.height - (stack ? row : 0))
            inbox = CGRect(origin: visible.origin, size: CGSize(width: width, height: height))

            if stack {
                receiver = CGRect(
                    x: visible.minX, y: inbox.maxY + gap,
                    width: min(284, visible.width), height: min(180, visible.height - height - gap))
            } else {
                // If neither arrangement fits, keep the drop target clear of the bottom toolbar.
                let size = CGSize(
                    width: min(284, max(minimumReceiver.width, available), visible.width),
                    height: min(180, visible.height))
                receiver = CGRect(
                    x: min(inbox.maxX + gap, visible.maxX - size.width),
                    y: available < size.width ? visible.midY - size.height / 2 : visible.minY,
                    width: size.width, height: size.height)
            }
        }

        static func appearance(for arguments: [String]) -> NSAppearance.Name {
            arguments.contains("--dark") ? .darkAqua : .aqua
        }

        #if FIXTURE_ONLY
            @MainActor
            static func configureAppearance() {
                NSApp.appearance = NSAppearance(named: appearance(for: CommandLine.arguments))
            }

            @MainActor
            static func place(_ window: NSWindow, at key: KeyPath<FixtureWindows, CGRect>) {
                guard !window.styleMask.contains(.fullScreen) else { return }
                let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
                guard let visible = screen?.visibleFrame else { return }
                let frame = FixtureWindows(visible: visible)[keyPath: key]
                window.setFrame(frame, display: false)
            }
        #endif
    }
#endif
