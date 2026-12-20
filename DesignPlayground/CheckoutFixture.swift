import SwiftUI

/// A fixed-size synthetic Mac window. Its colors stay independent of the surrounding app.
struct CheckoutFixture: View {
    let page: Shot.Page
    private let blue = Color(rgb: 0x3559C7)
    private let secondaryInk = Color(rgb: 0x65708A)

    var body: some View {
        VStack(spacing: 0) {
            Text(page.rawValue)
                .font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(Color(rgb: 0xF6F7FB))
                .overlay(alignment: .leading) {
                    HStack(spacing: 7) {
                        ForEach([0xFF6159, 0xFFC13B, 0x30C94F], id: \.self) { color in
                            Circle().fill(Color(rgb: color)).frame(width: 11)
                        }
                    }
                    .padding(.leading, 16)
                }
            Divider()
            Group {
                switch page {
                case .checkout: checkout
                case .payment: payment
                case .receipt: receipt
                }
            }
            .padding(.horizontal, 48)
            .frame(maxHeight: .infinity)
        }
        .frame(width: Shot.fullSize.width, height: Shot.fullSize.height)
        .background(.white)
        .foregroundStyle(Color(rgb: 0x192440))
        .environment(\.colorScheme, .light)
        .clipShape(.rect(cornerRadius: 12))
    }

    private var checkout: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Order summary").font(.system(size: 22, weight: .bold))
            HStack(spacing: 14) {
                Image(systemName: "mountain.2.fill")
                    .font(.system(size: 23))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(
                        LinearGradient(
                            colors: [.indigo, blue, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: .rect(cornerRadius: 13)
                    )
                VStack(alignment: .leading, spacing: 4) {
                    Text("Summit Pro").font(.headline)
                    Text("1 workspace").foregroundStyle(secondaryInk)
                }
                Spacer()
                Text("$49.00").fontWeight(.medium)
            }
            .frame(height: 83)
            HStack {
                Text("Tax")
                Spacer()
                Text("$4.90")
            }
            .foregroundStyle(secondaryInk)
            Divider().padding(.vertical, 14)
            HStack {
                Text("Total")
                Spacer()
                Text("$53.90")
            }
            .font(.system(size: 17, weight: .semibold))
            action("Continue").padding(.top, 23)
        }
    }

    private var payment: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Payment details").font(.title.bold())
            Text("Card number").fontWeight(.medium)
            field("••••    ••••    ••••    4242")
            Text("Check the expiration date").foregroundStyle(.red)
            HStack {
                field("10 / 24")
                field("CVC")
            }
            action("Pay $53.90")
        }
    }

    private var receipt: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(blue)
            Text("You're all set").font(.title.bold())
            Text("Receipt   #SUM–2026–082…").foregroundStyle(secondaryInk)
            action("Download receipt")
        }
    }

    private func action(_ label: String) -> some View {
        Text(label).fontWeight(.semibold)
            .frame(maxWidth: .infinity).frame(height: 39)
            .background(blue, in: .rect(cornerRadius: 8))
            .foregroundStyle(.white)
    }

    private func field(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(secondaryInk)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(rgb: 0xF2F4F8), in: .rect(cornerRadius: 7))
    }
}
