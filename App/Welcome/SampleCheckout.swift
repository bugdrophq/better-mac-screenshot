import SwiftUI

struct SampleCheckout: View {
    var body: some View {
        VStack(spacing: 0) {
            Text("Checkout").font(.headline)
                .frame(maxWidth: .infinity).frame(height: 36)
                .background(Color(rgb: 0xF6F7FB))
            Divider()
            VStack(alignment: .leading, spacing: 16) {
                Text("Order summary").font(.title.bold())
                HStack(spacing: 12) {
                    Image(systemName: "mountain.2.fill").font(.title)
                        .foregroundStyle(.white).frame(width: 48, height: 48)
                        .background(
                            LinearGradient(
                                colors: [.indigo, .blue, .cyan],
                                startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: .rect(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Summit Pro").font(.headline)
                        Text("1 workspace").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("$49.00")
                }
                HStack {
                    Text("Tax")
                    Spacer()
                    Text("$4.90")
                }
                Divider()
                HStack {
                    Text("Total")
                    Spacer()
                    Text("$53.90")
                }.font(.title3.bold())
                Text("Continue").font(.headline)
                    .frame(maxWidth: .infinity).frame(height: 38)
                    .foregroundStyle(.white)
                    .background(Color(rgb: 0x3559C7), in: .rect(cornerRadius: 8))
            }
            .padding(.horizontal, 44).frame(maxHeight: .infinity)
        }
        .frame(width: 524, height: 330)
        .background(.white)
        .foregroundStyle(Color(rgb: 0x192440))
        .environment(\.colorScheme, .light)
    }
}
