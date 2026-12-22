# MVP acceptance checklist

Use the [offline QA build](../QA/README.md) with a fresh session and the local receiver.
Keep test results local. Record the revision, appearance, display scale and which checks were simulated.

## Capture and annotate

- [ ] With capture access denied, verify the shelf stays usable and the inbox remains unchanged.
- [ ] Relaunch with `--sample-capture`. Invoke the displayed shortcut with the inbox focused and again from the receiver. Cancel selection with Escape and discard an edit. Neither creates an item.
- [ ] Alternate five windows and five regions. Verify Orbit, a pinned shelf returning after Save, and keyboard focus returning to the receiver when capture started there.
- [ ] Add two numbered pins. Use Return, type, press Escape and move a pin with arrows and Shift–arrow. Check that arrows in text move the caret. Draw a stroke, arrow and rectangle, undo and redo, zoom, resize and reopen. Verify alignment with the same image details.
- [ ] Preview with and without comments. Check the exported PNG dimensions and the test pasteboard. Ordinary annotations leave the underlying content in the library. Do not use them to hide sensitive data.

## Assemble and deliver

- [ ] Start a report before capture, stop collecting, then build another from selected shots. Relaunch and check membership. Reorder, review and compare page numbers and comments.
- [ ] Move an exported folder and open its Markdown offline. Check each relative image link. Edit a linked item and delete another. Review the updated reports and confirm earlier exports are unchanged.
- [ ] Drag PNG and PDF attachments to the receiver. Check delayed reopening, refusal, a drag back to the source and a successful retry. A pinned shelf stays open. A successful drop dismisses an unpinned shelf.
- [ ] Check the minimum window in light and dark appearance. Inspect accessible selection, positions, comment counts, shortcut availability and retry controls. Run `make check` for store failure, retry, export and rendering regressions.
- [ ] Quit both QA tools and clean the session using its original UUID.

## Separate live checks

The fixture cannot verify live ScreenCaptureKit permission transitions, actual screen pixels or cross-display placement. Check these separately on an authorized Mac with synthetic targets, including mixed display scales. Verify spoken VoiceOver output, system Reduce Motion and any intended third-party drop destinations separately. Record untested items as open.
