#if DEBUG
    import Foundation

    struct RecordingOptions: Codable, Equatable {
        var microphone = true
        var system = false
        var cursor = true
        var clicks = false
        var countdown = 0

        static func load(_ defaults: UserDefaults) -> Self {
            guard let data = defaults.data(forKey: "demo.audioAndVideo"),
                let options = try? JSONDecoder().decode(Self.self, from: data),
                [0, 3, 5].contains(options.countdown)
            else { return Self() }
            return options
        }

        func save(_ defaults: UserDefaults) {
            defaults.set(try? JSONEncoder().encode(self), forKey: "demo.audioAndVideo")
        }
    }

    struct DemoScene: Equatable {
        enum Source: String, CaseIterable {
            case screen = "Screen"
            case region = "Region"
            case window = "Window"
        }
        static let bounds = CGRect(x: 0, y: 0, width: 960, height: 560)
        var source = Source.window
        var window = CGRect(x: 152, y: 64, width: 656, height: 432)
        var region = CGRect(x: 124, y: 128, width: 708, height: 346)
        var fee = false
        var selection: CGRect {
            switch source {
            case .screen: Self.bounds
            case .region: region
            case .window: window
            }
        }

        var hint: String {
            switch source {
            case .screen: "Entire practice screen · Drag the checkout by its title bar."
            case .window: "River Checkout · Audio can include other windows from the same app."
            case .region: "Drag to move or resize the region. Cropping the picture doesn’t isolate sound."
            }
        }

        mutating func drag(from start: CGPoint, to point: CGPoint) {
            let deltaX = even(point.x - start.x)
            let deltaY = even(point.y - start.y)
            if source != .region {
                if window.contains(start), start.y <= window.minY + 54 { window = move(window, deltaX, deltaY) }
            } else if hypot(start.x - region.maxX, start.y - region.maxY) < 30 {
                region.size.width = min(960 - region.minX, max(80, region.width + deltaX))
                region.size.height = min(560 - region.minY, max(60, region.height + deltaY))
            } else if region.contains(start) {
                region = move(region, deltaX, deltaY)
            } else {
                let left = max(0, min(880, even(min(point.x, start.x))))
                let top = max(0, min(500, even(min(point.y, start.y))))
                region = CGRect(
                    x: left, y: top, width: min(960 - left, max(80, abs(deltaX))),
                    height: min(560 - top, max(60, abs(deltaY))))
            }
        }

        private func even(_ value: CGFloat) -> CGFloat { (value / 2).rounded() * 2 }

        private func move(_ rect: CGRect, _ deltaX: CGFloat, _ deltaY: CGFloat) -> CGRect {
            CGRect(
                x: min(960 - rect.width, max(0, rect.minX + deltaX)),
                y: min(560 - rect.height, max(0, rect.minY + deltaY)),
                width: rect.width, height: rect.height)
        }
    }
#endif
