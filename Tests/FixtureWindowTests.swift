#if DEBUG
    import AppKit
    import Testing

    @testable import BetterMacScreenshot

    struct FixtureWindowTests {
        @Test("Compact QA frames share the usable lower-left corner, including on offset screens")
        func placement() {
            let screen = CGRect(x: -1720, y: -420, width: 1600, height: 930)
            let layout = FixtureWindows(visible: screen)
            #expect(layout.inbox == CGRect(x: -1720, y: -420, width: 780, height: 630))
            #expect(layout.receiver == CGRect(x: -932, y: -420, width: 284, height: 180))
            #expect(!layout.inbox.intersects(layout.receiver))
        }

        @Test("The drop target stays accessible on small displays")
        func compact() {
            for size in [CGSize(width: 978, height: 640), CGSize(width: 800, height: 708)] {
                let screen = CGRect(origin: CGPoint(x: 87, y: 44), size: size)
                let layout = FixtureWindows(visible: screen)
                #expect(screen.contains(layout.inbox))
                #expect(screen.contains(layout.receiver))
                #expect(layout.inbox.origin == screen.origin)
                #expect(!layout.inbox.intersects(layout.receiver))
                #expect(layout.inbox.width >= 760 && layout.inbox.height >= 550)
                #expect(layout.receiver.width >= 210 && layout.receiver.height >= 150)
            }
            let small = CGRect(x: 33, y: 45, width: 800, height: 600)
            let fallback = FixtureWindows(visible: small)
            #expect(small.contains(fallback.inbox))
            #expect(small.contains(fallback.receiver))
            #expect(fallback.receiver.minY > fallback.inbox.minY + 80)
            #expect(fallback.receiver.maxY < fallback.inbox.maxY - 80)
        }

        @Test("QA defaults to Light and only switches on an explicit Dark argument")
        func appearance() {
            #expect(FixtureWindows.appearance(for: []) == .aqua)
            #expect(FixtureWindows.appearance(for: ["--sample-editor"]) == .aqua)
            #expect(FixtureWindows.appearance(for: ["--dark", "--welcome"]) == .darkAqua)
            #expect(FixtureWindows.appearance(for: ["--reject", "--dark"]) == .darkAqua)
        }
    }
#endif
