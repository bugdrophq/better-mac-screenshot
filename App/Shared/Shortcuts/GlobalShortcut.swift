import AppKit
import Carbon.HIToolbox

/// Owns the single application-level hot key for the lifetime of this process.
@MainActor
@Observable
final class GlobalShortcut {
    static let shared = GlobalShortcut()
    private static let preference = "captureShortcut"
    private static let customPreference = "captureShortcutIsCustom"
    private static let disabled = "playground.shortcutDisabled"
    private static let signature: OSType = 0x4244_4350

    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?
    private var identifier: UInt32 = 0
    private(set) var chord: CaptureChord
    private(set) var problem: String?
    var recording = false
    var active: Bool { registration != nil }
    weak var studio: CaptureModel?
    weak var host: NSWindow?

    private init() {
        if FixtureSession.id != nil {
            chord = .standard
            return
        }
        chord = CaptureChord.preferred(
            current: UserDefaults.standard.data(forKey: Self.preference),
            legacy: UserDefaults.standard.data(forKey: "playground.captureShortcut"),
            isCustom: UserDefaults.standard.object(forKey: Self.customPreference) as? Bool
        )
    }

    func start() {
        guard handler == nil else { return }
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
                    GlobalShortcut.shared.receive(signature: signature, identifier: identifier)
                }
            }, 1, &type, nil, &handler)
        guard status == noErr else {
            problem = "Couldn’t start the shortcut. Relaunch the app."
            return
        }
        if FixtureSession.id != nil || !UserDefaults.standard.bool(forKey: Self.disabled) { apply(chord) }
    }

    func apply(_ candidate: CaptureChord) {
        guard handler != nil else { return }
        recording = false
        if active && candidate == chord {
            problem = nil
            return
        }
        var next: EventHotKeyRef?
        let hotKey = EventHotKeyID(signature: Self.signature, id: identifier &+ 1)
        let result = RegisterEventHotKey(
            candidate.key, candidate.flags, hotKey, GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &next)
        guard result == noErr, let next else {
            problem = "\(candidate.display) is unavailable. Try another shortcut."
            return
        }
        if let registration { UnregisterEventHotKey(registration) }
        registration = next
        identifier = hotKey.id
        chord = candidate
        problem = nil
        guard FixtureSession.id == nil else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(candidate), forKey: Self.preference)
        UserDefaults.standard.set(candidate != .standard, forKey: Self.customPreference)
        UserDefaults.standard.set(false, forKey: Self.disabled)
    }

    func disable() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
        recording = false
        problem = nil
        if FixtureSession.id == nil { UserDefaults.standard.set(true, forKey: Self.disabled) }
    }

    private func receive(signature: OSType, identifier: UInt32) -> OSStatus {
        guard signature == Self.signature, identifier == self.identifier, active else {
            return OSStatus(eventNotHandledErr)
        }
        if recording {
            recording = false
        } else if let studio, let host, host.attachedSheet == nil {
            studio.live.triggerShortcut(studio, host: host)
        }
        return noErr
    }
}
