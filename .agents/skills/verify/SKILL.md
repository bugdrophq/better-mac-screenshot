---
name: verify
description: Verify user-visible changes in the built Better Screenshot Mac app. Use for requested product verification or authorized hands-on acceptance with isolated synthetic fixtures.
---

# Verify Better Screenshot

Choose the affected journey, its strongest realistic failure and nearby behavior from the
[acceptance checklist](../../../docs/acceptance.md). State the expected results. Identify the
exact revision, local changes, build and authorized interactions before starting. Reuse
existing automated results for that revision. Leave general CI checks to the delivery workflow.

## Set up the desktop

Use **Light mode** for testing, screenshots, demos and visual assets. Verify both the window
chrome and the fixture content before visual work. A light sample alone cannot confirm the
app's appearance. Use temporary app or fixture settings and leave macOS settings unchanged.
Run required Dark mode compatibility checks separately and restore Light mode afterward.

Place every window you open at the **bottom left** of the display's usable area, clear of
the Dock. Set its position before showing it when possible. Otherwise move it immediately
after opening, before interacting. Repeat for the receiver, additional windows and relaunches.
Keep windows compact and fully visible without covering the user's work. Never rearrange
the user's windows. If a window cannot be placed safely, pause that interaction and report it.

## Isolate the session

Follow the [offline QA instructions](../../../QA/README.md). When authorized, use
`scripts/qa build` for the fixture-only app and receiver. Use a fresh `id=$(uuidgen)` per
independent session. Keep that UUID across restarts. Run one QA session at a time across
worktrees. Quit only your own instances before relaunching or cleaning up.

| Entry point | Purpose |
| --- | --- |
| `scripts/qa run "$id" --welcome` | First run with simulated denial. Repeat with the same flags to check persistence. |
| `scripts/qa run "$id" --welcome --sample-capture` | First run with simulated access |
| `scripts/qa run "$id" --sample-editor` | Deterministic editable checkout |
| `scripts/qa run "$id" --sample-capture` | Synthetic window and region selection |
| `scripts/qa run "$id"` | Reopen the disposable library, bypassing Welcome |
| `scripts/qa receiver "$id"` | Offline delivery. Append `--reject` to exercise refusal. |

Confirm **Test Inbox · Synthetic only** and, when used, **QA · Offline Receiver**. Verify the
store and temporary export destination before writing or deleting. A separate build directory
does not isolate the library. Never automate the normal app or seed, clear or migrate a personal
inbox. If isolation is unavailable, use the in-memory playground or an injected test store for
applicable checks and report the main-app gap.

Use computer control only within the approved scope. Run sequentially and confirm the active
app and window before input. Preserve unsaved work and other sessions. In an existing browser
session, reuse one temporary tab and close it afterward. Use only synthetic windows and the
fixture pasteboard. Leave system settings and permissions unchanged during offline QA.

## Exercise the relevant journeys

Drive the controls, type, drag and inspect visible results. Check persisted state and exported
files independently of success messages.

- **Onboarding.** Exercise denial, recovery, Skip and replay. Approval alone must not start
  selection. Save and reopen practice in memory. Verify no inbox item, report addition or export.
- **Capture.** Verify the signed build and shortcut owner. The app and playground have separate
  grants and can compete for shortcuts. Invoke the displayed chord from the inbox and receiver.
  The app defaults to Control–Shift–4 and QA adds Option.
  Observe the selector, press Escape and separately discard an edit. Check focus returns and
  neither action adds an item. Registration alone proves only that the chord was reserved.
- **Editor and storage.** Pin two known details, type notes and try arrows, rectangles and
  freehand. Check selection, keyboard focus, undo, redo, resize, zoom and pan. Save, relaunch
  and verify alignment with the same pixels. Check save retry, date grouping and linked edits
  and deletion in the disposable library. Ordinary marks leave original pixels intact.
- **Reports.** Give three shots distinct notes. Reorder two, exclude the third and check
  membership, numbering and order after relaunch. Removing a link must preserve the source.
- **PNG.** Verify dimensions, rendered marks, comment opt-in and style changes against the
  final saved or copied result. Dragged PNGs must omit comment text.
- **PDF and Markdown.** Compare delivery with reviewed order and notes. Refuse a drop, retry
  with the accepting receiver and verify delayed reopening and page count. Move the exported
  folder and open every relative image link offline. Confirm only selected shots appear.

For UI changes, check narrow windows, keyboard access, VoiceOver labels and reduced motion
with local fixtures where possible. Record the observed appearance, display scales
and arrangements. Reuse existing regression coverage for failures unsafe to induce through
the UI. Distinguish automated assertions from observed interactions.

## Keep live checks separate

Respect limits on screen observation, capture and evidence. Require specific authorization
for new permission prompts, resets or disruptive restarts. Reserve real capture, permission
transitions, native destination panels and external sharing for separately authorized checks.
QA writes directly to the session directory, so it cannot verify native save panel cancellation.
For approved live capture, use synthetic targets only. Cancel if unrelated content could enter
the frame. Check a window and region, Orbit, cancellation, Save, Discard and focus return.
Never upload artifacts without approval.

## Recover, clean up and report

Reproduce the first failure and record the steps without private content. When authorized,
fix the cause, rebuild, repeat the interaction and recheck affected behavior. Otherwise report
the finding and leave the reproduction steps available.

Quit both of your QA tools before `scripts/qa clean "$id"` for each session. Retain its UUID
until cleanup succeeds. Remove only test-owned data, restore temporary changes and leave the agreed
build running if requested. Never clear an entire container.

Lead with the main finding. Record the exact build, expected and observed results, retries,
cleanup and any blocked or untested checks. Separate synthetic and live observations. Keep
evidence local and sanitized. Under `autonomous-work`, reuse its handoff record.
