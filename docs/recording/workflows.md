# Better Screenshot · Screen recording discovery

31 December 2026 · Workflow decisions recorded · [Proposed implementation and test plan](README.md) · [Feasibility evidence](feasibility.md)

**Goal** — Show a sequence of events once. Give the recipient a short video, a few annotated screenshots, or both. Someone reading the screenshots should understand the issue without playing the recording.

**Owner direction** — Explore display, region and window recording, microphone narration, live markup and numbered pins, editable annotations after Stop, cuts, manual redaction and saving individually selected frames as screenshots. Exclude automatic sensitive-content tracking. The remaining choices below are proposals.

## A walkthrough to test

A tester notices that shipping is listed as free but the checkout total includes a fee. They record the checkout window, point to the promise, reproduce the mismatch, and show the result. They want to remove a wait and hide a customer email before sharing.

| Recorded time | User action | After removing 00:08–00:15 |
|---|---|---|
| 00:03 | Mark the delivery line and bookmark the moment | 00:03 · Delivery shows Free |
| 00:08–00:15 | Wait for checkout to load | Removed from playback |
| 00:18 | Pin the unexpected fee and explain it aloud | 00:11 · A fee appears |
| 00:24 | Show the final total | 00:17 · Total includes the fee |

The author can pause at 00:03, 00:11 and 00:17 in the edited clip and choose Save Frame as Screenshot at each point. Those three screenshots can go into an existing report. Without an explicit save, the recording produces zero screenshots.

## 1 · Before recording

**Approved · 31 December 2026** — Screenshot and Recording each have a dedicated shortcut. Either opens the capture interface in its corresponding mode. Users can switch modes from that interface before capture.

**Proposed details** — Keep the existing screenshot shortcut intact. Add Record Screen beside Capture Screenshot in the inbox and menu bar. Make the recording shortcut configurable. Reuse the familiar highlight and drag gestures.

| Choice | What the user does | What the recording includes | Interruption to test |
|---|---|---|---|
| Screen | Choose one display and confirm its outline | Everything visible on that display except recorder controls | Disconnecting the display pauses recording. Never switch displays silently. |
| Region | Drag a rectangle, then reposition or resize it | The fixed area, including anything that crosses into it | Moving the target out leaves it outside the recording. Warn about overlapping windows. |
| Window | Click a highlighted window and confirm its name | Only that window, following its movement | Check resize, minimization, closure and separate popovers. Pause if the target is unavailable or coordinates become unreliable. |

**Approved · 31 December 2026** — Selecting a screen, window or region leaves the recorder ready. Recording requires an explicit press of Record after selection. If a countdown is enabled, pressing Record starts the countdown.

**Approved · 31 December 2026** — Include independent Microphone and System Audio controls in the floating toolbar from the first recording release. Microphone starts on and System Audio starts off. Users can choose either source, both or neither.

**Approved audio behavior · 31 December 2026** — Let the author switch the microphone and system audio independently during recording. Remember preferred audio settings, show a live microphone level, and allow recording without an unavailable microphone. Pause audio and video together. Keep microphone and system sound on separate tracks in the local project for independent muting in review.

**Approved toolbar defaults · 31 December 2026** — Microphone on, System Audio off, Show Cursor on, Highlight Clicks off and Countdown off. Countdown choices are Off, 3 seconds and 5 seconds. Remember all five preferences for future recordings.

**Proposed layout** — Show the target outline and a compact toolbar with Record, Microphone, System Audio, Show Cursor, Highlight Clicks, Countdown and Cancel. Escape before start leaves no draft. Keep recordings local. If a workflow crosses windows, explain that Screen or Region may work better. Test whether users understand the difference without a tutorial.

## 2 · During recording

**Approved behavior · 31 December 2026** — Start in Interact. When the user switches to Annotate, keep that mode active across marks, pins and tool changes. Only an explicit switch back to Interact restores input to the recorded app. Switching modes leaves recording running.

**Revised decision on narration and pins · 31 December 2026** — Use microphone narration for spoken explanations. Numbered pins mark a position and time, even with the microphone off. Keep pins editable after recording. Defer [written video comments](backlog.md#written-video-comments) across live capture, review and MP4 export. Screenshots saved from frames retain the usual screenshot commenting tools.

**Revised decision · 31 December 2026** — Only the user selects screenshots from a recording. No automatic suggestions or preselected frames. Pins point out visible details. Bookmarks help the author navigate. Neither creates a screenshot, selects a frame for export or adds anything to a summary.

**Approved visibility · 31 December 2026** — Use a short, configurable fade when returning to Interact. Keep annotations editable in review.

**Proposed timing** — Keep marks fully visible while annotating. Restore input immediately on switching to Interact and fade the marks smoothly over one second by default, with no extra delay. Match the fade in playback and export. Redaction masks remain fully opaque throughout their selected time ranges.

**Proposed controls** — Show Interact and Annotate side by side with the active mode highlighted. Escape cancels an unfinished edit first. With no edit in progress, Escape switches to Interact. Keep the floating toolbar outside the recorded video. Show elapsed time, recording state, Microphone, System Audio, Pause and Stop. Stopping opens review. Paused time is excluded from the clip.

| Intent | Proposed action | Expected result |
|---|---|---|
| Highlight something while the app keeps moving | Choose an arrow, rectangle or pen and draw | The mark appears immediately. The underlying app receives no accidental click. The same tool stays active for the next mark. |
| Flag an instant without breaking the demonstration | Tap Bookmark | Save a timeline location for later navigation without pausing or marking the image. |
| Point out a detail | Choose Pin and click a location | Place a numbered pin at that time and position. Recording continues without opening a text field. The pin works with the microphone on or off. |
| Explain a detail aloud | Narrate while pointing to the issue | The explanation stays in the audio. Selecting the pin during review jumps to that moment. |
| Refine a mark already placed | Choose Select in Annotate and click the mark | Move, resize or remove it. Undo reverses the last edit. Live selection never activates the control beneath it. |
| Call out a button or field | Draw a rectangle around the detail | The rectangle stays at the drawn position if the page scrolls. |

Pausing stops video and both audio sources. The app being demonstrated can keep changing. Test a transient error message, an animation and a page that changes during a pause. Let the author extend a frozen frame in review when viewers need more reading time.

**Approved live tools · 31 December 2026** — Use the familiar screenshot tools during recording. Draw freehand, add arrows, draw rectangles and drop numbered pins. Select applies only to the author’s annotations. Defer automatic detection of interface elements and snapping to their boundaries.

## 3 · After recording

Open a player with a timeline showing pins and bookmarks. Clicking a pin or bookmark seeks to its time. The author can finish and export the entire video without encountering a screenshot selection step. Save the editable project locally. Sharing creates a separate rendered copy.

| Refinement | Feasibility and proposed behavior |
|---|---|
| Trim and cut | Drag either end to trim or select a section in the middle and remove it. Defer automatic dead-space removal. A stationary screen may contain important narration. |
| Refine markup | Keep the source video clean. Store each mark’s geometry, style and visible time range separately. Move, resize, recolor, shorten, extend, delete or add marks on a paused frame. Permit moving or replacing a freehand stroke before exploring point-by-point editing. |
| Refine numbered pins | Move a pin, adjust its timing and duration, or remove it. Preview the result alongside the narration. |
| Manual redaction | Pause, choose Redact and draw a black rectangle. Choose Entire Recording, From This Point Forward or Custom Time Range. Adjust the range on the timeline and preview the first and last covered frames. Multiple masks may overlap. If content moves, split the interval and reposition the mask manually. No automatic tracking. |
| Save a screenshot from the recording | Show Save Frame as Screenshot beside playback controls. Pause and scrub or step to the exact frame. Save only on an explicit click. Open the redacted still with the existing screenshot tools and offer the usual inbox and report actions. |

**Approved annotation refinement · 31 December 2026** — Pause at any frame to add arrows, rectangles, freehand marks and pins. Move, resize, recolor or delete marks. Reposition or remove numbered pins. Selecting an annotation highlights its interval on the timeline. Drag either end to change its timing and preview the result during playback. Keep the default one-second fade for ordinary annotations. Defer advanced animation and motion tracking.

**Approved timeline editing · 31 December 2026** — Trim either end, cut selected sections, mute audio over a range without removing video, and undo or redo any edit. Preserve the original recording. Keep audio, marks, pins and bookmarks synchronized with the edited timeline. Defer automatic dead-space removal.

**Review reminder** — Visual masks leave speech and system sounds audible. Preview the result before sharing.

**What a cut does** — Keep each edit tied to its original frame. Recalculate playback timestamps after cuts. A mark that crosses a cut appears only on the retained portions. Flag pins and moments removed by a cut instead of silently moving them to unrelated footage. Undo restores their associations. Review both sides of every cut that intersects a mask.

**Approved redaction · 31 December 2026** — Keep the original recording and editable masks in the local project, including after Save. Omit a permanent local redaction command. Explain that the local source still contains the unredacted footage. Masks stay fully opaque throughout their selected intervals and never fade. Permanently replace covered pixels in the rendered MP4, individually saved frames and report images. Existing screenshot redaction behavior stays unchanged.

Render opaque masks into every affected output frame before generating stills, thumbnails, posters, reports or shared video. Rebuild linked previews when masks change. Check narration, system audio, filenames and any separate screenshot notes for sensitive information. Block export on an unresolved mask, stale preview or rendering failure. Verify the decoded output and transitions with synthetic secrets, including one-frame exposures. Previously exported copies cannot be recalled.

### How Save would work

**Proposed design for validation** — The author reopens a local project. The recipient receives a rendered MP4. Both represent the same saved edit.

1. **Record.** Capture the clean video and enabled audio sources locally. Exclude the annotation surface and toolbar from the video stream. Record each annotation as data with a stable ID, tool, coordinates relative to the captured image, style and source timestamps. Store the points of a stroke or the endpoints of an arrow. Record a mask as an opaque rectangle and a time interval. It has no fade.
2. **Edit.** Keep the draft changes separate from the source. Use the same rendering rules for the preview, stills and export. While scrubbing, draw the active masks on each preview frame before displaying it. Hide an outdated preview until a current masked frame is ready. A draft can be moved, resized or undone. It has not erased the original pixels.
3. **Save the project.** Commit a revision containing the edit instructions and references to the local media. Retain the source for future edits. Show that the project is saved even if MP4 preparation is still underway. Make clear that the local original contains unredacted footage.
4. **Build a new MP4 in the background.** Map each output frame to its retained source time after cuts. Apply opaque masks to source pixels before scaling or filtering. Draw active marks and pins, then enforce full mask coverage on the final frame. Encode only the resulting frames into a fresh video track. Mix only the intended audio after cuts and mutes. Exclude original tracks, editable objects and unredacted posters. A redaction does not mute spoken information.
5. **Release the current render for sharing.** Only make a completed output available if it matches the latest saved revision and no newer pending change invalidates it. Block outdated files, failed renders and unsafe previews. Reopening the project still allows edits. Saving again generates a new copy. Files already shared cannot be recalled.

**Worked example** — At 30 frames per second, a mask active from 00:10 up to but excluding 00:14 covers 120 frames in an uncut constant-rate clip. An arrow visible from 00:11 to 00:13 appears alongside it. In the preview, shortening the arrow changes its timing immediately. On save the renderer writes black pixels over the protected area on every covered frame, even when the arrow fades. Actual timing should follow frame presentation intervals, including frames that straddle a boundary. The MP4 has no removable mask.

Apple’s [AVFoundation custom video compositor](https://developer.apple.com/documentation/AVFoundation/AVVideoCompositing) supports processing frames for playback, image generation and export. Prototype the shared renderer with a synthetic secret and decode the finished MP4 to verify every affected frame, cut boundary, retained track and thumbnail. Check for edge leakage after compression and scaling. This design has not yet been implemented or tested.

## 4 · Inbox and Shelf

**Approved organization · 31 December 2026** — Screenshots and recordings share one Inbox and Shelf. Filter the Inbox by All, Screenshots or Recordings. Show a play icon and duration on recording thumbnails in both places. Double-click a screenshot to open the screenshot editor or a recording to reopen the video editor. Keep the editable recording locally with its annotations, cuts and redactions. A frame saved as a screenshot appears under Screenshots.

**Approved sharing behavior · 31 December 2026** — Automatically prepare an MP4 in the background after each recording save. Use the same finished file for Save Video and drag-and-drop from the Inbox or Shelf. Sharing remains a user action.

**Approved export behavior · 31 December 2026** — The MP4 matches playback of the saved edit, including annotation timing and fades, numbered pins, audio, cuts and opaque redactions. Make changes in the editor before saving. There are no separate export settings. Editor controls and timeline bookmarks stay out of the video.

**Proposed progress and retry** — Show Preparing video in the Inbox and Shelf until the current revision is ready. Block sharing of stale renders as soon as editing changes the output. A newer save supersedes any earlier render. If preparation fails, offer Retry and keep the original private.

## 5 · What the recipient gets

- **Screenshots only** — Save individual frames, annotate them and share them individually or through the existing report workflow.
- **Video only** — A rendered MP4 matching the saved preview. The editable source stays local.
- **Both** — Share the rendered video and independently selected screenshots as separate outputs.

**Approved scope · 31 December 2026** — Include Save Frame as Screenshot in the first recording release. Reuse the existing screenshot editor, inbox and reports. Apply active redactions permanently to each saved still. Later edits to a recording cannot update copies already saved independently. The dedicated [summary builder](backlog.md#recording-summary-builder) is deferred.

## What is verified and what needs a prototype

The inspected [main revision](https://github.com/bugdrophq/better-mac-screenshot/tree/d0b63523e0c04f27f869beb65fb87f11bbe4cb20) uses [ScreenCaptureKit for individual window and region images](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/App/Shared/Capture/LiveCapture.swift). [Shot](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/App/Shared/Editor/Shot.swift) separates pins and marks from image pixels. [Report review](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/App/Reports/ReportReview.swift) already verifies screenshot revisions. These are useful starting points. Continuous capture and a video timeline are new work.

Apple documents [stream capture and file recording](https://developer.apple.com/videos/play/wwdc2024/10088/), [video editing and compositing](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/AVFoundationPG/Articles/03_Editing.html) and [frame extraction](https://developer.apple.com/documentation/avfoundation/avassetimagegenerator). [App Review guideline 2.5.14](https://developer.apple.com/app-store/review/guidelines/#software-requirements) calls for explicit consent and a clear recording indication. None of these sources establishes that the proposed interactions work together in this app.

### Discovery checklist

- [x] **Entry** — Dedicated shortcuts and mode switching in the capture interface approved.
- [x] **Start** — Explicit Record action after target selection approved.
- [x] **Audio** — Include an on/off control in the floating toolbar from the first recording release.
- [x] **Audio sources** — Independent controls. Microphone on and System Audio off by default.
- [x] **Mute behavior** — Independent live toggles and editable audio tracks, synchronized pause, microphone level and remembered preferences approved.
- [x] **Toolbar** — Remember all five approved settings. Start with microphone and cursor on, system audio, click highlighting and countdown off. Offer 3- and 5-second countdowns.
- [ ] **Before** — Try three tasks. Show a workflow across two apps, isolate a fixed panel, follow a moving window. Can the user predict what will be included?
- [x] **Live markup** — Annotate stays active until the user explicitly switches back to Interact. Test drawing two arrows, switching to a rectangle, then returning to Interact and clicking the target.
- [x] **Visibility** — Short configurable fade on return to Interact. Try a one-second fade and check that the user can click immediately, the playback matches and the marks remain editable.
- [x] **Narration and pins** — Keep editable numbered pins. Use optional narration for explanations. Written video comments are deferred throughout the workflow.
- [x] **Manual frame selection** — No suggestions. Only an explicit user action creates a screenshot. Pins and bookmarks remain independent.
- [x] **Live tools** — Manual screenshot annotations only. Smart selection is deferred.
- [x] **Timeline editing** — Non-destructive trim, cut, range mute, Undo and Redo approved. Preserve synchronization. Automatic dead-space removal deferred.
- [x] **Annotation refinement** — Add or revise annotations on paused frames. Drag timing handles and preview the result during playback.
- [x] **Manual redaction** — Three duration choices, overlapping masks and manual repositioning. Keep masks editable locally and bake them into shared copies and saved frames. No permanent change to the source recording.
- [x] **Summary layout direction** — Retain both Storyboard and Report as design options.
- [x] **Release scope** — Include Save Frame as Screenshot. Defer the dedicated summary builder and its Storyboard and Report layouts.
- [x] **Organization** — Unified Inbox and Shelf, media filters, play icon and duration, double-click to reopen the appropriate editor and local editable recordings.
- [x] **Sharing** — Automatically render the MP4 in the background after each save.
- [ ] **Export check** — Compare preview and MP4 across cuts, audio mutes, pin timing, fades and mask boundaries. Save a new redaction during an earlier render. Verify Save Video and external drops only use the latest finished render, including after a failure and retry.
- [x] **Export visibility** — Match the saved editor preview with no additional export configuration.
- [ ] **Discovery test** — Can a user find the frame action unaided, select an unmarked frame and save just that screenshot? Verify a video with pins and bookmarks produces no screenshots by default.
- [ ] **During** — Try pinning with the microphone on and off. Check clicks, focus, cursor visibility, control exclusion and alignment while moving or resizing a window.
- [ ] **After** — Remove a wait, retime a numbered pin, correct a mark, hide a moving email with two manual masks and undo a cut. Compare playback and exported frames.
- [ ] **Existing reports** — Ask a recipient to explain the checkout error using a report assembled from three individually saved frames. Can they identify the problem, expected result and final state?
- [ ] **Failure cases** — Check permission loss, window closure, display changes, disk exhaustion and interrupted export. Preserve recoverable work and avoid publishing partial files.
- [x] **Phase 0** — Local synthetic testing approved. Revisit delivery scope after the results are available.
