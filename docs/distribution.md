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
