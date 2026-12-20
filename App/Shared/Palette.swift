import SwiftUI

struct Palette {
    let dark: Bool

    var accent: Color { dark ? Self.green : Self.coral }
    var onAccent: Color { dark ? Color(rgb: 0x112118) : Color(rgb: 0xFFFAF4) }
    var light: Color { dark ? Color(rgb: 0x71DFA0) : Color(rgb: 0xFFAD9F) }
    var surface: Color { Color(rgb: dark ? 0x2A362E : 0xFFFEFA) }
    var canvas: Color { Color(rgb: dark ? 0x202923 : 0xF8F5EF) }
    var ink: Color { Color(rgb: dark ? 0xF3F1E7 : 0x31211D) }
    var muted: Color { Color(rgb: dark ? 0xC0CEC3 : 0x715C55) }

    static let green = Color(rgb: 0x2CCB78)
    static let coral = Color(rgb: 0xBD3826)
}

extension Color {
    init(rgb: Int) {
        self.init(
            red: Double(rgb >> 16 & 255) / 255,
            green: Double(rgb >> 8 & 255) / 255,
            blue: Double(rgb & 255) / 255
        )
    }
}

extension View {
    func primaryAction(_ palette: Palette) -> some View {
        buttonStyle(PrimaryActionStyle(palette: palette))
    }
}

private struct PrimaryActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    let palette: Palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 14)
            .frame(minWidth: 68, minHeight: 32)
            .foregroundStyle(palette.onAccent)
            .background(palette.accent, in: .rect(cornerRadius: 8))
            .contentShape(.rect)
            .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.4)
    }
}
