import Foundation
import Testing

@testable import BetterMacScreenshot

extension WelcomeStateTests {
    @Test("Skipped setup and existing users stay quiet even after replay", arguments: [true, false])
    func quiet(existing: Bool) throws {
        defer { clean() }
        let state = try WelcomeState(preferences: defaults())
        state.loaded(existingLibrary: existing)
        if !existing { state.finish(skipping: true) }
        state.replay()
        state.finish(skipping: false)
        #expect(!state.offers(.pin) && !state.offers(.shelf) && !state.offers(.capture))
    }

    @Test("Guidance respects the selected tool and independent dismissals survive relaunch")
    func guidance() async throws {
        defer { clean() }
        let welcome = try WelcomeState(preferences: defaults())
        let inbox = InboxModel(store: InboxStore(directory: directory))
        inbox.welcome = welcome
        await inbox.load()
        #expect(!welcome.offers(.pin))
        welcome.finish(skipping: false)
        #expect(welcome.offers(.capture) && welcome.offers(.shelf))
        #expect(!inbox.showPinHint)
        inbox.edit(Shot())
        #expect(inbox.showPinHint)
        inbox.tool = .draw
        #expect(!inbox.showPinHint)
        inbox.tool = .pin
        welcome.dismiss(.pin)
        #expect(!inbox.showPinHint)
        let next = try WelcomeState(preferences: defaults())
        next.loaded(existingLibrary: false)
        #expect(!next.offers(.pin) && next.offers(.shelf))
        next.dismiss(.shelf)
        let last = try WelcomeState(preferences: defaults())
        last.loaded(existingLibrary: false)
        #expect(!last.offers(.shelf) && last.offers(.capture))
    }

    @Test("A failed save keeps the first capture hint eligible until retry succeeds")
    func saveHint() async throws {
        defer { clean() }
        let state = try WelcomeState(preferences: defaults())
        let model = InboxModel(store: InboxStore(directory: directory))
        model.welcome = state
        await model.load()
        state.finish(skipping: false)
        let sample = PracticeSession()
        sample.begin()
        model.edit(sample.editor.draft)
        try Data([0]).write(to: directory)
        await model.save()
        #expect(model.problem != nil && state.offers(.capture) && state.offers(.pin))
        try FileManager.default.removeItem(at: directory)
        model.problem = nil
        await model.save()
        #expect(model.snapshot.captures.count == 1 && !state.offers(.capture) && !state.offers(.pin))
        #expect(state.offers(.shelf))
        let item = try #require(model.snapshot.captures.first)
        await model.open(item.id)
        #expect(!model.showPinHint)
    }
}

extension WelcomeStateTests {
    @Test("Skip during replay turns off remaining first-run guidance permanently")
    func skipReplay() throws {
        defer { clean() }
        let state = try WelcomeState(preferences: defaults())
        state.loaded(existingLibrary: false)
        state.finish(skipping: false)
        #expect(state.offers(.shelf))
        state.replay()
        state.finish(skipping: true)
        #expect(!state.offers(.capture) && !state.offers(.pin) && !state.offers(.shelf))
        let reopened = try WelcomeState(preferences: defaults())
        reopened.loaded(existingLibrary: false)
        #expect(!reopened.offers(.shelf))
    }
}
