import SwiftUI

@MainActor
@Observable
final class FeedbackPreferences {
    static let shared = FeedbackPreferences(defaults: FixtureSession.preferences)
    private static let key = "commentExportStyle"
    private let defaults: UserDefaults?

    var style: FeedbackStyle {
        didSet { defaults?.set(style.rawValue, forKey: Self.key) }
    }

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        style = defaults?.string(forKey: Self.key).flatMap(FeedbackStyle.init(rawValue:)) ?? .card
    }
}
