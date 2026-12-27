# Screenshot feedback on macOS

Someone reviewing a Mac app should be able to point out several problems, keep
testing, and hand a colleague one report that makes sense without a meeting.
A single screenshot should also be useful on its own.

## The shortest useful session

1. Press a configurable shortcut. Drag a region or click a window. Escape cancels.
2. The image opens immediately with annotation tools visible. Click to place a
   numbered pin and type a comment. Add an arrow, draw or mark a rectangle.
   Undo is available while editing.
3. Save to the local inbox and return focus to the previous app. Repeat as
   needed. No naming, project selection, or report setup is required.
4. Select captures in the inbox, choose **Create Report**, give it a title,
   and reorder the captures. Alternatively, choose **Start Report** before
   capturing and **Stop** when finished. Each image has its own numbered comment list.
5. Review exactly what the recipient will see. Export a folder with a Markdown
   report and the referenced PNGs, or save one annotated PNG.

## Interaction decisions to test

- Keep the editor near the selection when possible. A large capture or a second
  display should never put the toolbar or comment field offscreen.
- Anchor pins to image coordinates so they stay attached across zoom, Retina
  scaling, and export. Keep text beside the image in the report. Clicking a
  pin focuses its comment and vice versa. Offer keyboard access to every tool.
- Group the inbox by date. Support reopening, multi-selection, and deletion.
  Only captures made with this app go there. Creating a report never moves the
  source captures. Warn before deleting a capture used in a report.
- Use visible Save and Discard actions. Escape exits the active tool first and
  asks before discarding edits. Keep sharing separate from saving.

## Delivery order

| Milestone | Acceptance check |
| --- | --- |
| Capture and inbox | Take a region and a window capture, restart, reopen both, and delete one. Cancel and denied permission leave no files. |
| Editor | Add two pins, an arrow and a rectangle. Resize and reopen. Pins still point to the same pixels and comments remain editable. |
| Reports | Reorder two screenshots. Open the exported Markdown offline in another folder. Relative image paths resolve, pin numbers match the comments, and only reviewed images are present. |

**Early feasibility experiment.** Explore selecting individual controls, inspired
by BugDrop's web element picker. Hover to outline a control, move up to a parent,
then click to capture. Try native controls, a browser, and a custom-drawn view.
macOS Accessibility may expose different bounds or no usable element. Offer
manual selection whenever that happens. Ship region and window capture
independently of this experiment.

## Privacy and scope

- Request screen recording access at first capture. Explain denial and offer a
  route to System Settings. Only request Accessibility for optional control
  selection. Never request microphone access.
- Keep captures local. Do not monitor the Desktop, log pixels or comments, or
  upload anything. Use synthetic fixtures in tests and public issues.
- The original MVP stores the PNG and editable annotations locally on Save.
  Keep undo history in memory. Drawing over a secret does not remove it.
- The [permanent redaction extension](../README.md#permanent-redaction) replaces
  covered pixels in the saved screenshot and every linked report on confirmation.
  For a new capture, allow a flattened redacted PNG without an inbox save.
  Check the rendered file, comments and report titles before sharing.
- Defer voice integrations, OCR, search, hosted sharing, and direct GitHub or
  coding-agent delivery. A person can already hand off the exported folder.
  Any future publishing feature should display the destination owner, repository,
  visibility and attachments and require explicit confirmation.
