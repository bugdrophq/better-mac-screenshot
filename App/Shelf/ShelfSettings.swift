import SwiftUI

@Observable
@MainActor
final class ShelfSettings {
    static let shared = ShelfSettings(defaults: FixtureSession.preferences)
    private let defaults: UserDefaults?
    private static let key = "showThumbnailAfterSave"
    var enabled: Bool {
        didSet { defaults?.set(enabled, forKey: Self.key) }
    }

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        enabled = defaults?.object(forKey: Self.key) as? Bool ?? true
    }
}

struct ThumbnailSetting: View {
    @Bindable var settings = ShelfSettings.shared

    var body: some View {
        Toggle("Show thumbnail after saving", isOn: $settings.enabled)
            .toggleStyle(.switch)
    }
}
