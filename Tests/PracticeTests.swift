import Foundation
import Testing

@testable import BetterMacScreenshot

extension WelcomeStateTests {
    @Test("Temporary sample uses real image coordinates without creating a personal library")
    func practice() async throws {
        defer { clean() }
        let inbox = InboxModel(store: InboxStore(directory: directory))
        let state = try WelcomeState(preferences: defaults())
        inbox.welcome = state
        await inbox.load()
        let sample = PracticeSession()
        state.practice = sample
        sample.begin()
        #expect(sample.editor.editing && !inbox.editing && inbox.preventsCapture)
        #expect(sample.editor.draft.image?.width == 1048 && sample.editor.draft.image?.height == 660)
        let editor = EditorSession(model: sample.editor)
        editor.addPin(at: CGPoint(x: 144, y: 250))
        let pin = try #require(editor.selection)
        editor.type("Is that monthly?", for: pin)
        editor.endNote()
        state.finish(skipping: true)
        #expect(state.showing && state.practice === sample)
        sample.save()
        let saved = try #require(sample.saved)
        #expect(saved.pins.first?.note == "Is that monthly?")
        sample.begin()
        #expect(sample.editor.draft.id == saved.id)
        sample.editor.draft.pins.removeAll()
        sample.discard()
        #expect(sample.saved?.pins == saved.pins)
        state.finish(skipping: false)
        #expect(!state.showing && state.practice == nil)
        #expect(!state.offers(.pin) && state.offers(.capture))
        #expect(!inbox.preventsCapture && inbox.snapshot.captures.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test("Welcome replay cannot attach a practice save to a collecting report")
    func activeReport() async throws {
        defer { clean() }
        let inbox = InboxModel(store: InboxStore(directory: directory))
        let state = try WelcomeState(preferences: defaults())
        inbox.welcome = state
        await inbox.load()
        state.finish(skipping: true)
        await inbox.startReport("Existing draft")
        let collecting = try #require(inbox.activeID)
        var notifications = 0
        inbox.didSaveCapture = { _ in notifications += 1 }
        inbox.replayWelcome()
        #expect(state.showing)
        let sample = PracticeSession()
        state.practice = sample
        sample.begin()
        sample.save()
        #expect(sample.saved != nil)
        state.finish(skipping: false)
        #expect(inbox.activeID == collecting && inbox.filterID == collecting)
        #expect(notifications == 0 && !inbox.shelf.showing)
        let reopened = try await InboxStore(directory: directory).load()
        #expect(reopened.captures.isEmpty && reopened.reports.count == 1)
        #expect(reopened.reports.first?.members.isEmpty == true)
    }
}
