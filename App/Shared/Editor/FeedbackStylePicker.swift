import SwiftUI

struct FeedbackStylePicker: View {
    @Binding var style: FeedbackStyle

    var body: some View {
        Picker("Comment style", selection: $style) {
            ForEach(FeedbackStyle.allCases, id: \.self) { option in
                Text(option.rawValue).tag(option)
            }
        }
        .fixedSize()
    }
}
