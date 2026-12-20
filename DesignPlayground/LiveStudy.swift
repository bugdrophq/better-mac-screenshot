import SwiftUI

struct LiveStudy: View {
    @Environment(Studio.self) private var studio
    @Environment(\.scenePhase) private var phase
    let start: Date

    var body: some View {
        VStack(spacing: 15) {
            Image(systemName: "macwindow")
                .font(.system(size: 42, weight: .light))
                .frame(width: 142, height: 90)
                .foregroundStyle(studio.palette.accent)
                .overlay { CaptureBoundary(radius: 14, start: start) }
            Text("Live capture").font(.title.bold())
            if studio.live.access.granted {
                Label("Screen access enabled", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(studio.palette.accent)
                Text("Click a window or drag a region. Esc cancels.")
                Button("Select on Screen", systemImage: "viewfinder") {
                    studio.live.begin(studio)
                }
                .primaryAction(studio.palette)
            } else {
                accessControls
            }
            Text("Images stay in memory until reset or quit.").foregroundStyle(studio.palette.muted)
            ShortcutControl()
            if let message = studio.live.message, studio.live.access.granted {
                Text(message).frame(maxWidth: 430).multilineTextAlignment(.center)
            }
        }
        .padding(24)
        .onChange(of: phase, initial: true) {
            guard phase == .active, !studio.live.busy else { return }
            studio.live.access.refresh()
            #if DEBUG
                if CommandLine.arguments.contains("--report-screen-access") {
                    let status = studio.live.access.granted ? "enabled" : "unavailable"
                    FileHandle.standardOutput.write(Data("Screen access: \(status)\n".utf8))
                }
            #endif
        }
    }

    private var accessControls: some View {
        let access = studio.live.access
        return VStack(spacing: 12) {
            Text("macOS hasn’t granted this copy screen access.")
            if access.requested {
                Text("If it’s already enabled, quit and reopen this copy.")
                    .foregroundStyle(studio.palette.muted)
            }
            HStack {
                if !access.requested {
                    Button("Request Access") { access.requestAccess() }
                        .primaryAction(studio.palette)
                }
                Button("Check Again") { access.refresh() }
                Button("Open System Settings") {
                    let settings = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
                    if let url = URL(string: settings) { NSWorkspace.shared.open(url) }
                }
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
            }
        }
    }
}
