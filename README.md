# Better Mac Screenshot

A native macOS app for collecting screenshots, pinning comments to the details
that matter, and assembling a QA report with annotated images.

**Status** — SwiftUI starter project. The app opens an empty inbox. Capture,
annotation, storage, and reports are planned in the [MVP plan](docs/mvp.md).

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

See [Contributing](CONTRIBUTING.md) for SwiftUI conventions, limits, and
how to investigate unused code.
