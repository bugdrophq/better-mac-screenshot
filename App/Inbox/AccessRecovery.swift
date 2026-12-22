import SwiftUI

struct AccessRecovery: View {
    let access: ScreenAccess
    @State private var failed = false

    var body: some View {
        HStack(spacing: 12) {
            Button("Check Again") { access.refresh() }
            if access.canRetry {
                Button("Request Again") { access.retryRequest() }
                    .help("Use if the app is missing from Screen Recording settings")
            }
            #if FIXTURE_ONLY
                Button("Simulate approval") { access.simulateApproval() }
            #else
                Button("Open System Settings") {
                    let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
                    guard let url = URL(string: address), NSWorkspace.shared.open(url) else {
                        failed = true
                        return
                    }
                }
                .alert("Open System Settings manually", isPresented: $failed) {
                    Button("OK") {}
                } message: {
                    Text("Choose Privacy & Security, then Screen Recording.")
                }
            #endif
        }
    }
}
