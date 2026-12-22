import SwiftUI

struct AccessBanner: View {
    let access: ScreenAccess

    var body: some View {
        HStack(spacing: 14) {
            Label("Screen recording access needed", systemImage: "lock")
            Spacer()
            if access.requested {
                AccessRecovery(access: access)
            } else {
                Button("Request Access") { access.requestAccess() }
            }
        }
        .padding(16)
        .background(.thinMaterial)
    }
}
