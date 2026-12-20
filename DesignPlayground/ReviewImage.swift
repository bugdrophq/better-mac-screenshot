import SwiftUI

struct ReviewImage: View {
    let shot: Shot
    let showNotes: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Thumbnail(shot: shot, width: 510, height: 316)
                .frame(maxWidth: .infinity)
                .shadow(color: .black.opacity(0.1), radius: 10, y: 5)
            if showNotes {
                ForEach(Array(shot.pins.enumerated()), id: \.element.id) { index, pin in
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(index + 1).").fontWeight(.semibold)
                        Text(pin.note).textSelection(.enabled)
                    }
                }
            }
        }
    }
}
