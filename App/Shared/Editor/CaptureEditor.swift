import SwiftUI

struct CaptureEditor: View {
    @Environment(CaptureModel.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var selected: UUID?
    @State private var history: [UUID] = []
    @State private var mark: Shot.Mark?
    @FocusState private var focus: UUID?
    let save: () -> Void
    let discard: () -> Void
    private let bubbleWidth = 236.0

    var body: some View {
        GeometryReader { proxy in
            let scale = zoom(proxy.size)
            HStack(spacing: 16) {
                VStack(spacing: studio.floating ? 14 : 0) {
                    canvas(scale)
                    if selected != nil && !studio.inspector && compact(scale) {
                        commentEditor
                    }
                    tools
                        .frame(minWidth: studio.floating ? nil : min(600, studio.draft.crop.width * scale))
                }
                if studio.inspector { comments }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: studio.draft.pins.map(\.id)) {
            let existing = Set(studio.draft.pins.map(\.id) + studio.draft.marks.map(\.id))
            history.removeAll { !existing.contains($0) }
        }
        .onChange(of: selected) { focus = selected }
        .onChange(of: studio.inspector) { focus = selected }
        .onExitCommand {
            if selected != nil {
                selected = nil
            } else if studio.tool != .pin {
                studio.tool = .pin
            } else {
                #if !PLAYGROUND
                    discard()
                #endif
            }
        }
    }

    private func zoom(_ size: CGSize) -> CGFloat {
        let width = size.width - (studio.inspector ? 288 : 68)
        let height = size.height - 160
        return max(0.001, min(width / studio.draft.crop.width, height / studio.draft.crop.height))
    }

    private func compact(_ scale: CGFloat) -> Bool {
        studio.draft.crop.width * scale < 272 || studio.draft.crop.height * scale < 172
    }

    private func canvas(_ scale: CGFloat) -> some View {
        var preview = studio.draft
        if let mark { preview.marks.append(mark) }
        return ShotArtwork(shot: preview, scale: scale, interactive: true, selected: selected) { id in
            selected = id
            focus = id
        }
        .shadow(color: .black.opacity(0.12), radius: 14, y: 8)
        .contentShape(.rect)
        .gesture(input(scale), including: .gesture)
        .accessibilityAction(named: "Add pin at center") {
            addPin(CGPoint(x: preview.crop.width / 2, y: preview.crop.height / 2))
        }
        .overlay {
            if !studio.inspector, !compact(scale), let pin = preview.pins.first(where: { $0.id == selected }) {
                let width = preview.crop.width * scale
                let yPos = pin.position.y * scale
                commentEditor
                    .position(
                        x: min(width - 128, max(128, pin.position.x * scale)),
                        y: yPos + (yPos < 85 ? 52 : -52)
                    )
                    .transition(.opacity)
            }
        }
    }

    private func input(_ scale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard studio.tool != .pin else { return }
                let point = position(value.location, scale)
                if mark == nil {
                    mark = Shot.Mark(tool: studio.tool, points: [position(value.startLocation, scale)])
                }
                mark?.points.append(point)
            }
            .onEnded { value in
                if let mark {
                    history.append(mark.id)
                    studio.draft.marks.append(mark)
                    self.mark = nil
                } else {
                    let point = position(value.location, scale)
                    if let pin = studio.draft.pins.last(where: {
                        hypot($0.position.x - point.x, $0.position.y - point.y) * scale < 16
                    }) {
                        selected = pin.id
                        focus = pin.id
                    } else {
                        addPin(point)
                    }
                }
            }
    }

    private func position(_ point: CGPoint, _ scale: CGFloat) -> CGPoint {
        CGPoint(
            x: min(studio.draft.crop.width, max(0, point.x / scale)),
            y: min(studio.draft.crop.height, max(0, point.y / scale))
        )
    }

    private func addPin(_ point: CGPoint) {
        studio.draft.pins.removeAll { $0.note.isEmpty }
        let pin = Shot.Pin(position: point, note: "")
        history.append(pin.id)
        withAnimation(studio.reduce || reduce ? nil : .easeOut(duration: 0.15)) {
            selected = pin.id
            studio.draft.pins.append(pin)
        }
    }

    private var commentEditor: some View {
        @Bindable var model = studio
        return ForEach($model.draft.pins) { $pin in
            if pin.id == selected {
                HStack {
                    Image(systemName: "bubble.left").foregroundStyle(studio.palette.accent)
                    TextField("Add note…", text: $pin.note)
                        .focused($focus, equals: pin.id)
                        .textFieldStyle(.plain)
                        .onSubmit { finish(pin.id) }
                        .onAppear { focus = pin.id }
                    Button("Done", systemImage: "return") { finish(pin.id) }
                        .buttonStyle(.plain)
                        .labelStyle(.iconOnly)
                }
                .padding(13)
                .frame(width: bubbleWidth)
                .background(studio.palette.surface, in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).stroke(studio.palette.accent, lineWidth: 1) }
                .shadow(color: .black.opacity(0.16), radius: 9, y: 4)
            }
        }
    }

    private func finish(_ id: UUID) {
        studio.draft.pins.removeAll { $0.id == id && $0.note.isEmpty }
        selected = nil
    }

    private var comments: some View {
        @Bindable var model = studio
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Comments").font(.headline)
                ForEach($model.draft.pins) { $pin in
                    let index = studio.draft.pins.firstIndex { $0.id == pin.id } ?? 0
                    HStack(alignment: .top) {
                        PinBadge(number: index + 1, size: 21, selected: selected == pin.id)
                        TextField("Add note…", text: $pin.note, axis: .vertical)
                            .focused($focus, equals: pin.id)
                            .textFieldStyle(.plain)
                            .onAppear { if selected == pin.id { focus = pin.id } }
                    }
                    Divider()
                }
            }
            .padding(16)
        }
        .onChange(of: focus) { if studio.inspector, let focus { selected = focus } }
        .frame(width: 222)
        .frame(maxHeight: 380)
        .background(studio.palette.surface, in: .rect(cornerRadius: 14))
    }

    private var tools: some View {
        HStack(spacing: 10) {
            ForEach(CaptureModel.Tool.allCases, id: \.self) { tool in
                Button(tool.rawValue, systemImage: tool.icon) {
                    selected = nil
                    studio.tool = tool
                }
                .help(tool.rawValue)
                .frame(width: 31, height: 31)
                .background(studio.palette.accent.opacity(studio.tool == tool ? 0.16 : 0), in: .rect(cornerRadius: 7))
                .foregroundStyle(studio.tool == tool ? studio.palette.accent : studio.palette.ink)
            }
            Divider().frame(height: 20)
            Button("Undo mark", systemImage: "arrow.uturn.backward") {
                if let previous = history.popLast() {
                    selected = nil
                    studio.draft.pins.removeAll { $0.id == previous }
                    studio.draft.marks.removeAll { $0.id == previous }
                }
            }
            .disabled(history.isEmpty)
            Button("Comments", systemImage: "sidebar.right") { studio.inspector.toggle() }
                .help("Comments")
            Divider().frame(height: 20)
            Button("Discard") {
                discard()
            }
            Button("Save") {
                save()
            }
            .keyboardShortcut("s")
            .primaryAction(studio.palette)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(10)
        .frame(minWidth: studio.floating ? nil : 460)
        .background(studio.palette.surface, in: .rect(cornerRadius: studio.floating ? 15 : 6))
        .shadow(color: .black.opacity(0.1), radius: 9, y: 4)
    }
}
