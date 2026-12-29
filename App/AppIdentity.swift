import Foundation

enum AppIdentity {
    static let productName = "Better Screenshot"
    static let byline = "by BugDrop"
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? productName
}

enum HelpPage: String {
    case support, privacy

    var address: String { "https://better-screenshot.bugdrop.dev/\(rawValue)/" }

    func open(using launch: (URL) -> Bool) -> Bool {
        guard let url = URL(string: address) else { return false }
        return launch(url)
    }
}
