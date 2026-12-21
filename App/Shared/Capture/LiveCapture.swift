import AppKit
import ScreenCaptureKit

#if FIXTURE_ONLY
    // The fixture target cannot enumerate or record the real desktop.
    typealias LiveCapture = SyntheticCapture
#else
    enum LiveCapture {
        enum Failure: Error { case changed }

        // Quartz lists visible windows front to back. Keep only normal windows and their geometry.
        static func windows() -> [LiveTarget] {
            let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
            let rows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
            return rows.compactMap { row in
                guard let number = row[kCGWindowNumber as String] as? CGWindowID,
                    let owner = row[kCGWindowOwnerPID as String] as? pid_t,
                    owner != ProcessInfo.processInfo.processIdentifier,
                    row[kCGWindowLayer as String] as? Int == 0,
                    (row[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                    let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                    let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                    rect.width > 1, rect.height > 1
                else { return nil }
                return .window(number, rect)
            }
        }

        static func image(for target: LiveTarget) async throws -> CGImage {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            try Task.checkCancellation()
            let filter: SCContentFilter
            let config = SCStreamConfiguration()
            let size: CGSize
            switch target {
            case .window(let number, let bounds):
                guard let window = content.windows.first(where: { $0.windowID == number }),
                    window.frame.integral == bounds.integral,
                    window.owningApplication?.processID != ProcessInfo.processInfo.processIdentifier
                else { throw Failure.changed }
                filter = SCContentFilter(desktopIndependentWindow: window)
                config.ignoreShadowsSingleWindow = true
                size = window.frame.size
            case .region(let number, let rect):
                guard let display = content.displays.first(where: { $0.displayID == number }),
                    CGRect(origin: .zero, size: display.frame.size).contains(rect), !rect.isEmpty
                else { throw Failure.changed }
                let ownApps = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
                filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
                filter.includeMenuBar = true
                config.sourceRect = rect
                size = rect.size
            }
            let scale = CGFloat(filter.pointPixelScale)
            config.width = max(1, Int((size.width * scale).rounded()))
            config.height = max(1, Int((size.height * scale).rounded()))
            config.showsCursor = false
            config.capturesAudio = false
            try Task.checkCancellation()
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        }
    }
#endif
