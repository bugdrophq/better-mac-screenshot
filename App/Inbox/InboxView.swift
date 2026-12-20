import SwiftUI

struct InboxView: View {
    var body: some View {
        ContentUnavailableView("No Screenshots", systemImage: "photo.on.rectangle.angled")
            .frame(minWidth: 360, minHeight: 240)
    }
}

#Preview {
    InboxView()
}
