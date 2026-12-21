# Better Mac Screenshot handoff checklist

Use with [autonomous-work](SKILL.md) for each change, at handoff and on resume. Mark each item
pending, passed, failed, blocked or inapplicable with a reason. Attach sanitized evidence to the
approved plan. Keep actions that still need approval on hold across handoffs.

- [ ] Present the access results, gaps and PR sequence before implementation. Record each base,
  dependency, scope, acceptance test and recovery point, including any local-only boundary.
- [ ] Record the goal, owner, acceptance criteria, ordered work and stopping point. Identify the
  permissions for local changes, computer use, captures, signing or privacy changes, publication,
  merge and distribution.
- [ ] Record worktree, branch, exact HEAD, staged and unstaged changes, untracked files, ownership
  and recovery checkpoint. Identify changes beyond HEAD so another run can reproduce the build.
- [ ] Record time, environment, scheme, configuration, commands, expected and observed results.
  Include the strongest failure tested, initial failure, corrections, retries and skipped checks.
- [ ] Verify relevant Swift tests, project regeneration, formatting, lint, Release and Periphery.
  Include a separate playground build for shared changes and the independent review outcome.
- [ ] For manual QA, identify the build, synthetic targets, isolated store, interactions and
  observed results. Separate main app from playground, simulated permission states from live
  grants, and shortcut registration from actual invocation. Note untested environments.
- [ ] Confirm cleanup of test-owned files, windows and temporary settings. Record the final running
  build, shortcut owner and any unfinished edits or recovery steps without exposing user data.
- [ ] For PRs, record the link, target, merge base, reviewed tip, review findings and required CI
  links. Refresh checks for changed heads, bases or queue candidates. Verify any merged revision
  and downstream jobs.
- [ ] For rollout, record artifact, audience, verification, failure or denial case, fallback,
  rollback trigger and owner. Distinguish local, merged, distributed and verified results.
- [ ] State what remains, the next action, owner and dependencies. On resume recheck the relevant
  revisions, environment, running instances and external state before relying on earlier evidence.
