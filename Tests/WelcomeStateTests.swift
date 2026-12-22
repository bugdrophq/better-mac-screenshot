import Foundation
import Testing

@testable import BetterMacScreenshot

@MainActor
struct WelcomeStateTests {
    let id = UUID().uuidString
    var directory: URL { URL.temporaryDirectory.appending(path: id) }

    func defaults() throws -> UserDefaults { try #require(UserDefaults(suiteName: id)) }

    func clean() {
        UserDefaults.standard.removePersistentDomain(forName: id)
        try? FileManager.default.removeItem(at: directory)
    }

    @Test(
        "An interrupted welcome survives default shortcut writes and a completed welcome stays dismissed",
        arguments: [true, false])
    func firstRun(skip: Bool) throws {
        defer { clean() }
        let preferences = try defaults()
        let first = WelcomeState(preferences: preferences)
        #expect(first.blocksCommands && !first.showing)
        ShortcutPreferences(action: .capture, defaults: preferences).save(.standard)
        let resumed = WelcomeState(preferences: preferences)
        resumed.loaded(existingLibrary: false)
        #expect(resumed.showing)
        resumed.finish(skipping: skip)
        #expect(!resumed.blocksCommands)
        resumed.replay()
        #expect(resumed.showing)
        let next = WelcomeState(preferences: preferences)
        next.loaded(existingLibrary: false)
        #expect(!next.showing)
    }

    @Test(
        "Earlier preferences bypass first run even with an empty library",
        arguments: ["playground.shortcutDisabled", "shelfShortcut", "showThumbnailAfterSave"])
    func upgrade(key: String) throws {
        defer { clean() }
        let preferences = try defaults()
        preferences.set(false, forKey: key)
        let welcome = WelcomeState(preferences: preferences)
        welcome.loaded(existingLibrary: false)
        #expect(!welcome.showing && !welcome.blocksCommands)
    }

    @Test("Draft-only and emptied databases bypass setup", arguments: [true, false])
    func earlierStore(empty: Bool) async throws {
        defer { clean() }
        let store = InboxStore(directory: directory)
        let (snapshot, _) = try await store.startReport("Already here", selection: [])
        if empty {
            let draft = try #require(snapshot.reports.first)
            _ = try await store.deleteReport(draft)
        }
        let model = InboxModel(store: InboxStore(directory: directory))
        model.welcome = try WelcomeState(preferences: defaults())
        await model.load()
        #expect(model.loaded && model.canReplayWelcome)
        #expect(model.snapshot.reports.isEmpty == empty)
        model.sharing = true
        model.replayWelcome()
        #expect(model.welcome?.showing == false)
        model.sharing = false
        model.replayWelcome()
        #expect(model.welcome?.showing == true && model.preventsCapture)
    }

    @Test("Failed loading precedes setup and retry never creates an empty store")
    func loadFailure() async throws {
        defer { clean() }
        let model = InboxModel(store: InboxStore(directory: directory))
        model.welcome = try WelcomeState(preferences: defaults())
        #expect(model.preventsCapture && !model.canReplayWelcome)
        try Data([1]).write(to: directory)
        await model.load()
        #expect(model.loadFailed && model.welcome?.showing == false)
        try FileManager.default.removeItem(at: directory)
        model.problem = nil
        await model.load()
        #expect(model.loaded && model.welcome?.showing == true && model.preventsCapture)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }
}

extension WelcomeStateTests {
    @Test("An empty directory is not an existing inbox, even across interrupted launches")
    func emptyDirectory() async throws {
        defer { clean() }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for _ in 0..<2 {
            let model = InboxModel(store: InboxStore(directory: directory))
            model.welcome = try WelcomeState(preferences: defaults())
            await model.load()
            #expect(model.welcome?.showing == true)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }
}
