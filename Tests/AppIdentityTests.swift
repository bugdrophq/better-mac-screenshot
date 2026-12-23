import Foundation
import Testing

@testable import BetterMacScreenshot

@Test("The development app cannot open the distribution app's sandbox")
func developmentIdentity() {
    #if DEBUG
        #expect(Bundle.main.bundleIdentifier == "dev.bugdrop.BetterMacScreenshot.Dev")
        #expect(AppIdentity.productName == "Better Screenshot")
        #expect(AppIdentity.name == "Better Screenshot Dev")
        #expect(Bundle.main.url(forResource: "BugDrop", withExtension: "icns") != nil)
    #endif
}
