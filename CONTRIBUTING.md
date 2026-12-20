# Contributing

Run `make setup` after cloning and `make check` before opening a pull request.
Use synthetic screenshots and feedback in examples. Keep real screenshots,
user content, local build products, signing identities and credentials private.

## SwiftUI

- Organize files by feature under `App/`. Keep one main type per file. Keep
  view bodies small and extract named subviews when layout gets complex.
- Use Swift 6 isolation checks, main-actor UI state, and Observation for shared
  mutable state. Keep image processing and file I/O off the main actor.
- Separate views from permission requests, capture, persistence, and export.
  Use test substitutes at these boundaries. Unit tests should run without
  granting screen recording or Accessibility access.
- Support keyboard navigation, VoiceOver labels, and resizing. Test behaviors
  with Swift Testing under `Tests/` and include regression cases for fixes.
- SwiftLint caps files at **300 lines**, type bodies at **250**, and function
  and closure bodies at **50** each. Function limits count SwiftLint's body
  lines, which exclude blank lines and comments. Keep lines within 120 columns.
  The same rules apply to tests. Fix violations before staging the result.

## Unused production code

[Periphery](https://github.com/peripheryapp/periphery) analyzes references
between Swift declarations. It is the closest counterpart to Knip here.
`make dead-code` gives it a clean Release index in dedicated DerivedData and
excludes test targets from indexing. A test-only reference cannot keep a
shipping declaration alive. Debug-only code is outside the Release scan.
This check does not audit asset catalogs or package dependencies.

Review each finding, remove obsolete code manually, and run `make check`.
For runtime-only references, document the reason beside a narrowly scoped
`// periphery:ignore` directive. Avoid blanket exclusions. The scanner never
rewrites files. The original open-source project was archived. This repo pins
3.8.0 and its bundled index library. Recheck compatibility on Xcode upgrades.

## Tooling

The [installer](scripts/install-tools) pins XcodeGen, SwiftLint and Periphery
with their release archive SHA-256 digests. Use Xcode's bundled swift-format.
For tool upgrades, update the version, URL and digest together, test a fresh
setup, and verify that an unused declaration still fails the Release scan.
Git hooks are native executable scripts. To undo this clone's hooks setting,
run `git config --local --unset core.hooksPath`.
