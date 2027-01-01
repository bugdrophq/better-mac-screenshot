#if DEBUG
    import Foundation
    import Testing

    @testable import BetterMacScreenshot

    struct RecordingModelTests {
        private func segment(_ duration: Int64, tracks: [RecordingSegment.Track] = [.video]) -> RecordingSegment {
            RecordingSegment(id: UUID(), width: 96, height: 64, duration: duration, tracks: tracks)
        }

        @Test func roundTrip() throws {
            let segments = [segment(13), segment(10, tracks: [.video, .system, .microphone])]
            let project = RecordingProject(id: UUID(), revision: UUID(), segments: segments)
            let bytes = try JSONEncoder().encode(project)
            let copy = try JSONDecoder().decode(RecordingProject.self, from: bytes)
            #expect(copy == project)
            #expect(try copy.timeline().duration == 23)
            #expect(RecordingProject.timescale % 44_100 == 0)
            #expect(RecordingProject.timescale % 48_000 == 0)
            #expect(!copy.segments[0].tracks.contains(.microphone))
            #expect(copy.segments[1].tracks.contains(.microphone))
        }

        @Test func cutsAcrossPause() throws {
            var project = RecordingProject(id: UUID(), revision: UUID(), segments: [segment(13), segment(10)])
            project.edits.cuts = [.init(start: 0, end: 3), .init(start: 11, end: 15), .init(start: 16, end: 20)]
            let timeline = try project.timeline()
            let source: [Int64] = [3, 4, 5, 6, 7, 8, 9, 10, 15, 20, 21, 22]
            #expect(timeline.duration == source.count)
            for (index, time) in source.enumerated() {
                #expect(timeline.sourceTime(forPlayback: Int64(index)) == time)
                #expect(timeline.playbackTime(forSource: time) == Int64(index))
            }
            for pin: Int64 in [-1, 0, 2, 11, 13, 14, 16, 19, 23] {
                #expect(timeline.playbackTime(forSource: pin) == nil)
            }
            #expect(timeline.sourceTime(forPlayback: -1) == nil)
            #expect(timeline.sourceTime(forPlayback: timeline.duration) == nil)
        }

        @Test func irregularFrames() throws {
            let timeline = try RecordingTimeline(sourceDuration: 61, edits: RecordingEdits())
            let mask = RecordingSpan(start: 12, end: 38)
            let times: [Int64] = [0, 4, 12, 13, 37, 54, 61]
            let masked = zip(times, times.dropFirst()).map {
                timeline.needsMask(frame: .init(start: $0, end: $1), mask: mask)
            }
            #expect(masked == [false, false, true, true, true, false])
        }

        @Test func malformed() {
            let item = segment(1)
            let duplicate = segment(3, tracks: [.video, .video])
            let invalid = [segment(1, tracks: []), segment(2, tracks: [.system]), duplicate]
            let cases = [[], [item, item], [segment(.max), item], [segment(0)], [segment(-1)]]
            for list in cases + invalid.map({ [$0] }) {
                let project = RecordingProject(id: UUID(), revision: UUID(), segments: list)
                #expect(throws: RecordingError.invalidProject) { try project.timeline() }
            }
            var future = RecordingProject(id: UUID(), revision: UUID(), segments: [item])
            future.version += 1
            #expect(throws: RecordingError.unsupportedVersion) { try future.timeline() }
        }

        @Test func invalidEdits() {
            let invalid = [RecordingSpan(start: -1, end: 2), .init(start: 2, end: 2), .init(start: 1, end: 21)]
            let overlap = [RecordingSpan(start: 5, end: 12), .init(start: 11, end: 14)]
            for spans in invalid.map({ [$0] }) + [overlap] {
                #expect(throws: RecordingError.invalidTime) {
                    try RecordingTimeline(sourceDuration: 20, edits: RecordingEdits(mutes: spans))
                }
            }
            #expect(throws: RecordingError.invalidTime) {
                try RecordingTimeline(sourceDuration: 1, edits: RecordingEdits(cuts: [.init(start: 0, end: 1)]))
            }
        }
    }
#endif
