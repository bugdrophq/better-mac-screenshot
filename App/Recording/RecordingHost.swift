#if DEBUG
    import SwiftUI

    struct RecordingHost<Library: View>: View {
        @Bindable var demo: RecordingDemo
        let model: InboxModel
        @ViewBuilder let library: () -> Library

        var body: some View {
            VStack(spacing: 0) {
                HStack {
                    Label("Practice  ·  Synthetic only", systemImage: "testtube.2").foregroundStyle(.secondary)
                    Spacer()
                    if demo.mode == nil {
                        Button("Record Screen", systemImage: "record.circle") {
                            demo.enter(.recording, model: model)
                        }
                        .help("Record Screen  ⌃⌥⇧6")
                    } else {
                        Picker("Mode", selection: $demo.selected) {
                            ForEach(RecordingDemo.Mode.allCases, id: \.self) { Text($0.rawValue) }
                        }.pickerStyle(.segmented).labelsHidden().frame(width: 224)
                        Button("Cancel", action: demo.cancel)
                    }
                }
                .padding(14)
                Divider()
                if demo.mode == nil {
                    library()
                } else {
                    EditorFixture().scaleEffect(0.82)
                    Button("Capture Screenshot") {
                        let renderer = ImageRenderer(content: EditorFixture())
                        if let image = renderer.cgImage {
                            demo.cancel()
                            model.edit(.live(image, region: false))
                        }
                    }
                    .disabled(demo.selected != .screenshot)
                }
            }
        }
    }
#endif
