import AppKit
import PDFKit

/// A separate process. Never open the file or retain a descriptor on drag entry.
final class Receiver: NSView {
    private let result = NSTextField(labelWithString: "Drop a synthetic PNG or PDF")
    private let fixture: UUID
    private let reject = CommandLine.arguments.contains("--reject")
    private var pending = false

    init(frame: CGRect, fixture: UUID) {
        self.fixture = fixture
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
        result.frame = bounds.insetBy(dx: 16, dy: 55)
        result.maximumNumberOfLines = 4
        result.alignment = .center
        result.font = .systemFont(ofSize: 16)
        if reject { result.stringValue = "Rejecting drops" }
        addSubview(result)
        let input = NSTextField(string: "Synthetic checkout")
        input.frame = CGRect(x: 16, y: 16, width: frame.width - 32, height: 28)
        addSubview(input)
    }

    required init?(coder: NSCoder) { nil }

    private func attachment(_ sender: NSDraggingInfo) -> URL? {
        guard !reject, !pending, sender.draggingSourceOperationMask.contains(.copy),
            let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL],
            urls.count == 1, let url = urls.first, url.isFileURL,
            ["png", "pdf"].contains(url.pathExtension),
            UUID(uuidString: url.deletingLastPathComponent().lastPathComponent) != nil,
            url.pathComponents.dropLast(2).suffix(2).elementsEqual(["ScreenshotTests-\(fixture)", "BugDropTransfers"])
        else { return nil }
        return url
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let accepted = attachment(sender) != nil
        if !pending { result.stringValue = accepted ? "Ready to copy" : "Drop refused" }
        return accepted ? .copy : []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        attachment(sender) == nil ? [] : .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        if !pending && !reject { result.stringValue = "Drag exited" }
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        attachment(sender) != nil
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let url = attachment(sender) else { return false }
        pending = true
        result.stringValue = "Drop accepted"
        Task {
            try? await Task.sleep(for: .seconds(2))
            result.stringValue = await Self.decode(url)
            pending = false
        }
        return true
    }

    nonisolated private static func decode(_ url: URL) async -> String {
        guard let data = try? Data(contentsOf: url) else { return "Reopen failed" }
        if url.pathExtension == "pdf", let pdf = PDFDocument(data: data), pdf.pageCount > 0 {
            return "Reopened PDF · \(pdf.pageCount) pages"
        }
        if url.pathExtension == "png", let image = NSBitmapImageRep(data: data) {
            return "Reopened PNG · \(image.pixelsWide) × \(image.pixelsHigh)"
        }
        return "Invalid attachment"
    }
}

guard let argument = CommandLine.arguments.dropFirst().first, let fixture = UUID(uuidString: argument)
else { exit(EXIT_FAILURE) }
let app = NSApplication.shared
app.setActivationPolicy(.regular)
guard let frame = NSScreen.main?.visibleFrame else { exit(EXIT_FAILURE) }
let bounds = CGRect(x: frame.maxX - 325, y: frame.midY + 10, width: 310, height: 200)
let window = NSWindow(contentRect: bounds, styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "QA · Offline Receiver"
window.isRestorable = false
window.level = .floating
window.contentView = Receiver(frame: CGRect(origin: .zero, size: bounds.size), fixture: fixture)
window.makeKeyAndOrderFront(nil)
app.activate()
app.run()
