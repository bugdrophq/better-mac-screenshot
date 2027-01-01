#if DEBUG
    import Foundation

    enum RecordingError: Error, Equatable {
        case unsupportedVersion, invalidProject, invalidTime
    }

    /// Time in the original recording excludes pauses. Cuts do not change source coordinates.
    struct RecordingSpan: Codable, Equatable {
        let start: Int64
        let end: Int64

        func isValid(through duration: Int64) -> Bool {
            start >= 0 && start < end && end <= duration
        }

        func overlaps(_ other: Self) -> Bool {
            start < other.end && other.start < end
        }
    }

    struct RecordingSegment: Codable, Equatable {
        enum Track: String, Codable {
            case video, microphone, system
        }

        let id: UUID
        let width: Int
        let height: Int
        let duration: Int64
        // In media track order. A silent audio track still has a role.
        let tracks: [Track]

        var isValid: Bool {
            width > 0 && height > 0 && duration > 0 && tracks.contains(.video)
                && Set(tracks).count == tracks.count
        }
    }

    struct RecordingEdits: Codable, Equatable {
        var cuts: [RecordingSpan] = []
        var mutes: [RecordingSpan] = []
        var marks: [RecordingMark]?
    }

    struct RecordingProject: Codable, Equatable {
        // Integral ticks per sample at 44.1 and 48 kHz, and per frame at 30 and 30000/1001 fps.
        static let timescale: Int32 = 35_280_000
        var version: Int = 1
        let id: UUID
        let revision: UUID
        let segments: [RecordingSegment]
        var edits = RecordingEdits()

        func timeline() throws -> RecordingTimeline {
            guard version == 1 || version == 2 else { throw RecordingError.unsupportedVersion }
            guard !segments.isEmpty, Set(segments.map(\.id)).count == segments.count else {
                throw RecordingError.invalidProject
            }
            var duration: Int64 = 0
            for segment in segments {
                let (total, overflow) = duration.addingReportingOverflow(segment.duration)
                guard segment.isValid, !overflow else { throw RecordingError.invalidProject }
                duration = total
            }
            if let marks = edits.marks {
                guard version == 2, Set(marks.map(\.id)).count == marks.count,
                    marks.allSatisfy({ $0.valid(through: duration) })
                else { throw RecordingError.invalidProject }
            }
            return try RecordingTimeline(sourceDuration: duration, edits: edits)
        }
    }

    struct RecordingTimeline {
        let kept: [RecordingSpan]
        let duration: Int64
        let mutes: [RecordingSpan]

        init(sourceDuration: Int64, edits: RecordingEdits) throws {
            try Self.validate(edits.cuts, through: sourceDuration)
            try Self.validate(edits.mutes, through: sourceDuration)
            var start: Int64 = 0
            var ranges: [RecordingSpan] = []
            for cut in edits.cuts {
                if start < cut.start { ranges.append(RecordingSpan(start: start, end: cut.start)) }
                start = cut.end
            }
            if start < sourceDuration { ranges.append(RecordingSpan(start: start, end: sourceDuration)) }
            guard !ranges.isEmpty else { throw RecordingError.invalidTime }
            kept = ranges
            duration = ranges.reduce(0) { $0 + ($1.end - $1.start) }
            mutes = edits.mutes
        }

        private static func validate(_ spans: [RecordingSpan], through duration: Int64) throws {
            var previousEnd: Int64 = 0
            for span in spans {
                guard span.start >= previousEnd, span.isValid(through: duration) else {
                    throw RecordingError.invalidTime
                }
                previousEnd = span.end
            }
        }

        /// All spans are half-open. A pin in a cut stays in source metadata but has no playback time.
        func playbackTime(forSource time: Int64) -> Int64? {
            var elapsed: Int64 = 0
            for span in kept {
                if time < span.start { return nil }
                if time < span.end { return elapsed + (time - span.start) }
                elapsed += span.end - span.start
            }
            return nil
        }

        func sourceTime(forPlayback time: Int64) -> Int64? {
            guard time >= 0, time < duration else { return nil }
            var remaining = time
            for span in kept {
                if remaining < span.end - span.start { return span.start + remaining }
                remaining -= span.end - span.start
            }
            return nil
        }

        /// Use actual frame intervals. Protect the full frame even for a one-tick overlap.
        func needsMask(frame: RecordingSpan, mask: RecordingSpan) -> Bool {
            frame.overlaps(mask) && kept.contains { $0.overlaps(frame) }
        }
    }
#endif
