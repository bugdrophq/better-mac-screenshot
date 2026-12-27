import Foundation
import ImageIO
import PDFKit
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
        try await files.finish(copy, accepted: false)
        #expect(!FileManager.default.fileExists(atPath: copy.path))
        try await files.finish(url, accepted: true)
        let shot = try await model.store.open(item.id)
        let rendered = try await PNGRenderer().render(shot, request: .marksOnly)
        #expect(try Data(contentsOf: url) == rendered.data)
        #expect(url.pathExtension == "png")
        _ = try await model.store.save(shot, editing: true, reportID: nil)
        await #expect(throws: InboxError.self) { try await model.store.dragPNG(item, files: files) }
        #expect(try Data(contentsOf: url) == rendered.data)
        let next = TransferFiles(parent: directory)
        try await next.resumeCleanup(now: .now.addingTimeInterval(700))
        #expect(!FileManager.default.fileExists(atPath: url.path))
        _ = try await model.store.open(item.id)
    }

    @Test("Transfer failures cannot overwrite unrelated files")
    func failedTransfer() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = TransferFiles(parent: directory)
        await #expect(throws: CocoaError.self) {
            try await files.stage(Data(), filename: "../test.png", ticket: files.ticket([]))
        }
        try Data([1]).write(to: directory)
        await #expect(throws: CocoaError.self) {
            try await files.stage(Data(), filename: "test.png", ticket: files.ticket([]))
        }
        try await files.finish(directory, accepted: false)
        #expect(try Data(contentsOf: directory) == Data([1]))
    }
}

extension ReportReviewTests {
    @Test("A prepared PNG shares just the image, with no reusable library identifier or comment metadata")
    func privateAttachment() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let item = try #require(model.snapshot.captures.first)
        let files = TransferFiles(parent: directory)
        let first = try await model.store.dragPNG(item, files: files)
        let second = try await model.store.dragPNG(item, files: files)
        #expect(first.lastPathComponent != second.lastPathComponent)
        let parent = first.deletingLastPathComponent()
        let contents = try FileManager.default.contentsOfDirectory(atPath: parent.path)
        #expect(contents == [first.lastPathComponent])
        let attributes = try FileManager.default.attributesOfItem(atPath: parent.path)
        #expect(attributes[.posixPermissions] as? Int == 0o700)
        let file = try FileManager.default.attributesOfItem(atPath: first.path)
        #expect(file[.posixPermissions] as? Int == 0o600)
        let data = try Data(contentsOf: first)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        #expect(CGImageSourceGetCount(source) == 1)
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
        // Check the serialized chunks as well as the image properties exposed by ImageIO.
        try verifyChunks(data)
        for key in [kCGImagePropertyGPSDictionary, kCGImagePropertyIPTCDictionary] {
            #expect(properties[key as String] == nil)
        }
        let png = properties[kCGImagePropertyPNGDictionary as String] as? [String: Any]
        #expect(png?[kCGImagePropertyPNGComment as String] == nil)
    }

    private func verifyChunks(_ data: Data) throws {
        var offset = 8
        while offset + 12 <= data.count {
            let length = data[offset..<(offset + 4)].reduce(0) { ($0 << 8) | Int($1) }
            let type = try #require(String(data: data[(offset + 4)..<(offset + 8)], encoding: .ascii))
            #expect(!["eXIf", "iTXt", "tEXt", "zTXt", "tIME"].contains(type))
            offset += length + 12
            if type == "IEND" {
                #expect(offset == data.count)
                return
            }
        }
        Issue.record("Missing PNG terminator")
    }

    @Test("An accepted PDF outlives a linked deletion, but a new drag requires fresh review")
    func delayedReport() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try await sample()
        let review = try #require(model.review)
        let pdf = try await PDFRenderer().render(review)
        let files = TransferFiles(parent: directory)
        let url = try await pdf.stage(in: model.store, files: files)
        try await files.finish(url, accepted: true)
        _ = try await model.store.delete([review.pages[0].id])
        await #expect(throws: ReviewError.self) { try await pdf.stage(in: model.store, files: files) }
        let restarted = TransferFiles(parent: directory)
        try await restarted.resumeCleanup(now: .now.addingTimeInterval(540))
        let data = try Data(contentsOf: url)
        #expect(data == pdf.data)
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount == 2)
        #expect(document.string?.contains("Excluded") == false)
        try await restarted.resumeCleanup(now: .now.addingTimeInterval(660))
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}
