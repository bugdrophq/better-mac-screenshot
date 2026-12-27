# MVP acceptance checklist

Use the [offline QA build](../QA/README.md) with a fresh session and the local receiver.
Keep test results local. Record the revision, appearance, display scale and which checks were simulated.

## Upgrade from BugDrop

Use two separate checkouts with their own `scripts/qa build` outputs. Build the earlier
BugDrop QA and the renamed Better Screenshot QA under the same macOS user. Use one fresh
UUID throughout. Run each command from the corresponding checkout.

- [ ] Start the old build with `scripts/qa run "$id" --sample-editor`. Add a pin, save,
  create a report and change the capture shortcut. Disable thumbnails and choose Clean Image.
  Quit the app.
- [ ] Run the new build with `scripts/qa run "$id" --welcome`. Expect the inbox directly,
  one saved item, the same report and pin, and all three changed preferences. Replay Show
  Welcome and inspect About. Check the product name and smaller byline. Verify the QA
  suffix in Settings and in simulated access recovery.
- [ ] With the new QA app still running, try `scripts/qa run "$id"` in the old checkout.
  Expect a nonzero exit and only the original session. This guard applies to QA builds.
- [ ] Edit the pin in the new build, save and quit. Relaunch the old QA build with the same
  UUID and verify the updated pin in its report and the same settings. Quit, then clean
  just this session with `scripts/qa clean "$id"` in the new checkout.

Check the [signed upgrade](distribution.md#installation-acceptance) separately before rollout.

## First run

- [ ] Start the QA app with `--welcome` and a new UUID. Restart during Welcome. Verify Skip persists and **Show Welcome** replays it.
- [ ] Try simulated denial, Check Again, relaunch, Request Again and simulated approval. Verify no selection starts on its own. Existing inboxes and draft-only libraries bypass automatic setup.
- [ ] With a fresh UUID and `--welcome --sample-capture`, choose Continue and replay Welcome. Verify **Skip for now** remains available with access granted. Press Escape, relaunch and check that the pin and shelf tips stay hidden.
- [ ] Try a sample with a report already collecting. Check close confirmation, save, reopen, practice drag and keyboard attachment. Verify no PNG export, real shelf update, report addition or inbox item.
- [ ] With another new UUID and `--welcome --sample-capture`, continue and capture from the receiver. Verify the active shortcuts, Pin hint, thumbnail and return of focus. Repeat after relaunch. Check disabled shortcuts, thumbnails off and a pinned shelf.
- [ ] Repeat at 760 × 510 in both appearances. Check accessible controls, dismissal and reduced motion. Clean each UUID.

## Capture and annotate

- [ ] With capture access denied, verify the shelf stays usable and the inbox remains unchanged.
- [ ] Relaunch with `--sample-capture`. Invoke the displayed shortcut with the inbox focused and again from the receiver. Cancel selection with Escape and discard an edit. Neither creates an item.
- [ ] Alternate five windows and five regions. Verify Orbit, a pinned shelf returning after Save, and keyboard focus returning to the receiver when capture started there.
- [ ] Add two numbered pins. Use Return, type, press Escape and move a pin with arrows and Shift–arrow. Check that arrows in text move the caret. Draw a stroke, arrow and rectangle, undo and redo, zoom, resize and reopen. Verify alignment with the same image details.
- [ ] Preview with and without comments. Check the exported PNG dimensions and the test pasteboard. Ordinary annotations leave the underlying content in the library. Do not use them to hide sensitive data.

## Permanent redaction

Use synthetic secrets and compare the files with the [independent checker](../QA/README.md).
Run native file panels and real capture only in an authorized, isolated build.

- [ ] With two visibly different screenshots, select A, then B without clearing the selection.
  Press Return and verify B opens. Save a redaction, relaunch and check only B changed.
  Reverse the order, repeat in a report and compare with clicking Edit.
- [ ] Draw a mask across an arrow and a numbered pin. Repeat in reverse order. Confirm
  Save and export stay blocked until all overlapping items are resolved. Move the arrow,
  remove the pin and note, then undo and redo. Check the remaining comments and numbers.
- [ ] Interrupt a resize by switching away, then click the unchanged mask. Save and
  export must stay blocked until a new rectangle is drawn or the interruption is cancelled.
- [ ] Link one capture to two reports. Cancel permanent Save, then retry and confirm the
  link count. Reopen both reports after relaunch. Remove the remaining marks and verify
  the black pixels remain. Inspect thumbnails, pasted pixels, dragged files, embedded PDF
  images and Markdown links. No older pending transfer should still be available.
- [ ] Try a new capture with **Export Redacted PNG…**. Cancel the panel, retry, then
  discard. Expect one sanitized file and no new inbox item. Repeat with Save and expect
  exactly one new item. A reopened image must be saved before sharing a redaction.
- [ ] Exercise failed readback and restart recovery in storage tests. If recovery cannot
  verify a save, both Discard and Quit must warn that the saved version is unknown.

## Export comment callouts

- [ ] Open PNG Preview with three notes. Confirm **Include comments** starts off. Enable it and check the Feedback Card title, count, margin notes and corresponding numbered pins.
- [ ] Edit the title, drag between sides and reorder vertically. Click a note and move it twice using the keyboard. Verify focus, numbering and Reset positions. Check both appearances and a narrow image with long multilingual notes.
- [ ] Switch styles and turn comments off during rendering. Confirm Copy and Save only use the displayed result. Check cancellation, retry after a failed write, and full-resolution source alignment.
- [ ] Choose Clean Image in Settings, restart the same QA session and opt in again. Check the header is absent. Override the style in one preview. Reopen and verify Clean Image persists while the temporary title and positions disappear.
- [ ] Verify a PNG drag omits comment text after a card export. Report images should retain their original size with each note represented once in report text.

## Assemble and deliver

- [ ] Start a report before capture, stop collecting, then build another from selected shots. Relaunch and check membership. Reorder, review and compare page numbers and comments.
- [ ] With A selected, double-click B in a report. Verify B opens and stays selected after
  Discard. Double-click the large image, then save and verify only B changed. Double-clicking
  a comment or blank space must leave the editor closed. Drag B above A, then double-click
  each row and verify its identity. Check single-click, Return, Edit and Add still work.
- [ ] Move an exported folder and open its Markdown offline. Check each relative image link. Edit a linked item and delete another. Review the updated reports and confirm earlier exports are unchanged.
- [ ] Drag PNG and PDF attachments to the receiver. Check delayed reopening, refusal, a drag back to the source and a successful retry. A pinned shelf stays open. A successful drop dismisses an unpinned shelf.
- [ ] Check the minimum window in light and dark appearance. Inspect accessible selection, positions, comment counts, shortcut availability and retry controls. Run `make check` for store failure, retry, export and rendering regressions.
- [ ] Quit both QA tools and clean the session using its original UUID.

## Separate live checks

The fixture cannot verify live ScreenCaptureKit permission transitions, actual screen pixels or cross-display placement. Check these separately on an authorized Mac with synthetic targets, including mixed display scales. Verify spoken VoiceOver output, system Reduce Motion and any intended third-party drop destinations separately. Record untested items as open.
