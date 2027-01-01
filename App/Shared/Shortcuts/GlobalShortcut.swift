import AppKit
import Carbon.HIToolbox

/// A single process handler dispatches distinct, independently replaceable Carbon registrations.
@MainActor
@Observable
final class GlobalShortcut {
    static let shared = GlobalShortcut(.capture)
    static let shelf = GlobalShortcut(.shelf)
    private static var handler: EventHandlerRef?
    private static var sequence: UInt32 = 0
    private static let signature: OSType = 0x4244_4350
    private var registration: EventHotKeyRef?
    private var identifier: UInt32 = 0
    private let preferences: ShortcutPreferences
    private(set) var chord: CaptureChord
    private var failure: String?
    private var conflict: CaptureChord?
    private var other: GlobalShortcut { action == .capture ? Self.shelf : Self.shared }
    private var started = false
    private(set) var enabled: Bool
    var problem: String? {
        if let conflict, other.reserves(conflict) {
            return "\(conflict.display) is assigned to \(other.action.name)."
        }
        return failure
    }

    private func reserves(_ candidate: CaptureChord) -> Bool {
        started && enabled && chord.matches(candidate)
    }
    var recording = false
    var active: Bool { registration != nil }
    var action: ShortcutPreferences.Action { preferences.action }
    weak var studio: CaptureModel?
    weak var host: NSWindow?
    var toggleShelf: (() -> Void)?

    private init(_ action: ShortcutPreferences.Action) {
        preferences = ShortcutPreferences(action: action, defaults: FixtureSession.preferences)
        chord = preferences.chord
        enabled = !preferences.disabled
    }

    func start() {
        started = true
        guard !active else { return }
        guard Self.install() else {
            failure = "Couldn’t start the shortcut. Relaunch the app."
            return
        }
        if !preferences.disabled { apply(chord) }
    }

    private static func install() -> Bool {
        guard !FixtureSession.recordingDemo else { return false }
        if handler != nil { return true }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                guard let event else { return OSStatus(eventNotHandledErr) }
                var key = EventHotKeyID()
                let result = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, numericCast(MemoryLayout<EventHotKeyID>.size), nil, &key)
                guard result == noErr else { return OSStatus(eventNotHandledErr) }
                let signature = key.signature
                let identifier = key.id
                return MainActor.assumeIsolated {
                    GlobalShortcut.receive(signature: signature, identifier: identifier)
                }
            }, 1, &type, nil, &handler)
        return status == noErr
    }

    func apply(_ candidate: CaptureChord) {
        recording = false
        conflict = nil
        guard Self.install() else {
            failure = "Couldn’t start the shortcut. Relaunch the app."
            return
        }
        if active && candidate == chord {
            failure = nil
            return
        }
        guard !other.reserves(candidate) else {
            conflict = candidate
            return
        }
        var next: EventHotKeyRef?
        Self.sequence &+= 1
        let hotKey = EventHotKeyID(signature: Self.signature, id: Self.sequence)
        let result = RegisterEventHotKey(
            candidate.key, candidate.flags, hotKey, GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &next)
        guard result == noErr, let next else {
            failure = "\(candidate.display) is unavailable. Try another shortcut."
            return
        }
        if let registration { UnregisterEventHotKey(registration) }
        registration = next
        identifier = hotKey.id
        enabled = true
        chord = candidate
        failure = nil
        preferences.save(candidate)
    }

    func disable() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
        enabled = false
        conflict = nil
        recording = false
        failure = nil
        preferences.disable()
    }

    private static func receive(signature: OSType, identifier: UInt32) -> OSStatus {
        let shortcuts = [shared, shelf]
        guard signature == Self.signature,
            let target = shortcuts.first(where: { $0.active && $0.identifier == identifier })
        else { return OSStatus(eventNotHandledErr) }
        if let recorder = shortcuts.first(where: \.recording) {
            recorder.apply(target.chord)
        } else if target.action == .shelf {
            target.toggleShelf?()
        } else if let studio = target.studio, let host = target.host, host.attachedSheet == nil {
            studio.live.triggerShortcut(studio, host: host)
        }
        return noErr
    }
}
