# Better Screenshot distribution

Normal builds and `make check` use local ad hoc signing. The shipping workflow operates
on a fresh universal archive in a disposable workspace. Keep the Debug override local.

## Signing contract

Only an authorized release operator should run `scripts/distribution/signing.py`.
It requires `--sign TAG BUILD ARCHIVE` and signs the app inside that archive **in place**.
The environment must identify one valid Developer ID Application identity by
`APPLE_TEAM_ID`, `DEVELOPER_ID_SHA1` (40 hex digits used as the certificate selector)
and `SIGNING_KEYCHAIN` (absolute path). Never put a private key in the checkout.
Use a temporary keychain on the release runner.

The signer checks the app name, identifier, numeric marketing version, build, minimum OS,
both architectures and the sandbox and user-selected read/write entitlements. It requests
a secure timestamp and hardened runtime, verifies the resulting certificate and warns
inside the final 60 days of validity. Missing credentials, expired identities, unexpected
entitlements and failed verification stop distribution. Rebuild from a clean archive after failure.
A development or ad hoc signature is insufficient for distribution.

## Rehearse the DMG locally

Use Python 3.11 or newer. Install the pinned Finder layout tools in an isolated environment.
The app has no dependency on Python. This rehearsal runs no Apple service commands.

```sh
python3 -m venv .build/packaging
source .build/packaging/bin/activate
python -m pip install --only-binary=:all: --require-hashes -r scripts/distribution/requirements.txt
python -B scripts/distribution/archive.py v0.1.0-beta.1 7 .build/beta-7
python -B scripts/distribution/image.py v0.1.0-beta.1 7 .build/beta-7/BugDrop.xcarchive .build/image-7
(cd .build/image-7 && shasum -a 256 -c BetterScreenshot.dmg.sha256)
```

Use fresh directories for every attempt. The rehearsal DMG contains an ad hoc app.
Keep it local. Inspect the mounted volume, app, background and Applications link.
The checked-in artwork can be regenerated with
`swift scripts/distribution/background.swift scripts/distribution/background.png`.

## Live packaging

Only a separately authorized operator may add `--sign-and-submit` to the image command.
Start with the ad hoc archive. This single operation performs app signing itself,
builds and signs the DMG and sends only the outer container to Apple. It requires
the signing configuration above and a team API key via `NOTARY_KEY_PATH`,
`APP_STORE_CONNECT_KEY_ID` and `APP_STORE_CONNECT_ISSUER_ID`.

Save the printed submission ID. If waiting times out, check the status of that
submission with `xcrun notarytool info` before retrying. Download the Apple log
privately for rejections. Only an accepted submission can advance to stapling.
The tool checks the ticket, Gatekeeper, the mounted app and both architectures
before writing the portable SHA-256 file. A missing checksum means stop.

## Hosted workflow

[Better Screenshot distribution](../.github/workflows/distribution.yml) is inert until the repository
variable `RELEASE_ENABLED` equals `true`. Activation requires maintainer approval and
the following GitHub controls. Never test these controls by pushing an unreviewed tag.

1. Protect `main` and restrict creation of `v*` tags to release operators. Prevent tag updates
   and deletion. Review changes to workflows and packaging code before merge.
2. Create the **release-signing** environment with required review. Allow only the main
   branch and version tags. Verify the run's workflow revision against the reviewed main SHA
   before approving. Set environment variables `APPLE_TEAM_ID` and `DEVELOPER_ID_SHA1`.
   Provide environment secrets `DEVELOPER_ID_CERT_BASE64` (password-protected P12),
   `DEVELOPER_ID_CERT_PASSWORD`, `APP_STORE_CONNECT_PRIVATE_KEY` (multiline P8),
   `APP_STORE_CONNECT_KEY_ID` and `APP_STORE_CONNECT_ISSUER_ID`. Use dedicated team credentials.
3. Create **release-draft** restricted to version tags. Give both environments the same
   random single-line `HANDOFF_PASSPHRASE` of at least 32 characters. Keep all Apple
   credentials exclusive to release-signing. Use an independent reviewer when available.
4. Verify rules and enable the variable last. Set it to false to suspend new runs.
   Reject pending approvals and cancel active runs separately.

A new lightweight version tag on the current green main merge starts validation.
The workflow run number supplies the positive build number across beta, QA and stable runs.
Keep the workflow file and its run counter across releases. Re-runs use the same build.
The job checks the merged PR, Quality and CodeQL at that SHA again after approval.
If main moves, stop and inspect. Never move an existing tag. Create a new version when needed.

Signing uses a temporary keychain on a disposable hosted macOS runner. The only artifact
is a GnuPG-encrypted DMG with one-day retention. Public repository readers can download
Actions artifacts. Keep the handoff secret private. The draft job has release write access
and verifies the plaintext digest against the signing job before creating a draft.
It refuses to overwrite existing drafts or releases. Beta tags set the prerelease flag.

For an authorized notarized QA run select **Run workflow** on main. Supply a version
such as `v0.1.0-beta.1`. Manual dispatch does not create a tag or GitHub release. Download
the candidate artifact, extract it and decrypt with `gpg --output BetterScreenshot.dmg --decrypt BetterScreenshot.dmg.gpg`
using the handoff secret in the secure prompt. Verify the installed app on a disposable machine.

## Release checklist

This project borrows the separation of notarized QA, a release preparation PR and
installed-app acceptance from [Foil](https://github.com/usefoil/foil/blob/main/docs/release-process.md).
Better Screenshot generates its own Xcode project, keeps one short summary per tag and stops at a draft.
There is no Homebrew or automatic update step.

### Before the first tag

- [ ] The account owner confirms current Apple membership, a working Developer ID certificate
  and access to notarization. Check the 60-day renewal warning. Ensure a second operator
  can recover the signing setup without storing private keys in Git.
- [ ] Verify the GitHub rules and environment approvals above. Confirm the eligible release
  SHA is current main, reviewed, merged, and green on both Quality and CodeQL.
- [ ] Run the offline rehearsal. On a protected main dispatch, inspect the approved notarized
  QA candidate. Compare `shasum -a 256 BetterScreenshot.dmg` with the signing job summary.
- [ ] Record the app version and build, SHA, tested machine, Apple submission ID, checksums,
  results and any limitations privately. Use synthetic captures and comments only.

### Prepare and cut

1. From a new branch on current main, run `make prepare-release VERSION=0.1.0-beta.1`.
   Edit the generated Markdown in `docs/releases`. Describe what changed and how it helps.
   Review it in a PR and merge it through the queue. Run this step once per new version.
   A summary is required for tag runs. Manual QA may run before preparing notes.
2. In a clean checkout at the exact merged commit, run
   `make cut-release VERSION=0.1.0-beta.1` **only with tag approval**.
   Review the destination and commit, then type the full tag to confirm. The helper
   rechecks the candidate and pushes just the lightweight tag. No local tag is needed.
   Use the helper for increasing versions across the beta and stable channels.
3. Check that validation is green, inspect the exact workflow and candidate, and approve
   signing. The draft job combines the reviewed summary and GitHub’s generated changes.
   Check the title (e.g. `Better Screenshot v0.1.0-beta.1`) and ensure the draft
   contains only `BetterScreenshot.dmg` and `BetterScreenshot.dmg.sha256`. The job compares
   the uploaded asset sizes and GitHub digests with the signed handoff and checksum.
4. Download the draft assets as a release operator. Run the installation checks below.
   Publish only after explicit approval. Keep beta releases marked **Pre-release** and
   verify the latest stable download is unchanged. For stable use a separate release
   preparation PR and a new version such as `0.1.0`, then repeat acceptance on that exact DMG.
   After publication verify the downloaded checksum at the
   [stable URL](https://github.com/bugdrophq/better-mac-screenshot/releases/latest/download/BetterScreenshot.dmg).
   This URL is unavailable before the first stable publication.

### Installation acceptance

Use a disposable macOS account, VM or spare Mac. Keep the personal inbox and its
Screen Recording grant untouched. Test a browser download with quarantine intact.
Test a real Intel Mac before making claims about Intel execution.

- [ ] In the download directory run `shasum -a 256 -c BetterScreenshot.dmg.sha256`,
  `hdiutil verify BetterScreenshot.dmg`, `xcrun stapler validate BetterScreenshot.dmg` and
  `spctl -a -vv -t open --context context:primary-signature BetterScreenshot.dmg`.
- [ ] Mount in Finder. Check the Better Screenshot artwork, app on the left and Applications on the
  right. Drag the app into Applications. Eject the image. Check the installed app with
  `codesign --verify --deep --strict --all-architectures "/Applications/Better Screenshot.app"`
  and `spctl -a -vv -t execute "/Applications/Better Screenshot.app"`. Expect a notarized Developer ID.
  Test offline first launch separately on a fresh machine before any online ticket check.
- [ ] Verify the exact installed app, bundle ID, team, version, build, default and dark icon
  treatments. Check the first launch, offline practice, Skip, denial, recheck and approval.
  Try window and region capture on a synthetic target, Save, relaunch, shelf and export.
- [ ] Save synthetic screenshots, a report and custom shortcuts in a previous signed build.
  Quit it and keep a backup. The first rename leaves two distinct filenames. Move
  `BugDrop.app` out of Applications before installing `Better Screenshot.app`. Open the
  new app directly and check the Dock and Spotlight launch the intended copy. Run only
  one version at a time. Both use `dev.bugdrop.BetterMacScreenshot` and the existing
  `BetterMacScreenshot` library. Stop if the inbox is unexpectedly empty. Preserve the
  container and investigate identity and signing before making further changes.
  Confirm the inbox, annotations, report order, export preferences and shortcuts survive.
  Check actual screen capture after upgrade. Record any reauthorization. A development
  grant is not proof of distribution access. Never reset the daily account's permissions.
- [ ] Check rollback with a disposable copy of the previous library and last good signed DMG.
  If an older build cannot read newer data, stop and prepare a forward fix.

### Stop and recover

- If the preflight fails, leave the existing stable download alone. Inspect branch rules,
  CI, version, certificate and team. A push with an uncertain result must be reconciled
  against remote refs and Actions before retrying. Never delete or move the tag to retry.
- On a notarization timeout, check the recorded ID and status first. If no ID was returned,
  check Apple submission history. Never assume a timeout means rejection.
- If only draft creation failed, inspect GitHub for partial drafts. If none exists and the
  encrypted artifact remains, retry just the failed job. Verify its digest. If the draft
  already exists, keep it unpublished and reconcile it manually. Never overwrite assets.
- If an installed build fails acceptance, withhold publication and cut a corrected higher
  version. After a public regression, suspend new runs and obtain owner approval to restore
  the previous known-good stable download and communicate the issue. Preserve release history.
  Check the recovered download and issue a forward fix. For a suspected signing incident,
  the account owner must review exposure with Apple before resuming distribution.

### Verify an operator download

Use a verification Mac with an internet connection. Keep a separate pristine target for
offline first launch. From a trusted checkout, put the downloaded DMG and checksum together
under their original filenames. Supply the expected tag, workflow build number, SHA-256
from the reviewed signing summary, and the team's independently recorded public certificate
identifiers. Do not derive the expected digest or identity from the files under test.

```sh
python3 -B scripts/distribution/accept.py "$downloads" "$tag" "$build" \
  --sha256 "$signed_digest" --team "$expected_team" --certificate "$expected_leaf_sha1" \
  --receipt "$private_qa_dir/verified-$build.json"
```

This command needs no signing key or authorization to publish. It requires the exact
checksum file, hashes a private copy, verifies the signed DMG and mounts that copy
read-only. It reuses the packaging checks for the ticket, Gatekeeper, both architectures,
version, build, entitlements and signing certificate. The receipt is created with owner-only
access after success. Use a fresh path outside the checkout and keep tool logs private.
Compare the receipt digests with both draft asset digests. Stop on any error or mismatch.

The tag is operator-supplied. The app embeds only the numeric version and build. Confirm
the workflow revision, tag, prerelease flag and artifact provenance separately.
Install the original quarantined download through Finder for the remaining acceptance checks.
