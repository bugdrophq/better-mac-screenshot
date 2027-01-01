# Recording prototype

This branch contains an offline Debug experiment. The app has no recording controls yet.
The experiment uses generated pixels and PCM values. It never requests camera, microphone
or screen access. It has no connection to the screenshot library.

## Local checks

Use the repository's pinned tools and a Mac with Xcode. Run from the repository root.

```sh
make project
xcodebuild -quiet -project BetterMacScreenshot.xcodeproj -scheme BetterMacScreenshot \
  -configuration Debug -destination "platform=macOS,arch=$(uname -m)" \
  -derivedDataPath .build/recording test \
  -only-testing:BetterMacScreenshotTests/RecordingModelTests \
  -only-testing:BetterMacScreenshotTests/RecordingStoreTests \
  -only-testing:BetterMacScreenshotTests/RecordingWriterTests
```

The longer check starts two child processes in a disposable directory.

```sh
mkdir -p .build
xcrun swiftc -D DEBUG -swift-version 6 -warnings-as-errors -target "$(uname -m)-apple-macos15.0" \
  App/Recording/Recording{Project,Mark,Store,Writer,Audio}.swift Tests/RecordingFixture.swift QA/RecordingRecovery.swift -o .build/recording-recovery
.build/recording-recovery
```

The first child records a minute of generated frames, commits the segment and exits
midway through writing the next one. Exit 87 is intentional. The second child reopens
the committed segment, adds one second, saves an edit and checks the original digests.
It also checks that recreating an empty library cannot resurrect a stale project.
The parent removes the temporary files.

## What the tests establish

- Source time omits pauses. Cuts hide events inside the removed interval. A mask that
  overlaps even one tick of a retained frame applies to the whole frame.
- The store takes an explicit private root. An atomic pointer selects a verified
  manifest. Unknown or corrupt data stops the read. Staged files stay unreferenced.
  A stale revision cannot overwrite a newer one.
- The writer accepts serial video and audio calls on a worker thread. The fixture
  writes 96 × 64 H.264 frames at 30 fps with optional 44.1 and 48 kHz PCM tracks.
  The reader checks frame stripes, timestamps, sample values and silence during
  missing or disabled input. All media stays local.

## Limits

This is a proof for short synthetic MOV segments. It assumes a trusted private directory,
cooperating writers and a single producer. It verifies files on each read. Production
capture will need bounded buffering, scratch cleanup, performance tests and separate
validation of live clocks. The process test covers application exit. Power loss and
hardware faults remain untested. The timeline represents edits. Rendering redacted
exports and mixing audio are later work.
