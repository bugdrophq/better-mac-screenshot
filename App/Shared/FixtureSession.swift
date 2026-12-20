import AppKit

/// A Debug-only launch option for isolated hands-on tests. Only a UUID is accepted, never a storage path.
enum FixtureSession {
    #if DEBUG
        static func identifier(in arguments: [String]) throws -> UUID? {
            guard let index = arguments.firstIndex(of: "--fixture-inbox") else { return nil }
            guard arguments.lastIndex(of: "--fixture-inbox") == index, arguments.indices.contains(index + 1),
                let id = UUID(uuidString: arguments[index + 1])
            else { throw CocoaError(.fileReadInvalidFileName) }
            return id
        }
    #endif

    static let id: UUID? = {
        #if DEBUG
            do {
                return try identifier(in: ProcessInfo.processInfo.arguments)
            } catch {
                fatalError("Invalid fixture inbox identifier")
            }
        #else
            if ProcessInfo.processInfo.arguments.contains("--fixture-inbox") { exit(EXIT_FAILURE) }
            return nil
        #endif
    }()

    static func directory(for id: UUID) -> URL {
        URL.temporaryDirectory.appending(path: "ScreenshotTests-\(id.uuidString)", directoryHint: .isDirectory)
    }
}
