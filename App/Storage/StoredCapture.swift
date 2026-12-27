import Foundation
import ImageIO
import SwiftData
import UniformTypeIdentifiers

struct CaptureSummary: Identifiable, Sendable {
    let id: UUID
    let date: Date
    let region: Bool
    let width: Int
    let height: Int
    let pinCount: Int
    let revision: UUID
}

@Model
final class StoredCapture {
    @Attribute(.unique) var id: UUID
    var capturedAt: Date
    var region: Bool
    var width: Int
    var height: Int
    var revision: UUID
    var pinCount: Int
    @Relationship(deleteRule: .cascade) var content: CaptureContent?

    var summary: CaptureSummary {
        CaptureSummary(
            id: id, date: capturedAt, region: region, width: width, height: height,
            pinCount: pinCount, revision: revision
        )
    }

    init(_ shot: Shot, verifiedPNG: Data? = nil) throws {
        guard let image = shot.image, shot.masks.isEmpty, !shot.redactionInterrupted else { throw InboxError.image }
        id = shot.id
        capturedAt = shot.capturedAt
        region = shot.desktopRegion
        width = image.width
        height = image.height
        revision = UUID()
        pinCount = shot.pins.count
        content = try CaptureContent(image: image, shot: shot, verifiedPNG: verifiedPNG)
    }

    func update(_ shot: Shot) throws {
        guard let content else { throw InboxError.image }
        content.annotations = try CaptureContent.encode(shot)
        pinCount = shot.pins.count
        revision = UUID()
    }

    func open(thumbnail: Bool) throws -> Shot {
        guard let content else { throw InboxError.image }
        let image = try content.image(thumbnail: thumbnail)
        guard thumbnail || (image.width == width && image.height == height) else { throw InboxError.image }
        let notes = try JSONDecoder().decode(CaptureContent.Notes.self, from: content.annotations)
        guard notes.version == 1 else { throw InboxError.version }
        return Shot(
            id: id, revision: revision, capturedAt: capturedAt, crop: CGRect(x: 0, y: 0, width: width, height: height),
            desktopRegion: region, image: image, pins: notes.pins, marks: notes.marks
        )
    }
}

// Keep image data off the metadata fetch path, including on the initial inbox load.
@Model
final class CaptureContent {
    struct Notes: Codable {
        var version = 1
        let pins: [Shot.Pin]
        let marks: [Shot.Mark]
    }

    @Attribute(.externalStorage) var png: Data
    var annotations: Data

    init(image: CGImage, shot: Shot, verifiedPNG: Data?) throws {
        png = try verifiedPNG ?? Self.originalPNG(image)
        annotations = try Self.encode(shot)
    }

    private static func originalPNG(_ image: CGImage) throws -> Data {
        let buffer = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(buffer, UTType.png.identifier as CFString, 1, nil)
        else { throw InboxError.image }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw InboxError.image }
        return buffer as Data
    }

    static func encode(_ shot: Shot) throws -> Data {
        try JSONEncoder().encode(Notes(pins: shot.pins, marks: shot.marks))
    }

    func image(thumbnail: Bool) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil) else { throw InboxError.image }
        if thumbnail {
            var options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true]
            options[kCGImageSourceThumbnailMaxPixelSize] = 560
            options[kCGImageSourceShouldCacheImmediately] = true
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            else { throw InboxError.image }
            return image
        }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, options) else { throw InboxError.image }
        return image
    }
}
