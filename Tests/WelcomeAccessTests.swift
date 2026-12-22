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
