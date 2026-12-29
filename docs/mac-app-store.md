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

## Manual Store workflow

[Mac App Store](../.github/workflows/mac-app-store.yml) runs only on explicit dispatch.
A GitHub release or tag push never triggers it. The direct-download workflow still
handles version tags. Never cut a second tag just to retry the Store path.

### Credential-free rehearsal

Dispatch [Mac App Store rehearsal](../.github/workflows/store-rehearsal.yml)
on protected main. This is a separate workflow with read-only repository access,
no deployment environment and no Apple credentials.

```sh
gh workflow run store-rehearsal.yml --ref main
```

Confirm the run uses the expected main commit. If main moves before checkout,
the job stops. Review the new revision before starting again. The hosted Mac runs
pinned actionlint and ShellCheck, generates a disposable test key for local altool
parsing, runs make check, checks project regeneration and verifies an unsigned
universal Store archive including its privacy manifest. The v0.0.1 and 1 labels
are test inputs only. The job creates no tags, uploads no artifacts and makes
no requests to App Store Connect. A pass covers the build and runner tooling.
Live signing, Apple permissions, processing and review still require separate checks.

### Activation by the repository owner

Leave both repository variables unset during setup. A blocked dispatch fails
validation before requesting a protected environment. Check the deliver step
and App Store Connect before concluding that delivery succeeded.

| Intended access | STORE_ENABLED | STORE_REVIEW_ENABLED |
| --- | --- | --- |
| Rehearsal only | unset | unset |
| Upload only | true | unset |
| Upload and explicit review submission | true | true |

Use the exact lowercase value `true`. The second switch alone enables nothing.
The submit operation still needs a separate dispatch and environment approval.

1. Keep creation, updates and deletion restricted for v* tags. Require protected
   main PRs, the queue, Quality and CodeQL. Dispatch only a lightweight stable tag
   cut from a reviewed main merge that contains both switches. Check the
   tagged workflow and helper before approval. Older tags keep their original
   code and may lack the separate review switch.
2. Create two GitHub environments named store-upload and store-review. Restrict
   each to selected v* tags only and require a trusted reviewer. Disable admin
   bypass. A sole maintainer must be allowed to approve their own dispatch.
   Keep secrets environment-scoped and leave store-review empty until needed.
   Approve only the reviewed commit and intended operation.
3. For each operation being enabled, provide in its environment STORE_KEY_ID, STORE_ISSUER_ID and STORE_PRIVATE_KEY
   (raw multiline .p8) as secrets for an authorized App Store Connect team API key.
   Use separate keys with the minimum role for each operation. The upload key needs
   Xcode cloud signing and provisioning access for this team. The review key must
   be able to submit the app. Keep the direct signing credentials separate.
4. In store-upload set the APPLE_TEAM_ID variable and provide STORE_DEVELOPMENT_P12
   (base64 Apple Development identity and private key) and STORE_DEVELOPMENT_PASSWORD
   as secrets. The disposable runner imports the identity into a temporary keychain.
   The archive uses the existing identity without provisioning updates. Export uses
   automatic distribution signing with provisioning updates allowed. Confirm the
   team's permissions and the hosted Xcode version before the first authorized upload.
5. Enable only the approved operation set in the table. To stop future
   deliveries unset both switches and separately inspect queued, waiting and
   running jobs. A variable change does not cancel active jobs.

### Upload and test

Substitute a real stable tag and its full reviewed commit. Choose a new positive
decimal build above all previous Mac builds, Apple uploads and the latest direct
workflow run number. Avoid simultaneous manual uploads or direct releases. The two
channels have independent counters. The Store check does not reserve a DMG number.

```sh
gh workflow run mac-app-store.yml --ref "$TAG" -f operation=upload \
  -f commit="$COMMIT" -f build="$BUILD"
```

The default operation is upload. Both paths check the tag, SHA, merged main
provenance and main checks, then run make check before environment approval.
The upload path verifies the signed archive again and refuses to upload on
ambiguous history, including more than 200 records per checked Apple collection.
Xcode uploads a Store-eligible build without renumbering it. Verify processing
in App Store Connect. Record the run, tag, SHA, version, build number and Apple
build resource ID together. Processing and testing are separate from upload.

### Submit an existing tested draft

Run the acceptance checks above using that TestFlight build. Prepare the version,
screenshots, review details, privacy and export answers in App Store Connect.
Check the metadata and select **Manually release this version**. Select the exact
tested build and use **Add for Review**. Keep just the macOS version in the draft.
Obtain its ID from the [ready submissions](https://developer.apple.com/documentation/appstoreconnectapi/get-v1-reviewsubmissions)
for the app. Use the **build resource ID**, distinct from its build number.
The reviewer must compare both IDs with the testing record and app draft.
Apple's build record alone does not establish the Git SHA. Avoid concurrent edits
from approval through receipt.

```sh
gh workflow run mac-app-store.yml --ref "$TAG" -f operation=submit \
  -f commit="$COMMIT" -f build="$BUILD" \
  -f tested_build_id="$BUILD_ID" -f draft_id="$DRAFT_ID"
```

This operation never rebuilds for distribution, uploads, switches builds or releases.
It checks the matching macOS version, manual release, selected valid Store build,
current encryption policy, English (U.S.) description, keywords and support URL.
Apple validates the full listing. Only a matching single-item ready draft can be
[submitted](https://developer.apple.com/documentation/appstoreconnectapi/patch-v1-reviewsubmissions-_id_).
Verify the receipt and release mode in App Store Connect. Keep public release separate.

### Recovery and verification

Run make distribution-tests for simulated Apple responses and signing tools.
On an Apple silicon Mac, run `bash scripts/distribution/lint-store.sh` and
`python3 -B scripts/distribution/rehearse_token.py` to check the Store workflows,
shell scripts and local token generation. No Apple account is needed.

After a failure, cancellation or lost response, inspect the original Apple upload,
build and submission before any retry. A successful upload may still be processing.
Never retry a queued submission. For metadata corrections reuse the tested build,
prepare a fresh ready draft when Apple allows it and dispatch submit only. Code
changes require another reviewed commit, new version tag and build, then retesting.
Do not move the original tag. If the workflow itself requires a fix, older tags retain
their own workflow code. Use the manual Organizer or App Store Connect path for those.
