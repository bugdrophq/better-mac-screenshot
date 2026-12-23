import Foundation

enum AppIdentity {
    static let productName = "BugDrop"
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? productName
}
