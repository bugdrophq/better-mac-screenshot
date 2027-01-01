import SwiftUI

/// Keep one window available even after the user closes it or returns to the reviewed app.
@MainActor
final class InboxApplication: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model: InboxModel = {
        if let id = FixtureSession.id {
            #if DEBUG && FIXTURE_ONLY
                let others = NSRunningApplication.runningApplications(
                    withBundleIdentifier: "dev.bugdrop.BetterMacScreenshot.QA")
                guard !others.contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier })
                else { exit(EXIT_FAILURE) }
                if CommandLine.arguments.contains("--clear-fixture") {
                    do {
                        try FixtureSession.clear(id)
                        exit(EXIT_SUCCESS)
                    } catch {
                        exit(EXIT_FAILURE)
                    }
                }
            #endif
            let fixture = InboxModel(store: InboxStore(directory: FixtureSession.directory(for: id)))
            #if DEBUG
                EditorFixture.open(in: fixture)
            #endif
            return fixture
        }
        return InboxModel()
    }()
    private var session: LibraryLock?
    private var window: NSWindow?
    private var localKeys: Any?

    private func claimSession() -> Bool {
        // Only one UI process may own the temporary attachments for this library.
        // A second launch must never recover an active drag as an abandoned one.
        do {
            session = try LibraryLock(model.store.directory.appending(path: ".ui-session"))
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Can’t open another inbox. Check for an existing window or a storage error."
            alert.runModal()
            NSApp.terminate(nil)
            return false
        }
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
            ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == nil
        else { return }
        guard claimSession() else { return }
        let onboarding = FixtureSession.id == nil || CommandLine.arguments.contains("--welcome")
        if onboarding, let defaults = FixtureSession.preferences, !model.editing {
            model.welcome = WelcomeState(preferences: defaults)
            model.live.access.rememberRequests(in: defaults)
        }
        Task {
            do { try await TransferFiles.shared.resumeCleanup() } catch {
                model.problem = "Temporary attachments couldn’t be cleaned up. Check available disk access."
            }
        }
        NSApp.setActivationPolicy(.regular)
        #if FIXTURE_ONLY
            FixtureWindows.configureAppearance()
        #endif
        let host = NSHostingView(rootView: InboxView(model: model))
        host.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 660),
            styleMask: [.titled, .resizable, .closable, .miniaturizable],
            backing: .buffered, defer: false
        )
        window.title = FixtureSession.id == nil ? AppIdentity.name : "Test Inbox · Synthetic only"
        window.contentView = host
        window.contentMinSize = NSSize(width: 760, height: 510)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.delegate = self
        #if !FIXTURE_ONLY
            window.center()
        #endif
        if FixtureSession.id == nil { window.setFrameAutosaveName("Screenshot Inbox") }
        self.window = window
        model.shelf.host = window
        model.didSaveCapture = { [weak self] in self?.model.shelf.saved($0) }
        model.shelf.reveal = { [weak self] in self?.show() }
        #if DEBUG && FIXTURE_ONLY
            if let demo = RecordingDemo.current {
                localKeys = demo.monitor(model, window: window)
                show()
                return
            }
        #endif
        installShortcuts(window)
        show()
    }

    private func installShortcuts(_ window: NSWindow) {
        let shortcut = GlobalShortcut.shared
        shortcut.host = window
        shortcut.studio = model
        shortcut.start()
        GlobalShortcut.shelf.toggleShelf = { [weak self] in self?.model.shelf.toggle() }
        GlobalShortcut.shelf.start()
        installInboxKeys()
    }

    // A held Return can outlive the report title sheet and activate Edit on the newly selected row.
    static func repeatsEdit(_ event: NSEvent) -> Bool {
        event.isARepeat && event.keyCode == 36
            && event.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift])
    }

    private func installInboxKeys() {
        localKeys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === window, window?.attachedSheet == nil,
                !GlobalShortcut.shared.recording, !GlobalShortcut.shelf.recording,
                !model.sharing, !model.preventsCapture, !model.live.busy
            else { return event }
            if Self.repeatsEdit(event), model.selection.count == 1, !(window?.firstResponder is NSTextView) {
                return nil
            }
            if model.shelf.showing && event.keyCode == 53 {
                model.shelf.hide()
                return nil
            }
            // Carbon normally consumes the shelf shortcut. Also handle direct key events.
            let shortcut = GlobalShortcut.shelf
            guard shortcut.active,
                let chord = CaptureChord.recorded(
                    key: event.keyCode, modifiers: event.modifierFlags,
                    characters: event.characters(byApplyingModifiers: [])),
                chord.matches(shortcut.chord)
            else { return event }
            if !event.isARepeat { model.shelf.toggle() }
            return nil
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        session?.release()
        session = nil
        if let localKeys { NSEvent.removeMonitor(localKeys) }
    }

    func show() {
        guard let window, !model.live.busy else { return }
        #if FIXTURE_ONLY
            if !window.isVisible || window.isMiniaturized || NSApp.isHidden {
                FixtureWindows.place(window, at: \.inbox)
            }
        #endif
        if NSApp.isHidden { NSApp.unhide(nil) }
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func showWelcome() {
        guard model.canReplayWelcome else { return }
        model.replayWelcome()
        show()
    }

    func capture() {
        guard let window, window.attachedSheet == nil else { return }
        #if DEBUG && FIXTURE_ONLY
            if FixtureSession.recordingDemo {
                show()
                model.capture()
                return
            }
        #endif
        model.live.triggerShortcut(model, host: window)
    }

    func startReport() {
        guard !model.preventsCapture, !model.live.busy else { return }
        show()
        model.selection.removeAll()
        model.showReport = true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        #if DEBUG && FIXTURE_ONLY
            if RecordingDemo.current?.running == true { return false }
        #endif
        guard !model.working, !model.sharing else { return false }
        if let practice = model.welcome?.practice, practice.editor.editing {
            practice.confirmDiscard = true
        } else if model.editing {
            model.confirmDiscard = true
        } else {
            sender.orderOut(nil)
        }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        #if DEBUG && FIXTURE_ONLY
            if let demo = RecordingDemo.current, demo.running, demo.phase != .finished { return .terminateCancel }
        #endif
        guard !model.working, !model.sharing || DragCompletion.quitting else { return .terminateCancel }
        guard model.editing || model.welcome?.practice?.editor.editing == true else { return .terminateNow }
        show()
        let alert = NSAlert()
        alert.messageText = "Discard unsaved changes and quit?"
        if let message = model.discardMessage {
            alert.informativeText = message
        }
        alert.addButton(withTitle: "Keep Editing")
        alert.addButton(withTitle: "Discard and Quit").hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
}
