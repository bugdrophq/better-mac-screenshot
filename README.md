# Better Screenshot by BugDrop

Capture a window, pin a comment to the problem and keep testing. Send one
annotated PNG or turn a set of screenshots into an ordered QA report.

**macOS 15 or later** · [Beta notes](docs/releases/v0.1.0-beta.3.md) ·
[Send feedback](#send-feedback) · [Build from source](#run-locally) · [MIT license](LICENSE)

## Install the beta

Upgrading from the **BugDrop** beta? Quit BugDrop first, back up your library
and move `BugDrop.app` out of Applications. Keep the old app for rollback.
Both versions use the same inbox. Run only one at a time and leave the app
container in place. If the inbox looks empty, quit and check which copy you opened.

1. Check [Releases](https://github.com/bugdrophq/better-mac-screenshot/releases)
   for **v0.1.0-beta.3**. Once published, download `BetterScreenshot.dmg` under
   **Assets**. To verify it, download `BetterScreenshot.dmg.sha256` to the same
   folder and run `shasum -a 256 -c BetterScreenshot.dmg.sha256` there.
   If verification fails, stop and download both files again.
2. Open the disk image in Finder. Drag **Better Screenshot** into
   **Applications**, or copy and paste it there in Finder.
3. Eject the disk image and open **Better Screenshot** from **Applications**.
   Use that installed copy each time you grant access or reopen the app.

## First run

- **Try a sample** works without recording permission. Select the checkout,
  place a pin and leave a comment. Choose **Save sample** and **Try the shelf**.
  Drag into the practice draft or choose **Attach screenshot**. The sample
  stays in memory until you finish practice or quit.
- **Enable capture** asks macOS for permission to take screenshots. If needed,
  turn on Better Screenshot in **System Settings → Privacy & Security →
  [Screen & System Audio Recording](https://support.apple.com/guide/mac-help/mchld6aa7d23/mac)**.
  Return and choose **Check Again** or reopen the installed app if macOS asks.
  Choose **Continue** to open the inbox.
- **Skip for now** opens the inbox without the tour or tips. Choose **Show
  Welcome** from the app or menu bar menu to revisit it when the inbox is idle.
  Existing users go straight to their library.

If the permission prompt repeats, quit all copies, eject the disk image and
reopen the app from Applications. If the app is missing from Settings after
a previous request, **Request Again** is available once on a new launch.

## Privacy and beta limits

- Screenshots and comments stay in the local inbox on your Mac. Better Screenshot
  takes still images and records no audio. It does not upload your library.
  Check the destination before you copy, drag or export a file.
- **Beta 3 keeps the original screenshot.** Drawing over a secret leaves the
  original pixels in the inbox. Keep sensitive details out of the capture.
- In builds with [Redact](#permanent-redaction), **Save & Redact** permanently
  replaces the covered pixels. Ordinary drawing tools leave them intact.
  Check comments, report titles and earlier copies separately.
- Keep a region on one display. The universal build includes Apple silicon and
  Intel code. We have tested on Apple silicon only.

## Send feedback

[Open a GitHub issue](https://github.com/bugdrophq/better-mac-screenshot/issues/new)
with your app version, macOS version, Mac chip, steps to reproduce, expected
result and what happened. Issues are public. Use a sample or a mock screen
and leave out personal data, private screenshots and credentials.

## Try the inbox

1. Choose **Capture Screenshot** or press **Control–Shift–4 (⌃⇧4)**. Use the keyboard button at
   the bottom of the inbox to change the shortcut. On first use, choose
   **Request Access** and enable Better Screenshot in System Settings.
   If macOS asks you to relaunch, reopen the same build.
2. Click a window or drag a region on one display. Escape cancels. Add pins
   and notes, arrows, strokes or rectangles, then press **⌘S**. Captures begun
   from another app return you there after Save or Discard.
3. Open the inbox from the menu bar. Double-click a thumbnail or select it
   and press Return to edit. Command-click to toggle items, Shift-click for
   a range and use **⌘Delete** to request deletion.
4. Choose **Start Report** before capturing or **Create Report** with a
   selection. **Stop** pauses collection. In **Reports**, open a draft and
   choose **Resume** to collect again. Collection starts paused after relaunch.

Saved screenshots and notes stay in the app's sandbox under Application
Support/BetterMacScreenshot. Reports reference the same captures. Edits apply
to every linked draft. Deleting a capture removes it from all drafts.
Exported copies are independent of later edits and deletions.

## Share from the shelf

Press **Control–Shift–5 (⌃⇧5)** or choose **Show Shelf** from the menu bar. Move the
shelf by its grip. Pin it for repeated drops. Click a screenshot to select it in
the inbox or drag it into an app that accepts PNG files. An accepted drop closes
the unpinned shelf. The inbox also offers **Drag PNG** for a single selection.
These PNGs contain visible marks and numbered pins. For the comment text, use
the editor’s **Include comments** option or share a report.

By default, a new save shows a thumbnail for six seconds. Drag the image, click
to open the shelf, or dismiss it with ×. Hovering or dragging pauses dismissal.
A pinned shelf stays open if access is denied and returns after Save, Discard
or Escape, even with thumbnails off. Re-editing an existing screenshot stays quiet.
In Settings or the inbox keyboard popover, switch off **Show thumbnail after
saving** to keep the shelf available on demand. Set, disable or restore each
shortcut independently. If a combination is taken, use another one.

To share a report, choose **Review → Preview PDF**. Inspect the pages, then use the
**Drag PDF** handle to attach the file. You can also choose **Done**, leave Review
and open the shelf. The latest previewed PDF stays available for this session.
Changing the title, order, membership or a linked screenshot requires a fresh
preview. The existing **Export Report…** action still creates the Markdown folder.

Each drag offers a separate, flattened copy. PNG filenames use a fresh identifier for each transfer. The app schedules accepted copies for
cleanup after ten minutes and checks for leftovers on launch. Keep a permanent
copy via export or a drop into a folder. Dropping into another app hands control
of the file to that app. Check your destination before releasing the mouse.

## Assemble a report

Select a draft in **Reports**. Open **Report Actions** (•••) beside
its title to rename or delete the draft. Deleting a draft keeps its screenshots,
other reports and exported copies. Deleting the active draft stops collection.
**Add** shows screenshots that are still available to include. New additions
follow the existing images in capture order.

Click a row to select it. Double-click the row or the large screenshot to edit it.
You can also press Return or click **Edit**. Drag a thumbnail up or down,
or use **⌘[** and **⌘]** to move the selected image earlier or later.

**Remove from Report** (⌘Delete) leaves the screenshot in the inbox and any
other drafts. **Delete** in the inbox removes the source after confirmation.
Check **Adding to** before capturing. Browsing a different report keeps the
current collection destination until you choose **Resume** or **Stop**.

## Review and export a report

Choose **Review** to see the ordered screenshots and numbered comments. Each
image starts at pin 1. **Edit** returns to the linked capture. Review again
after saving changes. Choose **Export Report…** (⌘E) and select a parent
directory. The app creates a new folder named after the report and adds a
number if the name is taken. Move or send the entire folder together.

- `report.md` contains the title, screenshot headings and comments.
- `images/001.png`, `images/002.png` and subsequent images are flattened,
  full-resolution copies of the reviewed annotations. Links are relative.
- A failed export leaves the draft available for retry. A changed draft needs
  a new review. Exported folders are independent copies.

## Permanent redaction

This feature is available when you build from this source. Beta 3 does not include it.

Choose **Redact** (X with the canvas focused). Drag over private details or press
Return to add a black rectangle at the center. Use Select to move a rectangle
or drag a corner. The redaction menu lets you select overlapping rectangles
and choose a corner for keyboard resizing. Arrow keys move one source pixel,
or ten with Shift. Zoom in to check the edges. If the gesture is interrupted,
draw a new rectangle or cancel the interrupted action before saving.

If a mark touches a redaction, move or remove the entire mark. Moving a pin
keeps its note. Removing a pin deletes its note. Undo and Redo are available
until Save. Review any remaining comments and report titles separately.

**Save & Redact** replaces the covered pixels in the saved screenshot and all
linked reports. You can still edit the remaining annotations. Removing them
cannot reveal the original pixels. Earlier copies, accepted drops, clipboard
contents and backups may still contain the original. This does not guarantee
forensic erasure. Discard before saving leaves the saved screenshot unchanged.
If a save cannot be verified, choose **Check Again** to confirm which version
was saved.

For a new capture, **Export Redacted PNG…** saves a flattened file without
adding to the inbox or clipboard. Discard afterward to keep only the file.
A reopened screenshot must be saved before sharing the redaction.

## Edit and export

Click to place a pin and type a note. Open the comments sidebar to review notes
together. In Pin or Select mode, click a pin to focus its comment. The sidebar
also lets you jump to a pin.

Choose the pencil (D) to draw over existing annotations. Click for a dot, or
drag for a stroke. Each stroke has its own undo step. The sample and number
beside the rectangle show the current color and width in image pixels.
Switch to **Select** (V) to move a stroke or change its style.

| Control | Action |
| --- | --- |
| V / P / A / D / R | Select, pin, arrow, draw or rectangle while the canvas has focus |
| X | Redact in builds with permanent redaction |
| Return on the canvas | Add a centered rectangle in Redact mode, otherwise edit the selected pin or add one at the center |
| Escape in a comment | Finish the comment and return to the canvas |
| Arrow keys / Shift + arrow | Move the selected pin or redaction, or adjust a selected corner, by 1 or 10 source pixels |
| Drag a selected mark or handle | Move or resize it |
| Delete | Remove the selection |
| ⌘Z / ⇧⌘Z | Undo or redo |
| Pinch, scroll or hold Space and drag | Zoom or pan |
| ⌘0 / ⌘1 | Fit or show one image pixel per display pixel |
| ⌘E | Preview the annotated PNG |
| ⌘S | Save editable changes in the inbox |

Choose **Export PNG…** to copy or save a flattened image. Each preview starts
with comment text off. The PNG keeps the full source resolution regardless of
editor zoom. If a pin has text, turn on **Include comments** to add numbered
callouts in the margins.

- **Feedback Card** adds a title, comment count and tinted frame. Type a title
  in the preview or keep “Screenshot feedback”.
- **Clean Image** keeps the callouts and omits the card header and tint.
- Choose **Settings → Comment style** to change the default from Feedback Card.
  Changing styles inside the preview applies only to that export.

Use **Auto**, **Left**, **Right** or **Both** to arrange the margins. Drag a
comment across the center of the image to switch sides. Drag vertically to
reorder it. You can also click a comment and use the arrow keys. Pin numbers
stay attached to the original details. Some connector lines disappear when
space is tight or the lines would cross. **Reset positions** restores automatic
placement. Check the preview before sharing, especially with long notes.

Closing the preview discards its title and layout adjustments. Export creates
no new inbox item and leaves the editable screenshot and linked reports alone.
Shelf and inbox PNG drags still omit comment text. Reports keep their own
numbered notes alongside the images.

For automated UI checks use the [dedicated offline QA build](QA/README.md).
It requires a test session on every launch, even after a crash. Use synthetic targets only.
See the [MVP acceptance checklist](docs/acceptance.md) for end-to-end verification.

## Distribution builds

Release keeps the original `dev.bugdrop.BetterMacScreenshot` identifier and inbox path.
Debug is **Better Screenshot Dev** with a separate sandbox and permissions. Your earlier Debug inbox
stays with the original identifier. A new Debug build starts with its own empty inbox.
Both products build as `Better Screenshot.app` in separate folders. Keep development builds out of
Applications and quit the other instance before testing shared shortcuts.

The app icon uses the [BugDrop mark](https://bugdrop.dev/icon.svg) with Coral as the
default and Emerald for the dark icon appearance. Older systems use the default icon.

Run `python3 -B scripts/distribution/archive.py v0.1.0-beta.1 1 .build/rehearsal` from the repo
for a local ad hoc universal archive. Supply a new output directory each time. This checks
version, build, identity, resources and minimum OS on both slices without tagging or publishing.
Run `make distribution-tests` for the offline packaging tests.

## Run locally

Use a Mac with full Xcode selected as the active developer directory. The app
targets macOS 15 and uses Swift 6 language mode.

```sh
git clone https://github.com/bugdrophq/better-mac-screenshot.git
cd better-mac-screenshot
make setup
make open
```

The checked-in Xcode project also opens directly from a fresh clone. Choose
the BetterMacScreenshot scheme and run it on My Mac. XcodeGen generates the
project from [project.yml](project.yml). After changing targets, settings or
source file paths, run `make project` and commit the regenerated project and
shared scheme alongside the changes.

The separate BugDropPlayground scheme uses in-memory examples. Quit it before
testing the same global shortcut in the main app. macOS grants screen recording
access separately to each app. To keep a consistent identity across local Debug
builds, `Config/LocalSigning.xcconfig` optionally includes the Git-ignored
`Playground.local.xcconfig` for the app, its hosted tests and the playground.
Keep local signing details out of version control.

`make setup` installs checksum-verified development tools under `.tools/`,
generates the project and sets this clone's Git hooks path to `.githooks`.
Review the [hooks](.githooks) first if you already use a custom hooks path.
Run setup once per clone and again when tool versions change.

## Development

| Command | Purpose |
| --- | --- |
| `make format` | Apply Xcode's swift-format to app and test sources |
| `make lint` | Check formatting and run SwiftLint in strict mode |
| `make test` | Run Swift Testing in Debug |
| `make release` | Build a clean, locally signed Release app |
| `make dead-code` | Build Release and fail on unused production declarations |
| `make check` | Run lint, tests, Release build and dead-code analysis |

Pre-commit checks staged whitespace, formatting and lint. Pre-push runs
`make check` on each distinct outgoing commit tip in a temporary directory.
GitHub Actions repeats the checks for pull requests and pushes to main.

See the [MVP plan](docs/mvp.md) for product scope and [Contributing](CONTRIBUTING.md)
for SwiftUI conventions, limits and how to investigate unused code.

## Release operators

See [distribution and recovery](docs/distribution.md) for an offline DMG rehearsal,
protected notarized QA, version tags, draft verification and the fresh-install checklist.
The distribution workflow is opt-in. Publishing remains a manual decision.

## License and branding

Better Screenshot is free and open source under the [MIT License](LICENSE).
You can use it at work, modify it and sell your own version. Retain the
copyright and permission notices when distributing it.

If you publish a modified version, choose your own name and icon. See the
[branding policy](BRANDING.md) for names, logos, artwork and third-party notices.
