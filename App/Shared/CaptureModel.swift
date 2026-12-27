import SwiftUI

@MainActor
@Observable
class CaptureModel {
    enum Tool: String, CaseIterable, Codable, Sendable {
        case select = "Select"
        case pin = "Pin"
        case arrow = "Arrow"
        case draw = "Draw"
        case box = "Rectangle"

        var icon: String {
            switch self {
            case .select: "cursorarrow"
            case .pin: "1.circle"
            case .arrow: "arrow.up.right"
            case .draw: "pencil"
            case .box: "rectangle"
            }
        }
    }

    enum Motion: String, CaseIterable {
        case orbit = "Orbit"
        case twin = "Twin"
        case sweep = "Sweep"
    }

    let live = LiveSession()
    var dark = false
    var reduce = false
    var period = 4.0
    var glow = 6.0
    var width = 1.8
    var floating = true
    var themedPins = false
    var inspector = false
    var tool = Tool.pin
    var draft = Shot()
    var editing = false
    var sharing = false
    var preventsCapture: Bool { editing }
    var palette: Palette { Palette(dark: dark) }

    func prepareForCapture() {}
    func selectionWillBegin() {}
    func selectionDidStop() {}
    func revealEditor() {}

    func publish(_ shot: Shot, perform: @MainActor () async throws -> Void) async throws {
        guard editing, shot.id == draft.id, shot.writeID == draft.writeID, shot.revision == draft.revision,
            !draft.redactionInterrupted, shot.masks.isEmpty, shot.previewMasks == draft.masks,
            draft.masks.isEmpty || draft.revision == nil, shot.pins == draft.pins, shot.marks == draft.marks
        else { throw CocoaError(.fileReadUnknown) }
        try await perform()
    }

    func edit(_ shot: Shot) {
        editing = true
        draft = shot
        tool = .pin
        inspector = false
        revealEditor()
    }
}
