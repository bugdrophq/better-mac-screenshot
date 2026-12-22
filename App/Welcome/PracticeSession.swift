import SwiftUI

/// This session owns a separate editor. It has no store, report or transfer destination.
@MainActor
@Observable
final class PracticeSession {
    let editor = CaptureModel()
    private(set) var saved: Shot?
    var confirmDiscard = false
    var showingShelf = false
    var renderFailed = false

    func begin() {
        if let saved {
            editor.edit(saved)
            return
        }
        let renderer = ImageRenderer(content: SampleCheckout())
        renderer.scale = 2
        guard let image = renderer.cgImage else {
            renderFailed = true
            return
        }
        editor.edit(.live(image, region: false))
    }

    func save() {
        guard editor.editing else { return }
        var sample = editor.draft
        sample.pins.removeAll { $0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        saved = sample
        discard()
    }

    func discard() {
        editor.editing = false
        editor.draft = Shot()
        confirmDiscard = false
    }
}
