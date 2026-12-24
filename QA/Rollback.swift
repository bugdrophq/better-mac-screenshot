import CryptoKit
import Foundation
import SwiftData

enum ComparisonError: String, Error {
    case usage, snapshot, library, captures, reports, preferences
}

struct Rollback {
    let captures: [UUID: Capture]
    let reports: [UUID: Report]
    let preferences: [String: Data]

    struct Capture: Equatable {
        let date: Date
        let region: Bool
        let revision: UUID
        let image: SHA256.Digest
        let pins: [Shot.Pin]
        let marks: [Shot.Mark]
    }

    struct Report: Equatable {
        let date: Date
        let summary: ReportSummary
    }

    // Opening a store can replay its WAL or migrate it. Work only on a complete private copy.
    init(_ snapshot: URL, scratch: URL) throws {
        let files = FileManager.default
        let copy = scratch.appending(path: UUID().uuidString)
        let source = snapshot.appending(path: "BetterMacScreenshot")
        let settings = snapshot.appending(path: "Preferences.plist")
        try Self.validateTree(source)
        guard try settings.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
            (try settings.resourceValues(forKeys: [.isSymbolicLinkKey])).isSymbolicLink == false,
            files.fileExists(atPath: source.appending(path: "Inbox.store").path)
        else { throw ComparisonError.snapshot }
        try files.copyItem(at: source, to: copy)
        preferences = try Self.readPreferences(settings)
        let schema = Schema([StoredCapture.self, CaptureContent.self, StoredReport.self])
        let config = ModelConfiguration(
            "Inbox", schema: schema, url: copy.appending(path: "Inbox.store"), cloudKitDatabase: .none)
        let context = try ModelContext(ModelContainer(for: schema, configurations: [config]))
        var shots: [UUID: Capture] = [:]
        for row in try context.fetch(FetchDescriptor<StoredCapture>()) {
            let shot = try row.open(thumbnail: false)
            guard shots[row.id] == nil, let content = row.content, row.pinCount == shot.pins.count else {
                throw ComparisonError.library
            }
            shots[row.id] = Capture(
                date: row.capturedAt, region: row.region, revision: row.revision,
                image: SHA256.hash(data: content.png), pins: shot.pins, marks: shot.marks)
        }
        guard !shots.isEmpty, try context.fetchCount(FetchDescriptor<CaptureContent>()) == shots.count else {
            throw ComparisonError.library
        }
        captures = shots
        var records: [UUID: Report] = [:]
        for row in try context.fetch(FetchDescriptor<StoredReport>()) {
            guard records[row.id] == nil, Set(row.members).count == row.members.count,
                row.members.allSatisfy({ shots[$0] != nil })
            else { throw ComparisonError.library }
            records[row.id] = Report(date: row.createdAt, summary: row.summary)
        }
        guard records.values.contains(where: { $0.summary.members.count >= 2 }) else { throw ComparisonError.reports }
        reports = records
    }

    func compare(_ other: Self) throws {
        guard captures == other.captures else { throw ComparisonError.captures }
        guard reports == other.reports else { throw ComparisonError.reports }
        guard preferences == other.preferences else { throw ComparisonError.preferences }
    }

    private static func validateTree(_ url: URL) throws {
        let properties = try url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey])
        guard properties.isSymbolicLink == false else { throw ComparisonError.snapshot }
        if properties.isDirectory == true {
            for child in try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
                try validateTree(child)
            }
        } else if properties.isRegularFile != true {
            throw ComparisonError.snapshot
        }
    }

    private static func readPreferences(_ url: URL) throws -> [String: Data] {
        let data = try Data(contentsOf: url)
        guard let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw ComparisonError.preferences
        }
        var values: [String: Data] = [:]
        let keys = [
            "captureShortcutIsCustom", "playground.shortcutDisabled", "shelfShortcutDisabled",
            "showThumbnailAfterSave", "commentExportStyle", "screenCaptureRequested.v1",
            "welcome.v1.learned", "welcome.v1.progress",
        ]
        for key in keys {
            if let value = plist[key] {
                values[key] = try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        for key in ["captureShortcut", "playground.captureShortcut", "shelfShortcut"] where plist[key] != nil {
            guard let raw = plist[key] as? Data else { throw ComparisonError.preferences }
            values[key] = try encoder.encode(JSONDecoder().decode(CaptureChord.self, from: raw))
        }
        guard !values.isEmpty else { throw ComparisonError.preferences }
        return values
    }
}

@main
enum RollbackCommand {
    static func main() {
        do {
            let args = Array(CommandLine.arguments.dropFirst())
            let files = FileManager.default
            let scratch = files.temporaryDirectory.appending(path: UUID().uuidString)
            try files.createDirectory(
                at: scratch, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? files.removeItem(at: scratch) }
            if args == ["--self-test"] {
                try RollbackChecks.run(scratch)
                return
            }
            guard args.count == 2 else { throw ComparisonError.usage }
            let urls = args.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().standardizedFileURL }
            let stores = urls.map { $0.appending(path: "BetterMacScreenshot/Inbox.store") }
            let identifiers = try stores.map {
                try $0.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
            }
            guard let left = identifiers[0], let right = identifiers[1], !left.isEqual(right) else {
                throw ComparisonError.snapshot
            }
            let before = try Rollback(urls[0], scratch: scratch)
            try before.compare(Rollback(urls[1], scratch: scratch))
            print(
                "Matched \(before.captures.count) captures, \(before.reports.count) reports and \(before.preferences.count) settings."
            )
        } catch {
            let category = (error as? ComparisonError)?.rawValue ?? "unreadable data"
            print("Rollback comparison failed (\(category)). Use two closed synthetic snapshots.")
            exit(EXIT_FAILURE)
        }
    }
}
