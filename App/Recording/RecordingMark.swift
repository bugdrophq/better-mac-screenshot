#if DEBUG
    import Foundation

    struct RecordingMark: Codable, Identifiable, Equatable {
        enum Tool: String, Codable, CaseIterable {
            case select, arrow, box, pen, pin, bookmark, click

            var icon: String {
                switch self {
                case .select: "cursorarrow"
                case .arrow: "arrow.up.right"
                case .box: "rectangle"
                case .pen: "pencil"
                case .pin: "mappin"
                case .bookmark: "bookmark"
                case .click: "cursorarrow.click"
                }
            }
        }

        static let second = Int64(RecordingProject.timescale)
        var id = UUID()
        let tool: Tool
        let start: Int64
        var points: [CGPoint]
        var number: Int?
        var fadeStart: Int64?
        var fadeTicks: Int64 = second

        func valid(through duration: Int64) -> Bool {
            guard tool != .select, start >= 0, start < duration, (1...2 * Self.second).contains(fadeTicks),
                (fadeStart ?? start) >= start, (fadeStart ?? start) <= duration,
                points.allSatisfy({ (0...1).contains($0.x) && (0...1).contains($0.y) })
            else { return false }
            switch tool {
            case .arrow, .box: return points.count == 2
            case .bookmark: return points.isEmpty
            case .pin: return points.count == 1 && (1...1_000_000).contains(number ?? 0)
            case .click: return points.count == 1
            default: return !points.isEmpty
            }
        }

        func opacity(at time: Int64) -> Double {
            guard time >= start else { return 0 }
            guard let fadeStart, time > fadeStart else { return 1 }
            return max(0, 1 - Double(time - fadeStart) / Double(fadeTicks))
        }

        func hit(_ point: CGPoint, size: CGSize) -> Bool {
            let scaled = points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
            guard let first = scaled.first else { return false }
            let target = CGPoint(x: point.x * size.width, y: point.y * size.height)
            if tool == .box, let last = scaled.last {
                return CGRect(x: first.x, y: first.y, width: last.x - first.x, height: last.y - first.y)
                    .standardized.insetBy(dx: -8, dy: -8).contains(target)
            }
            if hypot(first.x - target.x, first.y - target.y) < 16 { return true }
            return zip(scaled, scaled.dropFirst()).contains { begin, end in
                let deltaX = end.x - begin.x
                let deltaY = end.y - begin.y
                let dot = (target.x - begin.x) * deltaX + (target.y - begin.y) * deltaY
                let fraction = max(0, min(1, dot / max(0.001, deltaX * deltaX + deltaY * deltaY)))
                return hypot(target.x - begin.x - fraction * deltaX, target.y - begin.y - fraction * deltaY) < 12
            }
        }

        func shifted(by delta: CGSize) -> [CGPoint] {
            let horizontal = points.map(\.x)
            let vertical = points.map(\.y)
            let offsetX = min(1 - (horizontal.max() ?? 1), max(-(horizontal.min() ?? 0), delta.width))
            let offsetY = min(1 - (vertical.max() ?? 1), max(-(vertical.min() ?? 0), delta.height))
            return points.map { CGPoint(x: $0.x + offsetX, y: $0.y + offsetY) }
        }
    }
#endif
