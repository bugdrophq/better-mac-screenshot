import SwiftUI

struct AccessBanner: View {
    let access: ScreenAccess

    var body: some View {
        HStack(spacing: 14) {
            Label("Screen recording access needed", systemImage: "lock")
            Spacer()
            if access.requested {
                Button("Check Again") { access.refresh() }
                Button("Open System Settings") {
                    let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
                    if let url = URL(string: address) { NSWorkspace.shared.open(url) }
                }
            } else {
                Button("Request Access") { access.requestAccess() }
            }
        }
        .padding(16)
        .background(.thinMaterial)
    }
}
