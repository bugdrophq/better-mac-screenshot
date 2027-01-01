# Recording prototype

The interactive demo is available only in the offline QA build. It uses a generated
checkout and two synthetic audio signals. It does not access the desktop, microphone,
system sound or personal screenshot library.

## Try it

On a Mac with the repo tools installed, run the following from the repository root.

```sh
make project
scripts/qa build
id=$(uuidgen)
echo "$id"
scripts/qa run "$id" --recording-demo
```

1. In **Test Inbox · Synthetic only**, click **Record Screen**. The window-local
   keys Control–Option–Shift–4, 5 and 6 open Screenshot, Shelf and Recording.
2. Choose Window. Drag the checkout title bar to move it. For Region, drag the
   bottom-right handle to resize, inside to move or outside to draw a new area.
   Press Record. Escape before recording cancels the selection or countdown.
3. Choose Annotate and draw an arrow to Free. Choose Interact and click Continue
   to payment. Place a numbered pin beside the $5 fee. Bookmark another moment.
4. Pause, resume and stop. Press Play or drag the slider. Use the moment buttons
   to find an arrow, pin or bookmark. On a paused frame drag a mark to move it.
   Drag the endpoint of an arrow or box to resize it. Try Undo and Redo.
5. Save Project. Quit, run the same launch command with the same UUID and choose
   Reopen Recording. Playback starts muted. The Sound button plays generated tones.

Only the latest practice project is offered for reopening. Quit before cleaning
the disposable session with `scripts/qa clean "$id"`. Keep its UUID until then.
The practice library is temporary. Review supports moving and deleting existing
marks. Full timeline editing, redaction, MP4 export and real capture remain separate work.

## Local checks

Use the repository's pinned tools and a Mac with Xcode. Run from the repository root.

```sh
make project
xcodebuild -quiet -project BetterMacScreenshot.xcodeproj -scheme BetterMacScreenshot \
  -configuration Debug -destination "platform=macOS,arch=$(uname -m)" \
  -derivedDataPath .build/recording test \
  -only-testing:BetterMacScreenshotTests/RecordingModelTests \
  -only-testing:BetterMacScreenshotTests/RecordingStoreTests \
  -only-testing:BetterMacScreenshotTests/RecordingWriterTests \
  -only-testing:BetterMacScreenshotTests/RecordingDemoTests \
  -only-testing:BetterMacScreenshotTests/RecordingSetupTests \
  -only-testing:BetterMacScreenshotTests/RecordingPumpTests \
  -only-testing:BetterMacScreenshotTests/RecordingInkTests \
  -only-testing:BetterMacScreenshotTests/RecordingReviewTests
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
