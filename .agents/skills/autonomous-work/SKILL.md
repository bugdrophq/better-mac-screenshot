---
name: autonomous-work
description: Plan and carry out approved Better Mac Screenshot work through implementation, automated checks, hands-on macOS testing, and any authorized PRs or rollout. Use when the user opts into autonomous mode or invokes this skill.
---

# Autonomous work in Better Mac Screenshot

## Agree on the outcome

Read the [MVP plan](../../../docs/mvp.md), [local workflow](../../../README.md) and
[contributing guide](../../../CONTRIBUTING.md). Follow the user's latest scope and milestone decisions.
A request to plan, discuss, copy or edit this skill alone does not start an autonomous run.

Record the goal, owner, ordered changes, dependencies, target branches, acceptance tests, recovery
point and stopping condition. Reuse existing approvals. Resolve consequential gaps before starting
dependent work. Make routine reversible decisions within the agreed scope and keep moving through
implementation, testing, fixes and verification without asking for approval at each step.

Distinguish local edits and builds, computer use, screen capture, changes to permissions or signing,
commits, pushes, PRs, merges and distribution. Record which are authorized and which remain on hold.
Check automatic consequences of pushes and merges. An existing macOS grant or signed-in session
does not expand the assignment.

## Present the access check and PR sequence before implementation

Show the user the readiness results below **before editing app code**. Distinguish verified,
blocked and untested capabilities. Identify which step an access gap blocks, the owner and
a safe fallback. Use read-only checks for credentials, repository rights and existing grants.
Keep secrets and private window contents out of the record.

Present the proposed order of PRs with a base and head branch, dependency, scope, acceptance
checks and recovery point for each. Include uncommitted foundations absent from the remote.
For local-only work, show the same reviewable boundaries and keep them local. If no PRs are
planned, say so. Confirm only missing decisions about scope, testing or publication. Honor
the existing approvals and stop point. Resolve material review findings before starting.

### Readiness checklist

- Establish the repository boundary with `git rev-parse --show-toplevel`. Check worktree linkage,
  branch, HEAD, staged, unstaged and untracked work. Preserve overlapping edits and checkpoints.
  Identify the first affected step and owner for each blocker.
- Check the selected Xcode, pinned tools, hooks, schemes and running builds. Read
  [project.yml](../../../project.yml) and the [Makefile](../../../Makefile) before changing targets.
  Preserve bundle IDs, sandboxing, the user's shortcut, local signing overrides and stored captures.
  Keep private signing details out of tracked files. Avoid changing hooks just to install tools.
- For any proposed PR sequence, verify the target, permissions, protections, required checks and any queue or
  release effects. For an autonomous delivery plan, have an independent reviewer challenge the
  sequence, highest-risk failure, proof and rollback before implementation. Resolve material
  findings and seek approval for any scope or release expansion.

## Implement, verify and iterate

Keep a durable, sanitized record with the agreed plan using the [handoff checklist](handoff-checklist.md)
for each change and the overall outcome. Keep local evidence outside tracked files unless requested.
Record the first failure, fix and retry, including the exact build tested. Exclude real pixels,
comments, personal paths, credentials and private configuration.

1. Work on one eligible change at a time. Exercise the happy path and the strongest realistic
   failure. Add focused Swift Testing regressions under `Tests/`. Use synthetic images, injected
   permission results and temporary stores. Tests must run without screen recording or Accessibility.
2. Follow SwiftUI Pro guidance for UI work. Keep UI state on the main actor and image processing
   and storage off it. Preserve existing saved annotations and reports across app changes.
3. Regenerate with `make project` after changing source paths, targets or settings. Review generated
   project and scheme diffs. Run focused checks during development and `make check` for the integrated
   app. This covers formatting, strict lint, Debug tests, a clean Release build and Periphery.
   Investigate findings before deleting code. Document narrow runtime exceptions.
4. For shared changes on branches containing BugDropPlayground, also build the playground. The main scheme alone does not compile its
   synthetic fixtures or the `PLAYGROUND` branches.

   ```sh
   xcodebuild -quiet -project BetterMacScreenshot.xcodeproj -scheme BugDropPlayground \
     -configuration Debug -destination "platform=macOS,arch=$(uname -m)" \
     -derivedDataPath .build/playground build
   ```

5. For approved hands-on testing, follow the relevant checks below. Reproduce, fix and repeat the
   failing interaction on the updated build. Recheck nearby behavior and rerun affected automated
   checks. Distinguish automated, manually observed and untested behavior.
6. Use `codex-pr-review-toolkit:review-pull-request` for independent peer review. Start with focused
   reviewers and verify their findings. Skip the standalone `codex review` CLI. If a reviewer or
   other required capability is unavailable, record the gap and continue unaffected work.

## Test the Mac app by hand

Use computer use within the approved test scope. Drive the controls, type, drag and inspect visible
results. Confirm the active app and target window before input. Keep tests sequential. If a browser
fixture uses an existing session, reuse one temporary tab and close it afterward.

- **Isolation.** Use dedicated synthetic windows, a temporary export directory and an isolated test
  inbox. Verify the store destination before writing or deleting. The main app normally opens the
  user's persistent library. A separate build directory does not isolate it. If isolation is missing,
  use the in-memory playground or injected test store for applicable checks and record the remaining
  main-app gap. Never seed, clear or migrate a personal inbox as a test fixture.
- **Privacy.** Respect limits on observing the screen, capturing pixels and storing evidence.
  When capture is authorized, restrict it to synthetic targets. Cancel if unrelated content could
  enter the frame. Avoid personal windows, clipboard contents and system-wide settings changes.
  Request specific authorization before new permission prompts, resets or disruptive restarts.
  Preserve unsaved work. Never upload test artifacts without approval.
- **Capture.** Verify the exact signed build and shortcut owner. Main app and playground have separate
  grants and compete for the same shortcut. Test the configured chord (default Control–Shift–4)
  with the inbox in front and another fixture app focused. Observe the selector and cancel with
  Escape. Registration alone proves only that the chord was reserved. For approved live captures,
  test a window and a region, the Orbit highlight, cancellation, Save, Discard and return of focus.
- **Editor.** Pin two known targets and type comments. Try arrows, rectangles and freehand. Exercise
  selection, undo, keyboard focus and resizing. Check zoom, pan and redo when in scope. Reopen and
  confirm the annotations still point to the same image pixels. Check narrow windows, light and
  dark appearance, keyboard access, VoiceOver labels and reduced motion using local fixtures where
  possible. Record which display scales and multi-display arrangements were actually tested.
- **Persistence and export.** Exercise retry after save failure, relaunch, date grouping, edits and
  linked deletion in the disposable library. For report or export work, check ordering, numbering,
  PNG dimensions, rendered annotations and relative paths after moving the exported folder offline.
  Confirm only selected items are included. Ordinary marks leave the original pixels intact.
- **Cleanup.** Remove only test-owned data, restore temporary changes and leave the agreed build
  running if requested. Keep any unresolved failure reproducible without retaining private content.

## Advance only within the approved delivery scope

- Before publishing an approved PR, review the full diff against the actual merge base, including
  new files. Check staged whitespace and hooks. Verify project regeneration is reproducible and
  [Quality](../../../.github/workflows/quality.yml) passes on the final head. Recheck a queued
  candidate separately. After an approved merge, verify the target revision and triggered jobs
  before advancing to the next PR.
- For an approved rollout, confirm the exact artifact, signing, audience, launch, permissions,
  compatibility with existing data and recovery plan. Verify the delivered build independently.
  A local Release build alone establishes no distribution result.
- Stop at the agreed boundary. Diagnose failures and pursue authorized recovery. Preserve pending
  operations and reconcile uncertain external effects before retrying. On resume, refresh Git,
  build, app and provider state. Repeat checks invalidated by changed inputs.
