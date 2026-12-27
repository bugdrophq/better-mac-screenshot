import CoreGraphics
import Foundation

struct Shot: Identifiable, Sendable {
    struct Pin: Identifiable, Codable, Sendable, Equatable {
        var id = UUID()
        var position: CGPoint
        var note: String
    }

    struct Mark: Identifiable, Codable, Sendable, Equatable {
        var id = UUID()
        let tool: CaptureModel.Tool
        var points: [CGPoint]
        // Absent in M1 payloads.
        var ink: Ink?
        var thickness: CGFloat?
    }

    var id = UUID()
    // Transient edit identity. Neither value is part of the v1 annotations.
    var revision: UUID?
    let writeID = UUID()
    var capturedAt = Date.now
    #if PLAYGROUND
        var page: Page = .checkout
        var crop = CGRect(origin: .zero, size: Self.fullSize)
        var title: String {
            if image != nil { return desktopRegion ? "Live region" : "Live window" }
            return desktopRegion ? "Region" : page.rawValue
        }
    #else
        var crop = CGRect.zero
    #endif
    var desktopRegion = false
    var image: CGImage?
    var pins: [Pin] = []
    var marks: [Mark] = []
    var masks: [Mask] = []
    var redactionInterrupted = false
    var previewMasks: [Mask] = []

    var commentedPins: [Pin] {
        pins.filter { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    static func live(_ image: CGImage, region: Bool) -> Shot {
        Shot(
            crop: CGRect(x: 0, y: 0, width: image.width, height: image.height),
            desktopRegion: region, image: image
        )
    }
}
