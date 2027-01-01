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
                        if let failure = demo.failure { Text(failure).foregroundStyle(.red) }
                        if demo.latest != nil {
                            Button("Reopen Recording", action: demo.reopen)
                                .disabled(demo.saving || model.preventsCapture)
                        }
                        Button("Record Screen", systemImage: "record.circle") {
                            demo.enter(.recording, model: model)
                        }
                        .help("Record Screen  ⌃⌥⇧6")
                    } else if demo.running {
                        Text(demo.status).font(.headline)
                    } else {
                        Picker("Mode", selection: $demo.selected) {
                            ForEach(RecordingDemo.Mode.allCases, id: \.self) { Text($0.rawValue) }
                        }.pickerStyle(.segmented).labelsHidden().frame(width: 224).disabled(demo.phase != .ready)
                        Button("Cancel", action: demo.cancel)
                    }
                }
                .padding(14)
                Divider()
                if demo.mode == nil {
                    library()
                } else if demo.running {
                    RecordingLive(demo: demo)
                } else {
                    RecordingSetup(demo: demo, model: model)
                }
            }
        }
    }
#endif
