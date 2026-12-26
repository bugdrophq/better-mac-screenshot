# Offline Mac QA

From the repository root, build both local tools with Xcode and run one session at a time.

```sh
scripts/qa build
id=$(uuidgen)
scripts/qa receiver "$id"
scripts/qa run "$id" --sample-editor
```

Each tool uses the display under the pointer when it opens or reopens. Keep the pointer on the
same display for both launches to group the windows at the bottom left of the usable area.
The receiver sits beside the inbox or above it on narrow displays. If neither layout fits,
the receiver overlaps the side of the inbox to leave the bottom toolbar accessible.

Both tools use Light without changing system preferences.
For a separate Dark compatibility check, put `--dark` immediately after the UUID on each launch,
for example `scripts/qa run "$id" --dark --welcome` and `scripts/qa receiver "$id" --dark --reject`.
The synthetic checkout image itself stays light in either mode.

Check for **Test Inbox · Synthetic only** and **QA · Offline Receiver** before interacting. Never automate the normal app. The fixture-only Debug build has its own sandbox, exits without a UUID and simulates denied recording access. It uses session-specific preferences, pasteboard, inbox, exports and transfer files. A different app may still own the global shortcuts. Quit competing builds only when safe.

Save the sample, quit the test app and run `scripts/qa run "$id"` to reopen the same temporary inbox. Drag a prepared attachment to the receiver. Look for **Drop accepted** followed by **Reopened** and the expected dimensions or page count. Quit the receiver first. Relaunching it with `--reject` exercises refusal.

Quit both tools before running `scripts/qa clean "$id"`. Cleanup runs inside the QA sandbox and removes only that session. Keep the UUID until cleanup succeeds. Never clear an entire app container or change system permissions for this test.

## First launch

Use a fresh UUID with `scripts/qa run "$id" --welcome` to include first-run detection.
Relaunch with the same arguments to check persistence. Append `--sample-capture` for simulated
capture access. Without that flag, **Enable capture** simulates denial. **Simulate approval**
changes only the current QA process. Relaunch with both flags to simulate a grant across restart.
The ordinary QA commands bypass Welcome so editor fixtures remain independent.

## Capture simulation

Run `scripts/qa run "$id" --sample-capture` while the receiver is running. The QA defaults add Option to the usual capture and shelf shortcuts. Check availability in the inbox, then click the receiver’s text field immediately before pressing the shortcut. Verify focus returns there after Escape, Discard or Save. Control–Option–Shift–4 selects a synthetic checkout window or region. The QA binary replaces real window enumeration and screen capture with generated imagery. This tests Orbit, editing, focus and shelf recovery without granting recording permission. It does not verify live ScreenCaptureKit behavior. Omit the flag to test denial.

## Compare closed rollback snapshots

Use only private, disposable synthetic libraries. Prepare two distinct snapshot directories.
Each needs a full closed `BetterMacScreenshot/` directory (including hidden external storage,
SQLite sidecars and `Inbox.store`) and a `Preferences.plist` copy of the app preference domain.
Seed a commented shot, a second shot, an ordered report and custom shortcuts. Quit normally
and wait for preferences to settle before copying. Never point this at a live container.

Run `scripts/compare-rollback --self-test` to exercise the comparator locally. For the actual
rehearsal use `scripts/compare-rollback "$before" "$restored"` from a trusted checkout.
It builds a temporary reader using the current app models and opens scratch copies. It compares
image bytes, decoded marks and pins, capture metadata, ordered membership, report metadata
and app-managed preferences. Ignore unrelated macOS preferences. Results contain counts only.
A nonzero status, including an unreadable snapshot or missing multi-image report, stops acceptance.

1. Verify the previous signed DMG and back up the prior synthetic state. Restore a **copy**
   into an isolated test account, launch the previous signed app, quit and compare with the backup.
2. Separately, save changes with the candidate. Check the old signed app against a **disposable
   copy** of that newer state. Reopen the images and report, quit and compare with the pre-launch
   snapshot of the newer state. If incompatible, preserve the original and prepare a forward fix.

A match checks equality using this checkout's reader. It cannot prove that either signed app
actually launched, or that permission or offline installation works. Record those checks privately.
