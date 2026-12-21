import Carbon.HIToolbox
import Foundation
import Testing

@testable import BetterMacScreenshot

@MainActor
struct CaptureFlowTests {
    @Test("Fresh installs and the previous default use Control-Shift-4, preserving custom choices")
    func shortcutDefault() throws {
        let flags = UInt32(controlKey | shiftKey)
        let old = CaptureChord(key: UInt32(kVK_ANSI_T), flags: flags, label: "T")
        let custom = CaptureChord(key: UInt32(kVK_ANSI_R), flags: flags, label: "R")
        let previous = try JSONEncoder().encode(old)
        let other = try JSONEncoder().encode(custom)
        let fresh = CaptureChord.preferred(current: nil, legacy: nil, isCustom: nil)
        #expect(fresh.display == "⌃⇧4")
        #expect(fresh.key == UInt32(kVK_ANSI_4))
        #expect(fresh.flags == flags)
        #expect(CaptureChord.preferred(current: previous, legacy: other, isCustom: nil) == fresh)
        #expect(CaptureChord.preferred(current: other, legacy: nil, isCustom: nil) == custom)
        #expect(CaptureChord.preferred(current: nil, legacy: previous, isCustom: nil) == old)
        #expect(CaptureChord.preferred(current: previous, legacy: nil, isCustom: true) == old)
        #expect(CaptureChord.preferred(current: other, legacy: nil, isCustom: false) == fresh)
    }

    @Test("Checking access never requests it and the request button only prompts once")
    func denied() {
        var requests = 0
        var granted = false
        let access = ScreenAccess(
            preflight: { granted },
            request: {
                requests += 1
                return false
            })
        #expect(!access.refresh())
        #expect(requests == 0)
        #expect(!access.requestAccess())
        #expect(!access.requestAccess())
        #expect(requests == 1)
        granted = true
        #expect(access.refresh())
        #expect(access.granted)
    }

    @Test("Discarding a new draft never creates a store")
    func discard() async {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let model = InboxModel(store: InboxStore(directory: directory))
        await model.load()
        #expect(model.loaded && model.snapshot.captures.isEmpty)
        model.edit(Shot())
        #expect(model.preventsCapture)
        model.discard()
        #expect(!model.preventsCapture)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test("Inbox dates respect local midnight and retain newest-first order")
    func groupByDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: -7 * 3600))
        let midnight = Date(timeIntervalSince1970: 7 * 3600)
        let items = [45.0, 0, -1].map { seconds in
            CaptureSummary(
                id: UUID(), date: midnight.addingTimeInterval(seconds), region: true,
                width: 600, height: 300, pinCount: 0, revision: UUID()
            )
        }
        let groups = InboxDay.groups(items, calendar: calendar)
        #expect(groups.map { $0.captures.count } == [2, 1])
        #expect(groups.first?.id == midnight)
        #expect(groups.flatMap(\.captures).map(\.id) == items.map(\.id))
    }

    @Test("Drags stay on their display and window outlines follow negative origins")
    func coordinates() {
        let size = CGSize(width: 1024, height: 768)
        let clipped = LiveTarget.drag(from: CGPoint(x: 50, y: 80), to: CGPoint(x: -20, y: -40), size: size)
        #expect(clipped == CGRect(x: 0, y: 0, width: 50, height: 80))
        #expect(LiveTarget.drag(from: .zero, to: CGPoint(x: 2, y: 2), size: size) == nil)
        let window = LiveTarget.window(1, CGRect(x: -512, y: 100, width: 400, height: 300))
        let display = CGRect(origin: CGPoint(x: -1024, y: -50), size: size)
        #expect(window.outline(on: 2, frame: display)?.origin == CGPoint(x: 512, y: 150))
        #expect(LiveTarget.region(1, display).outline(on: 2, frame: display) == nil)
    }
}

@Test("A collapsed region never falls back to a window and a click cannot switch targets")
func stableCaptureTarget() {
    let bounds = CGRect(x: 0, y: 0, width: 900, height: 700)
    let first = LiveTarget.window(1, bounds)
    let other = LiveTarget.window(2, bounds)
    let point = CGPoint(x: 30, y: 40)
    var press = CapturePress(display: 1, point: point, highlighted: first, current: first)
    #expect(press.selection(at: point, size: bounds.size, current: first) == first)
    #expect(press.selection(at: point, size: bounds.size, current: other) == nil)
    let end = CGPoint(x: 170, y: 220)
    #expect(press.selection(at: end, size: bounds.size, current: first)?.isRegion == true)
    #expect(press.selection(at: point, size: bounds.size, current: first) == nil)
    var stale = CapturePress(display: 1, point: point, highlighted: first, current: other)
    #expect(stale.selection(at: point, size: bounds.size, current: other) == nil)
}

@Test("Editor placement converts top-left display points and respects the menu bar and Dock")
func editorPosition() {
    let screen = CGRect(x: -1440, y: 200, width: 1440, height: 900)
    let quartz = CGRect(x: -1440, y: -200, width: 1440, height: 900)
    let visible = CGRect(x: -1400, y: 200, width: 1400, height: 870)
    func place(_ target: LiveTarget, width: CGFloat = 800) -> CGRect? {
        target.editorFrame(
            display: 7, quartz: quartz, screen: screen, visible: visible, size: CGSize(width: width, height: 600))
    }
    let top = CGRect(x: 0, y: 0, width: 60, height: 30)
    #expect(place(.region(7, top)) == CGRect(x: -1400, y: 470, width: 800, height: 600))
    #expect(place(.region(8, top)) == nil)
    let middle = CGRect(x: 600, y: 300, width: 200, height: 200)
    #expect(place(.region(7, middle)) == CGRect(x: -1140, y: 400, width: 800, height: 600))
    let split = LiveTarget.window(5, CGRect(x: -100, y: 600, width: 500, height: 300))
    #expect(place(split) == CGRect(x: -800, y: 200, width: 800, height: 600))
    #expect(place(split, width: 1800)?.width == visible.width)
}
