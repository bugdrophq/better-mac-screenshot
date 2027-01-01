#if DEBUG
    import SwiftUI

    struct RecordingTools: View {
        @Bindable var demo: RecordingDemo

        var body: some View {
            @Bindable var ink = demo.ink
            HStack(spacing: 8) {
                Button("Interact") { ink.interact(at: demo.timestamp) }
                    .buttonStyle(.borderedProminent).tint(ink.annotating ? .gray : .blue)
                Button("Annotate") { ink.annotating = true }
                    .buttonStyle(.borderedProminent).tint(ink.annotating ? .blue : .gray)
                if ink.annotating {
                    Picker("Tool", selection: $ink.tool) {
                        ForEach([RecordingMark.Tool.select, .arrow, .box, .pen, .pin], id: \.self) { item in
                            Image(systemName: item.icon).help(item.rawValue.capitalized).tag(item)
                        }
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 202)
                    Button("Undo", systemImage: "arrow.uturn.backward", action: ink.undo).disabled(!ink.canUndo)
                    Button("Delete", systemImage: "trash", action: ink.remove).disabled(ink.selection == nil)
                }
                Button("Bookmark", systemImage: "bookmark") { ink.bookmark(at: demo.timestamp) }
                    .help("Add bookmark")
                Picker("Fade", selection: $ink.fade) {
                    Text("0.5s").tag(0.5)
                    Text("1s").tag(1.0)
                    Text("2s").tag(2.0)
                }.frame(width: 106)
            }.labelStyle(.iconOnly)
                .disabled(demo.phase != .recording)
        }
    }
#endif
