import Foundation
import Testing

@testable import BetterMacScreenshot

@MainActor
struct WelcomeAccessTests {
    @Test("A denied request survives relaunch but the grant is always checked again")
    func denied() throws {
        let id = UUID().uuidString
        defer { UserDefaults.standard.removePersistentDomain(forName: id) }
        let preferences = try #require(UserDefaults(suiteName: id))
        var requests = 0
        var granted = false
        func session() -> ScreenAccess {
            let access = ScreenAccess(
                preflight: { granted },
                request: {
                    requests += 1
                    return true
                })
            access.rememberRequests(in: preferences)
            return access
        }
        let initial = session()
        #expect(!initial.refresh())
        #expect(requests == 0)
        #expect(!initial.requestAccess())
        let next = session()
        #expect(next.requested && !next.requestAccess())
        #expect(requests == 1)
        granted = true
        #expect(next.refresh())
        let reopened = session()
        #expect(!reopened.granted && reopened.refresh())
        granted = false
        #expect(!reopened.refresh() && !reopened.requestAccess())
        #expect(requests == 1)
        #expect(reopened.canRetry)
        reopened.retryRequest()
        reopened.retryRequest()
        #expect(requests == 2 && !reopened.canRetry)
    }

    @Test("A pre-existing grant skips requests")
    func granted() {
        let access = ScreenAccess(
            preflight: { true },
            request: {
                Issue.record("An existing grant must not prompt")
                return false
            })
        #expect(access.requestAccess())
        #expect(!access.requested && access.granted)
    }
}

#if DEBUG && !FIXTURE_ONLY
    extension WelcomeStateTests {
        @Test("Recovering permission never replays a blocked capture", arguments: [true, false])
        func explicitCaptureAfterRecovery(fromWelcome: Bool) async throws {
            defer { clean() }
            let preferences = try defaults()
            var requests = 0
            var granted = false
            var selections = 0
            let inbox = InboxModel(store: InboxStore(directory: directory))
            let welcome = WelcomeState(preferences: preferences)
            inbox.welcome = welcome
            let access = ScreenAccess(
                preflight: { granted },
                request: {
                    requests += 1
                    return false
                })
            inbox.live.access = access
            inbox.live.testSelection = { selections += 1 }
            access.rememberRequests(in: preferences)
            await inbox.load()
            try #require(welcome.showing)
            if !fromWelcome {
                welcome.finish(skipping: true)
                inbox.capture()
                #expect(inbox.showAccess && requests == 0)
            }
            #expect(!access.requestAccess())
            inbox.refreshAccessOnActivation()
            #expect(!access.granted && selections == 0)
            granted = true
            inbox.refreshAccessOnActivation()
            try #require(access.granted)
            if fromWelcome {
                inbox.capture()
                #expect(welcome.showing && selections == 0)
                welcome.finish(skipping: false)
            }
            inbox.refreshAccessOnActivation()
            #expect(!inbox.live.busy && !inbox.editing && selections == 0)
            #expect(inbox.snapshot.captures.isEmpty)
            inbox.capture()
            #expect(selections == 1 && requests == 1)
            #expect(!FileManager.default.fileExists(atPath: directory.path))
        }
    }
#endif
