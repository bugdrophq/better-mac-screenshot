import AppKit

/// A Debug-only launch option for isolated hands-on tests. Only a UUID is accepted, never a storage path.
enum FixtureSession {
    private static let option = "--fixture-inbox"

    static var recordingDemo: Bool {
        #if DEBUG && FIXTURE_ONLY
            id != nil && CommandLine.arguments.contains("--recording-demo")
        #else
            false
        #endif
    }

    #if DEBUG
        static func identifier(in arguments: [String], required: Bool = false) throws -> UUID? {
            if arguments.contains("--recording-demo") {
                let allowed = ["--fixture-inbox", "--recording-demo", "--dark"]
                guard required, arguments.filter({ $0 == "--recording-demo" }).count == 1,
                    arguments.dropFirst().filter({ $0.hasPrefix("--") }).allSatisfy(allowed.contains)
                else { throw CocoaError(.fileReadInvalidFileName) }
            }
            let options = arguments.indices.filter { arguments[$0].hasPrefix(option) }
            guard let index = options.first else {
                let sessionFlags = ["--clear-fixture", "--sample-editor", "--sample-capture"]
                if required || arguments.contains(where: sessionFlags.contains) {
                    throw CocoaError(.fileReadInvalidFileName)
                }
                return nil
            }
            guard options.count == 1, arguments[index] == option, arguments.indices.contains(index + 1),
                let id = UUID(uuidString: arguments[index + 1])
            else { throw CocoaError(.fileReadInvalidFileName) }
            return id
        }
    #endif

    static let id: UUID? = {
        #if DEBUG
            do {
                #if FIXTURE_ONLY
                    guard Bundle.main.bundleIdentifier == "dev.bugdrop.BetterMacScreenshot.QA" else {
                        exit(EXIT_FAILURE)
                    }
                    return try identifier(in: ProcessInfo.processInfo.arguments, required: true)
                #else
                    return try identifier(in: ProcessInfo.processInfo.arguments)
                #endif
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
            guard let id else { return nil }
            return UserDefaults(suiteName: name(for: id))
        #else
            return id == nil ? .standard : nil
        #endif
    }

    static func name(for id: UUID) -> String { "ScreenshotTests-\(id.uuidString)" }

    #if DEBUG
        @MainActor
        static func clear(_ id: UUID) throws {
            let url = directory(for: id)
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
            // Only the named test domain and board are owned by this session.
            UserDefaults.standard.removePersistentDomain(forName: name(for: id))
            NSPasteboard(name: .init(name(for: id))).releaseGlobally()
        }
    #endif

    static func directory(for id: UUID) -> URL {
        URL.temporaryDirectory.appending(path: name(for: id), directoryHint: .isDirectory)
    }

    @MainActor
    static var pasteboard: NSPasteboard {
        if let id { return NSPasteboard(name: .init(name(for: id))) }
        return .general
    }
}
