# Better Screenshot · Screen recording implementation and test plan

31 December 2026 · Phase 0 approved · Later phases proposed · [Workflow decisions](workflows.md) · [Source and Apple evidence](feasibility.md) · [Backlog](backlog.md)

**Scope** — Start with Phase 0 only. Prove audio synchronization, private capture and reliable redaction before investing in the editor. The current screenshot release remains independent. No release date or version number is assumed.

**What success looks like** — Record a checkout window, explain a surprise charge, draw an arrow and place a numbered pin. Remove the wait, silence a spoken detail, mask an email, save one chosen screenshot and drag the finished MP4 to another app. Reopen the recording, change the arrow and repeat. The old export remains independent. The new output must never expose the original email or muted audio.

### Scope agreed

| Remember these five choices | First use |
|---|---|
| Microphone | On, subject to permission and a usable input |
| System Audio | Off |
| Show Cursor | On |
| Highlight Clicks | Off |
| Countdown | Off, with 3 and 5 seconds available |

Show actual availability and effective sound sources before Record. Preferences may express intent but cannot grant access. For a window, warn that sound can include the app’s other windows. For a region, explain that a visual crop does not isolate sound. [Apple describes app-level audio filtering](https://developer.apple.com/videos/play/wwdc2022/10155/).

Keep the existing screenshot shortcut and add a dedicated recording shortcut with mode switching. Require Record after selection. Keep Annotate active until Interact. Default to a one-second adjustable fade on return. Preserve editable marks, numbered pins, bookmarks and separate audio tracks. Keep the project local. Save prepares a shareable MP4 automatically. Individual screenshots require Save Frame as Screenshot. Defer written video comments, automatic summaries, the summary builder, control recognition, tracking and automatic dead-time removal. Keep the original editable. No command permanently redacts the local source.

## Phase 0 · Feasibility before product work

**Approved scope** — Run a disposable local prototype with synthetic tests only. Return evidence for a go, revise or stop decision. No product PR, live microphone access, release signing, upload or submission is included in this step. A successful synthetic run is a prerequisite for a later device check.

- [ ] **Generate a known input.** Use fictional checkout frames with frame IDs, one-frame secrets, a moving box and two distinct synthetic audio signals synchronized to flashes. Include long static intervals, irregular sample spacing and different audio rates. No desktop or device capture.
- [ ] **Write and reopen.** Feed separate video, microphone and system sample streams into a local writer. Pause repeatedly, disable each input independently, start each input late, interrupt writing and reopen. Inspect timestamps and both source tracks. No samples from disabled intervals may be retained. Leave silence in an enabled clip when one source is off. Exclude paused time from all tracks.
- [ ] **Edit and render.** Cut through a mark and across a mask boundary. Mute one track, retain the other and export a fresh MP4. Create a still and thumbnail from that same edit. Decode every output frame and audio channel independently. Confirm that changing the editable source produces a new revision. Force a second save while the first render is still running.
- [ ] **Report separately.** Return a reproducible test command, sanitized fixture manifest, expected versus actual timestamps, audio leakage checks, frame comparisons, resource measurements and unresolved platform risks. Stop for review before product integration.

**Proposed pass criteria** — On a ten-minute 30 fps synthetic test with ten pauses, sync stays within one output frame of the intended reference at each marker. No missing masked frame, source image in an output track, recoverable muted test signal, stale delivery or duplicated still. Decode lossy output with clear test patterns and a documented compression tolerance. Reject even one readable secret. Keep the machine test open until the real capture path is exercised.

## Phase 1 · Isolated device proof

After Phase 0 passes, verify the target and available permissions on the dedicated test Mac. Use a separate signed test identity and synthetic library. Test only authorized inputs. Confirm the presence of a suitable microphone or synthetic audio device. Never record ambient audio or unrelated desktop content. If an input or permission is missing, record that specific gap and run unaffected tests.

- [ ] **Capture.** One display, a fixed region and a moving window. Verify cursor on, click highlights off, both enabled, and cursor hidden with click highlights enabled. Check that operating the toolbar leaves no stray click highlights. Verify identity, pixel geometry and pointer options. Exclude recorder controls and overlays from the raw video. Verify the annotation is drawn exactly once in playback. Test switching apps, window resize, minimization, closure and display changes. Pause on target ambiguity without switching sources. Confirm a pause stops collection from all enabled inputs.
- [ ] **Audio.** Exercise all four microphone and system sound combinations with approved sound sources. Capture two windows from one app and one from another. Compare what the UI promises to decoded audio. Test switching inputs, denial, unplugging, interrupted capture and retry. Inspect stored tracks before export and the final mix afterward.
- [ ] **Compatibility.** Begin on the available Apple silicon Mac mini. Follow with macOS 15, Intel and mixed 1×/2× displays before claiming coverage. Measure frame loss, drift, peak memory, space per minute and export time on a short clip plus an extended run. Agree on limits from the measurements.
- [ ] **Exit.** Verify closure of streams, overlays and temporary apps, shortcut release, fixture removal and original data integrity. A platform mismatch, private capture, missing mask, audio leak or stale share blocks progression. Preserve reproducible synthetic failures and return a revised recommendation.

## Phases 2–5 · Proposed PR sequence

Each branch starts from refreshed main after its predecessor merges and targets main. Use a separate checkout. Keep recording unavailable to customers through integration. Stop at the previous phase if its tests fail. For each merged change, use a reviewed revert if needed and preserve existing libraries and projects. This sequence is a proposal for later approval.

| Phase and branch | Change | Required evidence and recovery |
|---|---|---|
| 2A · `codex/recording-projects` | Separate versioned project directory with immutable media, timeline, labeled audio tracks and revision IDs. Add a synthetic reader and writer. | Test reopening, disk full, crash between media and metadata commits, unsupported versions and an old screenshot library. Atomic revision switch. Preserve the last valid project on failure. |
| 2B · `codex/recording-entry` | Dedicated shortcut, mode switch, source selection, five preferences, countdown and explicit start in the isolated build. | Test every shortcut pair, custom and disabled keys, repeated launch, cancellation and denied access. Keep screenshot and sample flows independent of the microphone. Disable the new action without overwriting prior settings. |
| 2C · `codex/recording-streams` | Separate recorder lifecycle, stable source coordinates, real sample writer, audio level, live toggles, pause, resume, stop and recoverable drafts. | Repeat device proof against the integrated build. Reject late callbacks. On loss of a source, close the current segment and offer a clear recovery choice. Preserve completed segments. |
| 3A · `codex/recording-markup` | Persistent Interact and Annotate modes, manual marks, pins, bookmarks and fade. Store tool geometry and source times separately. | Draw several marks, change tools, resume interaction immediately, undo and resize. Check input routing, a stationary scene and no duplicate graphics. Hide the overlay on interruption. |
| 3B · `codex/recording-editor` | Timeline, per-track mutes, trims, cuts, retiming, undo and redo. Use one edit map for playback and export. | Remove a middle wait, split an interval, undo and reopen. Preserve locations and time alignment. Flag removed pins and bookmarks without moving them to unrelated frames. Discard restores the saved revision. |
| 4A · `codex/recording-redaction` | Opaque timed masks, preview, thumbnails and MP4 compositor. Render a new video track and intended audio mix. | Test overlapping masks, entire clip, from here and custom ranges, manual repositioning, fractional edges, scaling, cut boundaries and variable frame timing. Block output if a mask or frame is uncertain. |
| 4B · `codex/recording-stills` | Save Frame as Screenshot through the same protected renderer. Create a new screenshot from the exact chosen frame. | Pins and bookmarks create zero screenshots automatically. One explicit save yields one independent still. Verify no missing or duplicated marks, usable screenshot comments and reports, and no source attachment. Cancel or retry safely. |
| 5A · `codex/recording-library` | Unified Inbox and Shelf, type filters, durations, playback icons, correct editor dispatch and separate report membership. | Exercise mixed selections and deletion, filtered views and recording-only restart. Offer Save Frame for screenshot reports. Never silently omit clips. Revert the UI without migrating the existing screenshot database. |
| 5B · `codex/recording-sharing` | Background MP4 on Save, progress, retry, Save Video and file-backed drag delivery. Every derivative carries its project revision. | Race rapid saves, stale panels, delayed drops, cancellation, restart and deletion. Revoke stale transfers before delivery. Test the latest MP4 independently. On failure, keep the project and disable sharing until retry succeeds. |
| 5C · `codex/recording-release-readiness` | Reconcile usage descriptions, narrow entitlements, archive validators, privacy manifest, onboarding, support, policy, reviewer notes and both distribution variants. | Check effective signed entitlements per architecture, missing or extra key failures, permissions and the full regression matrix. Keep recording gated until verification. Coordinate any public copy and availability changes separately. |

## Cross-cutting tests and safeguards

- [ ] **Settings and consent.** Test first launch, relaunch with all five values changed, 3- and 5-second countdown cancellation, shortcut collisions, and a saved microphone preference with revoked permission. Verify visible recording status until stop, no recording before explicit start and no audio in screenshots or practice.
- [ ] **Edit safety.** Live mute excludes the source from capture. Post-recording mute preserves the original and removes that range from the shared mix. Test each source alone and together. Masking an image cannot silence narration.
- [ ] **Private outputs.** Apply masks before resizing and enforce opaque coverage on the final frame. Include any frame whose display interval intersects the protected range. Keep controls out of the render. Check every derivative, including posters, cached thumbnails, stills, delayed transfers and reports. Use a sentinel that changes between frames. Inspect decoded video, track inventory, audio and metadata independently.
- [ ] **Race and recovery.** Invalidate sharing when output-changing edits begin. Publish a finished render only if its revision is still current. Test out-of-order completion, killed processes, temporary-file cleanup, active drags and low storage. Never substitute an older export or source. Preexisting copies remain independent. Verify reopening the previous app against a disposable library copy.
- [ ] **Regression.** Retain CaptureFlow, Shortcut, Welcome, Practice, Editor, RedactionStorage, PixelRedaction, Revision, InboxStore, ReportReview, ReportPDF, DeliveryGuard, Shelf and Transfer coverage. Run the existing synthetic screenshot journey through PNG, PDF, Markdown and the offline receiver. Keep fixture-only CI free of real microphone, screen or accessibility access.
- [ ] **Each PR.** Review the full diff and staged changes. Run focused Swift and distribution tests, regenerate the project and verify no drift, run `make check`, build BugDropPlayground for shared changes and extend offline QA. Use the PR review toolkit with independent reviewers. Fix and retest findings. Monitor Quality, CodeQL and queue checks on the final candidate, then verify main after merge. Preserve each result in the run log.
- [ ] **Device acceptance.** Use the dedicated test Mac for device checks. Place test windows bottom left, use temporary Light appearance and test Dark separately. Run one synthetic session at a time. Preserve personal windows, settings and clipboard. For any same-identity test, first verify backup and isolation, then restore and verify the original application, inbox, transfers, preferences and launch resolution.
- [ ] **Release boundary.** Recheck macOS 15 availability, both architectures and packaging. Reconcile the site, Store privacy answers and docs with what actually ships. Obtain separate approval for release operations. No tags, uploads, automated delivery changes or App Review actions are part of this plan.

## Product choice before Phase 4B

**Recommendation** — Save the frame exactly as shown. Make existing arrows and numbered pins part of the still image, alongside permanent redactions. Let the user add new editable screenshot markup. The video project keeps its editable originals. This preserves textless pins through the existing screenshot and report pipeline. Test duplicate numbering if a user adds new screenshot pins. A design that retains editable video marks on the still requires a mapping for pin identity, numbering and timing.

## Run log

| Step | Status | Evidence or next owner |
|---|---|---|
| Discovery | Decisions recorded | [Approved defaults and workflow](workflows.md). Summary builder and written video comments deferred. |
| Research | Complete | [Source review and SDK checks](feasibility.md). Independent review added early audio and redaction proof, drag races and rollback checks. |
| Phase 0 | Approved for local testing | Record fixture, revision, observed results, first failure, retry, skipped coverage and cleanup. |
| Phases 1–5 | Pending | Reassess against prototype results. Live recording, permissions and rollout stay separate. |
