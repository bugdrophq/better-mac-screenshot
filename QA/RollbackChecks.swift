import CoreGraphics
import Foundation
import SwiftData

/// Exercise the same SwiftData schema and image decoder used by the installed app.
enum RollbackChecks {
    static func run(_ scratch: URL) throws {
        let before = scratch.appending(path: "before")
        let after = scratch.appending(path: "after")
        try seed(before)
        let files = FileManager.default
        try files.copyItem(at: before, to: after)
        let original = try Rollback(before, scratch: scratch)
        try preferences(after, reordered: true)
        try original.compare(Rollback(after, scratch: scratch))
        try preferences(after, reordered: true, thumbnail: false)
        try reject(.preferences, original, after, scratch)
        try preferences(after, reordered: false)
        try withContext(after) { context in
            let reports = try context.fetch(FetchDescriptor<StoredReport>())
            reports.first?.members.reverse()
        }
        try reject(.reports, original, after, scratch)
        try withContext(after) { context in
            let shots = try context.fetch(FetchDescriptor<StoredCapture>())
            guard let first = shots.first(where: { $0.pinCount == 1 }) else { throw ComparisonError.library }
            var edited = try first.open(thumbnail: false)
            guard !edited.pins.isEmpty else { throw ComparisonError.library }
            edited.pins[0].note = "Changed"
            first.content?.annotations = try CaptureContent.encode(edited)
        }
        try reject(.captures, original, after, scratch)
        let copy = scratch.appending(path: "image-change")
        try files.copyItem(at: before, to: copy)
        try withContext(copy) { context in
            let shots = try context.fetch(FetchDescriptor<StoredCapture>())
            guard let first = shots.first,
                let canvas = CGContext(
                    data: nil, width: 24, height: 24, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { throw ComparisonError.library }
            canvas.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            canvas.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
            guard let image = canvas.makeImage() else { throw ComparisonError.library }
            first.content?.png = try CaptureContent(image: image, shot: Shot()).png
        }
        try reject(.captures, original, copy, scratch)
        try files.createSymbolicLink(at: after.appending(path: "BetterMacScreenshot/link"), withDestinationURL: before)
        try reject(.snapshot, original, after, scratch)
        try original.compare(Rollback(before, scratch: scratch))
        print(
            "Matched synthetic copies. Rejected settings drift, reordered report, edited pin, replaced image and symlink."
        )
    }

    static func reject(_ expected: ComparisonError, _ original: Rollback, _ after: URL, _ scratch: URL) throws {
        do {
            try original.compare(Rollback(after, scratch: scratch))
        } catch let error as ComparisonError where error == expected {
            return
        }
        throw ComparisonError.library
    }

    static func preferences(_ folder: URL, reordered: Bool, thumbnail: Bool = true) throws {
        let chord = reordered ? #"{"label":"T","flags":4608,"key":17}"# : #"{"key":17,"flags":4608,"label":"T"}"#
        let plist: [String: Any] = ["captureShortcut": Data(chord.utf8), "showThumbnailAfterSave": thumbnail]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        try data.write(to: folder.appending(path: "Preferences.plist"))
    }

    static func withContext(_ folder: URL, _ mutate: (ModelContext) throws -> Void) throws {
        try autoreleasepool {
            let schema = Schema([StoredCapture.self, CaptureContent.self, StoredReport.self])
            let config = ModelConfiguration(
                "Inbox", schema: schema, url: folder.appending(path: "BetterMacScreenshot/Inbox.store"),
                cloudKitDatabase: .none)
            let context = try ModelContext(ModelContainer(for: schema, configurations: [config]))
            try mutate(context)
            try context.save()
        }
    }

    static func seed(_ folder: URL) throws {
        try FileManager.default.createDirectory(
            at: folder.appending(path: "BetterMacScreenshot"), withIntermediateDirectories: true)
        try preferences(folder, reordered: false)
        try withContext(folder) { context in
            guard
                let canvas = CGContext(
                    data: nil, width: 24, height: 24, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                let image = canvas.makeImage()
            else { throw ComparisonError.library }
            var first = Shot.live(image, region: false)
            first.pins = [.init(position: .zero, note: "Synthetic pin")]
            first.marks = [.init(tool: .arrow, points: [.zero, CGPoint(x: 10, y: 12)])]
            let second = Shot.live(image, region: true)
            try context.insert(StoredCapture(first))
            try context.insert(StoredCapture(second))
            context.insert(StoredReport(title: "Synthetic report", members: [first.id, second.id]))
        }
    }
}
