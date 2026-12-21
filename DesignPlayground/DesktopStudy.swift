import SwiftUI

struct DesktopStudy: View {
    let start: Date
    @Environment(Studio.self) private var studio
    @Environment(\.accessibilityReduceMotion) private var systemReduce
    @GestureState private var drag: CGRect?
    @State private var targeting = false
    @State private var hover: Shot.Page? = .checkout
    @State private var pending: Target?

    private enum Target: Equatable {
        case window(Shot.Page)
        case region(CGRect)

        var rect: CGRect {
            switch self {
            case .window(let page): DesktopFixture.frame(for: page)
            case .region(let rect): rect
            }
        }

        var radius: CGFloat {
            switch self {
            case .window: 12 * rect.width / Shot.fullSize.width
            case .region: 0
            }
        }
    }

    private var target: Target? {
        guard targeting else { return nil }
        if let pending { return pending }
        if let drag { return .region(drag) }
        return hover.map(Target.window)
    }

    private var reduce: Bool { systemReduce || studio.reduce }

    var body: some View {
        VStack(spacing: 14) {
            GeometryReader { proxy in
                let size = DesktopFixture.size
                let scale = min(proxy.size.width / size.width, proxy.size.height / size.height)
                desktop
                    .scaleEffect(scale)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
            actions
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 18)
        .onAppear { activate() }
        .onChange(of: studio.replay) { activate() }
        .onChange(of: studio.collecting) { if studio.collecting { activate() } }
        .onExitCommand { cancel() }
        .task(id: pending) {
            guard let pending else { return }
            if !reduce {
                do {
                    try await Task.sleep(for: .milliseconds(135))
                } catch { return }
            }
            guard !Task.isCancelled, self.pending == pending, studio.study == .capture, studio.mode == .desktop else {
                return
            }
            withAnimation(reduce ? nil : .easeOut(duration: 0.15)) {
                switch pending {
                case .window(let page):
                    studio.sample = page
                    studio.edit(Shot(page: page))
                case .region(let rect):
                    studio.capture(rect)
                }
            }
        }
    }

    private var desktop: some View {
        DesktopFixture()
            .overlay { shade }
            .overlay { outline }
            .clipShape(.rect(cornerRadius: 15))
            .shadow(color: .black.opacity(0.13), radius: 12, y: 6)
            .contentShape(.rect)
            .onContinuousHover { phase in
                guard targeting, pending == nil, drag == nil else { return }
                if case .active(let point) = phase {
                    let page = DesktopFixture.hit(point)
                    if hover != page { hover = page }
                }
            }
            .gesture(select)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sample desktop")
            .accessibilityAction(named: "Capture Checkout") { choose(.checkout) }
            .accessibilityAction(named: "Capture Payment") { choose(.payment) }
            .accessibilityAction(named: "Capture Receipt") { choose(.receipt) }
            .help("Click a window or drag a region")
    }

    private var shade: some View {
        ZStack {
            Path { path in
                path.addRect(DesktopFixture.bounds)
                if let target {
                    path.addRoundedRect(
                        in: target.rect, cornerSize: CGSize(width: target.radius, height: target.radius))
                }
            }
            .fill(.black.opacity(targeting ? 0.28 : 0), style: FillStyle(eoFill: true))
            if case .window(let page) = target {
                let rect = DesktopFixture.frame(for: page)
                DesktopFixture.window(page)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var outline: some View {
        if let target {
            let rect = target.rect
            CaptureBoundary(radius: target.radius, start: start)
                .overlay {
                    if pending != nil && !reduce {
                        RoundedRectangle(cornerRadius: target.radius)
                            .fill(studio.palette.light.opacity(0.16))
                            .stroke(studio.palette.light, lineWidth: 3)
                    }
                }
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
                .animation(reduce || drag != nil ? nil : .easeOut(duration: 0.12), value: hover)
            if case .region = target, pending == nil {
                Text("\(Int(rect.width)) × \(Int(rect.height))")
                    .font(.body.monospacedDigit())
                    .padding(6)
                    .foregroundStyle(.white)
                    .background(.black.opacity(0.82), in: .rect(cornerRadius: 6))
                    .position(
                        x: min(DesktopFixture.size.width - 53, max(53, rect.maxX - 45)),
                        y: min(DesktopFixture.size.height - 18, rect.maxY + 20)
                    )
                    .allowsHitTesting(false)
            }
        }
    }

    private var select: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($drag) { value, state, _ in
                if targeting && pending == nil { state = DesktopFixture.region(value) }
            }
            .onEnded { value in
                guard targeting, pending == nil else { return }
                if let rect = DesktopFixture.region(value) {
                    if rect.width >= 8 && rect.height >= 8 { pending = .region(rect) }
                } else if let page = DesktopFixture.hit(value.startLocation) {
                    choose(page)
                }
            }
    }

    private var actions: some View {
        HStack(spacing: 18) {
            if studio.collecting {
                Label(studio.title, systemImage: "doc.text.fill")
                    .foregroundStyle(studio.palette.accent)
                    .lineLimit(1)
                Text("\(studio.report.count)").monospacedDigit()
            } else {
                Button("Start Report", systemImage: "doc.badge.plus") {
                    studio.startReport()
                    activate()
                }
                .buttonStyle(.plain)
            }
            if targeting {
                Button("Cancel") { cancel() }.keyboardShortcut(.cancelAction)
                Menu {
                    ForEach(Shot.Page.allCases, id: \.self) { page in
                        Button(page.rawValue) { choose(page) }
                    }
                } label: {
                    Label("Capture Screenshot", systemImage: "viewfinder")
                } primaryAction: {
                    choose(hover ?? .checkout)
                }
                .fixedSize()
                .disabled(pending != nil)
            } else {
                Button("Capture Screenshot", systemImage: "viewfinder") { activate() }
                    .primaryAction(studio.palette)
            }
        }
        .frame(height: 32)
    }

    private func choose(_ page: Shot.Page) {
        hover = page
        targeting = true
        pending = .window(page)
    }

    private func activate() {
        hover = studio.sample
        withAnimation(reduce ? nil : .easeOut(duration: 0.14)) { targeting = true }
    }

    private func cancel() {
        pending = nil
        withAnimation(reduce ? nil : .easeOut(duration: 0.14)) { targeting = false }
    }
}
