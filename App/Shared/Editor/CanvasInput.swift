import SwiftUI

/// Only the canvas owns these events. An active comment keeps normal text editing and shortcuts.
struct CanvasInput: NSViewRepresentable {
    let editor: EditorSession
    @Environment(\.isEnabled) private var enabled

    func makeNSView(context: Context) -> Surface { Surface(editor: editor) }

    func updateNSView(_ view: Surface, context: Context) {
        view.enabled = enabled
        view.drawing = editor.model.tool == .draw
        view.updateCanvasAccessibility()
        if editor.editingNote == nil && enabled {
            view.requestFocus()
        }
    }

    final class Surface: NSView {
        let editor: EditorSession
        var enabled = true
        var drawing = false {
            didSet { if drawing != oldValue { window?.invalidateCursorRects(for: self) } }
        }

        static let pencil: NSCursor = {
            guard let symbol = NSImage(systemSymbolName: "pencil", accessibilityDescription: nil),
                let ink = symbol.withSymbolConfiguration(.init(paletteColors: [.black])),
                let edge = symbol.withSymbolConfiguration(.init(paletteColors: [.white]))
            else { return .crosshair }
            let icon = NSImage(size: NSSize(width: 22, height: 22), flipped: false) { bounds in
                let frame = bounds.insetBy(dx: 2, dy: 2)
                // A narrow contour keeps the pencil legible over dark pixels without a backdrop.
                for offset in [CGFloat(-0.75), 0.75] {
                    edge.draw(in: frame.offsetBy(dx: offset, dy: 0))
                    edge.draw(in: frame.offsetBy(dx: 0, dy: offset))
                }
                ink.draw(in: frame)
                return true
            }
            return NSCursor(image: icon, hotSpot: NSPoint(x: 4, y: 18))
        }()
        private var space = false
        private var hand: CGPoint?

        init(editor: EditorSession) {
            self.editor = editor
            super.init(frame: .zero)
            setAccessibilityElement(true)
            setAccessibilityRole(.group)
            setAccessibilityLabel("Annotation canvas")
            updateCanvasAccessibility()
        }

        func updateCanvasAccessibility() {
            if editor.redacting {
                setAccessibilityValue("Redact")
                setAccessibilityHelp("Press Return to add a redaction at the center.")
            } else if let mask = editor.selectedMask {
                setAccessibilityValue("Redaction, \(Int(mask.rect.width)) by \(Int(mask.rect.height)) pixels")
                let action = editor.resizeCorner == nil ? "move the redaction" : "resize the redaction"
                setAccessibilityHelp("Arrow keys \(action). Hold Shift for 10 pixels.")
            } else {
                if let pin = editor.selectedPin {
                    let horizontal = pin.position.x.rounded().formatted()
                    let vertical = pin.position.y.rounded().formatted()
                    setAccessibilityValue("Pin at \(horizontal), \(vertical) pixels")
                } else {
                    setAccessibilityValue(editor.model.tool.rawValue)
                }
                setAccessibilityHelp(
                    "Return adds or edits a pin. Arrow keys move a selected pin. Hold Shift for 10 pixels.")
            }
        }

        required init?(coder: NSCoder) { nil }

        override var isFlipped: Bool { true }
        override var acceptsFirstResponder: Bool { editor.editingNote == nil }

        func requestFocus() {
            guard editor.editingNote == nil, let window, window.firstResponder !== self,
                window.attachedSheet == nil
            else { return }
            if window.firstResponder == window || window.firstResponder == nil || window.firstResponder is NSTextView {
                window.makeFirstResponder(self)
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            Task { @MainActor [weak self] in self?.requestFocus() }
        }

        override func resignFirstResponder() -> Bool {
            space = false
            hand = nil
            window?.invalidateCursorRects(for: self)
            return true
        }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: space ? .openHand : drawing ? Self.pencil : .crosshair)
        }

        private func point(_ event: NSEvent) -> CGPoint {
            convert(event.locationInWindow, from: nil)
        }

        override func magnify(with event: NSEvent) {
            guard enabled, editor.interaction == nil else { return }
            editor.viewport.zoom(to: editor.viewport.scale * (1 + event.magnification), around: point(event))
        }

        override func scrollWheel(with event: NSEvent) {
            guard enabled, editor.interaction == nil else { return }
            let unit: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 10
            if event.modifierFlags.contains(.command) {
                let factor = exp(event.scrollingDeltaY * unit / 200)
                editor.viewport.zoom(to: editor.viewport.scale * factor, around: point(event))
            } else {
                editor.viewport.pan(CGSize(width: event.scrollingDeltaX * unit, height: event.scrollingDeltaY * unit))
            }
        }

        override func mouseDown(with event: NSEvent) {
            guard enabled else { return }
            if space {
                hand = point(event)
            } else {
                editor.begin(at: point(event))
                // Moving the active pin leaves the text field and its selection intact.
                if editor.editingNote == nil { window?.makeFirstResponder(self) }
            }
        }

        override func mouseDragged(with event: NSEvent) {
            guard enabled else { return }
            if let hand {
                editor.viewport.pan(point(event) - hand)
                self.hand = point(event)
            } else {
                editor.drag(to: point(event))
            }
        }

        override func mouseUp(with event: NSEvent) {
            defer { hand = nil }
            if enabled && hand == nil { editor.end(at: point(event)) }
        }

        override func keyDown(with event: NSEvent) {
            if editor.editingNote != nil || editor.interaction != nil {
                if event.keyCode == 53 { super.keyDown(with: event) }
                return
            }
            guard enabled, event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else {
                super.keyDown(with: event)
                return
            }
            if moveSelection(event) { return }
            if editor.canRedact && event.charactersIgnoringModifiers?.lowercased() == "x" {
                editor.redact()
                return
            }
            let key = event.charactersIgnoringModifiers?.lowercased()
            if key == " " {
                space = true
                window?.invalidateCursorRects(for: self)
            } else if event.keyCode == 51 || event.keyCode == 117 {
                editor.deleteSelection()
            } else if event.keyCode == 36 {
                insertAtCenter()
            } else if let tool = CaptureModel.Tool.allCases.first(where: { $0.key == key }) {
                editor.choose(tool)
            } else {
                super.keyDown(with: event)
            }
        }

        private func insertAtCenter() {
            if editor.redacting {
                editor.addCenteredMask()
            } else if let pin = editor.selectedPin {
                editor.focus(pin.id)
            } else {
                editor.addPin(at: editor.viewport.pixel(editor.viewport.center))
            }
        }

        private func moveSelection(_ event: NSEvent) -> Bool {
            let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
            let delta: CGSize
            switch event.specialKey {
            case .leftArrow: delta = CGSize(width: -step, height: 0)
            case .rightArrow: delta = CGSize(width: step, height: 0)
            case .upArrow: delta = CGSize(width: 0, height: -step)
            case .downArrow: delta = CGSize(width: 0, height: step)
            default: return false
            }
            return editor.nudge(by: delta)
        }

        override func keyUp(with event: NSEvent) {
            if event.keyCode == 49 {
                space = false
                window?.invalidateCursorRects(for: self)
            } else {
                super.keyUp(with: event)
            }
        }
    }
}

extension CaptureModel.Tool {
    var key: String {
        switch self {
        case .select: "v"
        case .pin: "p"
        case .arrow: "a"
        case .box: "r"
        case .draw: "d"
        }
    }
}
