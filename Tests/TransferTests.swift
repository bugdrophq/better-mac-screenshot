import Foundation
import Testing

@testable import BetterMacScreenshot

extension ReportReviewTests {
    @Test("A drag exposes only a flattened PNG and keeps a separate copy for a delayed reader")
    func pngTransfer() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let item = try #require(model.snapshot.captures.first)
        let files = TransferFiles(parent: directory)
        let url = try await model.store.dragPNG(item, files: files)
        let copy = try await model.store.dragPNG(item, files: files)
        #expect(url != copy)
        await files.finish(copy, accepted: false)
        #expect(!FileManager.default.fileExists(atPath: copy.path))
        await files.finish(url, accepted: true)
        let shot = try await model.store.open(item.id)
        let rendered = try await PNGRenderer().render(shot, comments: false)
        #expect(try Data(contentsOf: url) == rendered.data)
        #expect(url.pathExtension == "png")
        _ = try await model.store.save(shot, editing: true, reportID: nil)
        await #expect(throws: InboxError.self) { try await model.store.dragPNG(item, files: files) }
        #expect(try Data(contentsOf: url) == rendered.data)
        let next = TransferFiles(parent: directory)
        await next.resumeCleanup(now: .now.addingTimeInterval(700))
        #expect(!FileManager.default.fileExists(atPath: url.path))
        _ = try await model.store.open(item.id)
    }

    @Test("Transfer failures cannot overwrite unrelated files")
    func failedTransfer() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = TransferFiles(parent: directory)
        await #expect(throws: CocoaError.self) { try await files.stage(Data(), filename: "../test.png") }
        try Data([1]).write(to: directory)
        await #expect(throws: CocoaError.self) { try await files.stage(Data(), filename: "test.png") }
        await files.finish(directory, accepted: false)
        #expect(try Data(contentsOf: directory) == Data([1]))
    }
}
