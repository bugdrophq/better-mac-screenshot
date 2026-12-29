# Mac App Store archive

The shared BetterScreenshotStore scheme archives only the shipping application. Its Store
configuration inherits release optimizations and the app's sandbox, user-selected file
access and hardened runtime. Config/Store-Info.plist adds the screen capture explanation.
Keep the BetterMacScreenshot Release scheme and the [Developer ID workflow](distribution.md)
for direct downloads. Do not pass a Store archive to the DMG signing or notarization tools.

## Local rehearsal

From a reviewed checkout, run the offline tests and archive into a new directory.

```sh
make distribution-tests
python3 -B scripts/distribution/store.py v0.1.0 12 .build/store-rehearsal
```

Here 12 is a sample build number. The command creates Unsigned.xcarchive with signing
disabled. It checks the product identity, version, category, icon, permission wording,
architectures and macOS deployment targets. It does not install or run the app.
The version argument is a label. Neither mode creates a Git tag or publishes anything.
Regenerate from project.yml with the pinned XcodeGen via make project after project edits.
Both modes reject an inherited XCODE_XCCONFIG_FILE because it can override signing
options. Run the helper in a clean environment without that override.

## Automatically signed local archive

Confirm the team and explicit App ID for dev.bugdrop.BetterMacScreenshot. Select the team
that owns the ID and ensure a valid Apple Development identity is available on this Mac.
Keep signing material outside the repository. The helper expects APPLE_TEAM_ID in the
environment. Set BUILD and OUTPUT to a positive build number and a new directory.

```sh
python3 -B scripts/distribution/store.py v0.1.0 "${BUILD:?}" "${OUTPUT:?}" --signed
```

This creates Development.xcarchive for a later Organizer distribution step. The Store
configuration uses automatic signing and Apple Development. The helper passes the team
and build number to Xcode and omits -allowProvisioningUpdates. It never exports a
package, creates an App Store Connect record, or uploads a build. If Xcode needs more
signing resources, inspect its error before making account changes. Retry in a fresh
directory after any failure. Do not distribute the development-signed app directly.

## Before distribution

The archive helper checks the bundled privacy manifest against the reviewed source.
Follow the [privacy review](privacy-review.md) for the signed archive, public pages
and in-app Help links. Recheck the direct and Store build counters and build the reviewed release
revision with a fresh build number. Inspect the signing team and bundle ID in Organizer.

When ready for a separately authorized distribution, use the App Store Connect workflow
in Xcode Organizer with automatic signing. Xcode can use the team's
[cloud-managed distribution certificate](https://developer.apple.com/help/account/certificates/cloud-managed-certificates/)
and [manage Store provisioning](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile/).
Check the final signing summary, entitlements and build number. Local archive checks
do not establish that cloud distribution, validation or upload succeeded.

Validate before upload. Use the standard distribution option for a build intended for
both internal TestFlight and App Review. Test the sample, real capture, permission recovery
and beta-library migration on the test Mac with a recoverable backup.
