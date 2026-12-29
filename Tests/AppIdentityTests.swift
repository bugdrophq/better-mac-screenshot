import Foundation
import Testing

@testable import BetterMacScreenshot

@Test("The development app cannot open the distribution app's sandbox")
func developmentIdentity() {
    #if DEBUG
        #expect(Bundle.main.bundleIdentifier == "dev.bugdrop.BetterMacScreenshot.Dev")
        #expect(AppIdentity.productName == "Better Screenshot")
        #expect(Bundle.main.bundleURL.lastPathComponent == "Better Screenshot.app")
        #expect(Bundle.main.executableURL?.lastPathComponent == "Better Screenshot")
        #expect(AppIdentity.name == "Better Screenshot Dev")
        #expect(Bundle.main.url(forResource: "BugDrop", withExtension: "icns") != nil)
    #endif
}

@Test("The app ships the software license and separate branding policy")
func bundledNotices() throws {
    let license = try #require(Bundle.main.url(forResource: "LICENSE", withExtension: nil))
    let branding = try #require(Bundle.main.url(forResource: "BRANDING", withExtension: "md"))
    #expect(try String(contentsOf: license, encoding: .utf8).hasPrefix("MIT License"))
    #expect(try String(contentsOf: branding, encoding: .utf8).contains("Better Screenshot branding"))
}

@Test("The public product name does not move the inbox or QA fixtures")
func persistentLocations() {
    let id = UUID()
    #expect(InboxStore.defaultDirectory == URL.applicationSupportDirectory.appending(path: "BetterMacScreenshot"))
    #expect(FixtureSession.directory(for: id).lastPathComponent == "ScreenshotTests-\(id.uuidString)")
}

@MainActor
@Test("A pre-rename preferences domain restores shortcuts, export style, thumbnail and setup")
func existingPreferences() throws {
    let domain = "RenameTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    // Seed the stored keys and payloads independently of the current writers.
    defaults.set(Data(#"{"key":1,"flags":4608,"label":"S"}"#.utf8), forKey: "captureShortcut")
    defaults.set(true, forKey: "captureShortcutIsCustom")
    defaults.set(true, forKey: "shelfShortcutDisabled")
    defaults.set(false, forKey: "showThumbnailAfterSave")
    defaults.set("Clean Image", forKey: "commentExportStyle")
    defaults.set("started", forKey: "welcome.v1.progress")
    defaults.set(["capture"], forKey: "welcome.v1.learned")

    #expect(ShortcutPreferences(action: .capture, defaults: defaults).chord.display == "⌃⇧S")
    #expect(ShortcutPreferences(action: .shelf, defaults: defaults).disabled)
    #expect(!ShelfSettings(defaults: defaults).enabled)
    #expect(FeedbackPreferences(defaults: defaults).style == .clean)
    let welcome = WelcomeState(preferences: defaults)
    welcome.loaded(existingLibrary: true)
    #expect(!welcome.showing && !welcome.offers(.capture) && welcome.offers(.pin))
}

@Test("Help links open only the public product pages and handle a missing browser")
func publicHelpLinks() {
    for page in [HelpPage.privacy, HelpPage.support] {
        let path = page == .privacy ? "privacy" : "support"
        let address = "https://better-screenshot.bugdrop.dev/\(path)/"
        var requests = [String]()
        for accepted in [true, false] {
            let opened = page.open { url in
                requests.append(url.absoluteString)
                return accepted
            }
            #expect(opened == accepted)
        }
        #expect(requests == [address, address])
    }
}

@Test("The app bundles its privacy manifest and declares only app preferences and file timestamps")
func bundledPrivacyManifest() throws {
    let path = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    let raw = try PropertyListSerialization.propertyList(from: Data(contentsOf: path), format: nil)
    let manifest = try #require(raw as? [String: Any])
    #expect(manifest["NSPrivacyTracking"] as? Bool == false)
    #expect((manifest["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
    let categories = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
    let expected = ["UserDefaults": ["CA92.1"], "FileTimestamp": ["C617.1"]]
    #expect(categories.count == expected.count)
    for (name, reasons) in expected {
        let category = "NSPrivacyAccessedAPICategory" + name
        let entry = try #require(categories.first { $0["NSPrivacyAccessedAPIType"] as? String == category })
        #expect(entry["NSPrivacyAccessedAPITypeReasons"] as? [String] == reasons)
    }
}
