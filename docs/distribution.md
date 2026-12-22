# BugDrop distribution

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
(cd .build/image-7 && shasum -a 256 -c BugDrop.dmg.sha256)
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

[BugDrop distribution](../.github/workflows/distribution.yml) is inert until the repository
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
the candidate artifact, extract it and decrypt with `gpg --output BugDrop.dmg --decrypt BugDrop.dmg.gpg`
using the handoff secret in the secure prompt. Verify the installed app on a disposable machine.
