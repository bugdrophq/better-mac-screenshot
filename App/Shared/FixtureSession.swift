import AppKit

/// A Debug-only launch option for isolated hands-on tests. Only a UUID is accepted, never a storage path.
enum FixtureSession {
    private static let option = "--fixture-inbox"

    #if DEBUG
        static func identifier(in arguments: [String]) throws -> UUID? {
            let options = arguments.indices.filter { arguments[$0].hasPrefix(option) }
            guard let index = options.first else { return nil }
            guard options.count == 1, arguments[index] == option, arguments.indices.contains(index + 1),
                let id = UUID(uuidString: arguments[index + 1])
            else { throw CocoaError(.fileReadInvalidFileName) }
            return id
        }
    #endif

    static let id: UUID? = {
        #if DEBUG
            do {
                let fixture = try identifier(in: ProcessInfo.processInfo.arguments)
                #if FIXTURE_ONLY
                    guard fixture != nil else { exit(EXIT_FAILURE) }
                #endif
                return fixture
            } catch {
                exit(EXIT_FAILURE)
            }
        #else
            if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix(option) }) { exit(EXIT_FAILURE) }
            return nil
        #endif
    }()

    @MainActor
    static var preferences: UserDefaults? {
        #if DEBUG && FIXTURE_ONLY
            // This configuration runs in the dedicated synthetic app sandbox.
            if Bundle.main.bundleIdentifier == "dev.bugdrop.M5Synthetic" { return .standard }
        #endif
        return id == nil ? .standard : nil
    }

    static func directory(for id: UUID) -> URL {
        URL.temporaryDirectory.appending(path: "ScreenshotTests-\(id.uuidString)", directoryHint: .isDirectory)
    }

    @MainActor
    static var pasteboard: NSPasteboard {
        if let id { return NSPasteboard(name: .init("ScreenshotTests-\(id.uuidString)")) }
        return .general
    }
}
