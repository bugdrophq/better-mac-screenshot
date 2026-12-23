import Foundation

enum AppIdentity {
    static let productName = "Better Screenshot"
    static let byline = "by BugDrop"
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? productName
}
