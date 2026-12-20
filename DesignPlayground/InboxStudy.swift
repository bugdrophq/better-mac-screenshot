import SwiftUI

struct InboxStudy: View {
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var empty = false

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Picker("Inbox", selection: $empty) {
                    Text("Today").tag(false)
                    Text("Empty").tag(true)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 145)
                Spacer()
                if !empty { actions }
            }

            if empty {
                Spacer()
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 56, weight: .light))
                    .overlay(alignment: .topTrailing) {
                        PinBadge(number: 1, size: 25, selected: false).offset(x: 7, y: -6)
                    }
                    .padding()
                actions
                Spacer()
            } else {
                gallery
                footer
            }
        }
        .padding(26)
        .background(studio.palette.canvas)
    }

    private var actions: some View {
        HStack(spacing: 18) {
            Button("Start Report") { studio.startReport() }
                .buttonStyle(.plain)
            Button("Capture Screenshot", systemImage: "viewfinder") { studio.study = .capture }
                .primaryAction(studio.palette)
        }
    }

    private var gallery: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 202), spacing: 18)], spacing: 22) {
                ForEach(studio.shots.reversed()) { shot in
                    let checked = studio.selection.contains(shot.id)
                    VStack {
                        Thumbnail(shot: shot, width: 196, height: 128)
                            .padding(6)
                            .background(studio.palette.surface, in: .rect(cornerRadius: 12))
                            .overlay {
                                if checked {
                                    RoundedRectangle(cornerRadius: 12).stroke(studio.palette.accent, lineWidth: 2)
                                }
                            }
                            .overlay(alignment: .topTrailing) {
                                if checked {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(.white, studio.palette.accent)
                                        .padding(8)
                                }
                            }
                        HStack {
                            Text(shot.title)
                            Spacer()
                            Label(shot.pins.count.formatted(), systemImage: "bubble.left")
                        }
                        .frame(width: 196)
                    }
                    .contentShape(.rect)
                    .onTapGesture(count: 2) { studio.edit(shot) }
                    .onTapGesture { toggle(shot.id) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(shot.title), \(shot.pins.count) comments")
                    .accessibilityAddTraits(checked ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { toggle(shot.id) }
                    .accessibilityAction(named: "Edit") { studio.edit(shot) }
                }
            }
            .padding(.vertical, 8)
        }
    }

    private func toggle(_ id: UUID) {
        withAnimation(studio.reduce || reduce ? nil : .easeOut(duration: 0.14)) {
            if !studio.selection.insert(id).inserted { studio.selection.remove(id) }
        }
    }

    private var footer: some View {
        HStack(spacing: 16) {
            Text("\(studio.selection.count) selected")
            Spacer()
            if studio.selection.count == 1, let id = studio.selection.first {
                Button("Preview PNG") {
                    studio.standalone = id
                    studio.study = .export
                }
            }
            Button("Create Report") { studio.reviewSelection() }
                .primaryAction(studio.palette)
                .disabled(studio.selection.isEmpty)
        }
        .frame(height: 36)
    }
}
