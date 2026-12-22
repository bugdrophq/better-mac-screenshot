import SwiftUI

struct FirstPinHint: View {
    let dismiss: () -> Void
    @Environment(CaptureModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            Label("Click a detail to leave a pin", systemImage: "1.circle")
                .accessibilityHint("Press Return on the canvas to add a pin.")
            Button("Dismiss pin tip", systemImage: "xmark.circle.fill", action: dismiss)
                .labelStyle(.iconOnly).buttonStyle(.plain)
                .help("Dismiss pin tip")
        }
        .foregroundStyle(model.palette.muted)
        .frame(height: 44)
    }
}
