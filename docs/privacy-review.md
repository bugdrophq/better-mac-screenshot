# Better Screenshot privacy review

This assessment covers the app on bbdd4867 with the proposed Store and Help changes.
Recheck the final signed build before completing the Store questionnaire.

## Data handling

The proposed Store answer is **Data Not Collected**. ScreenCaptureKit captures still
images without audio. Screenshots, reports and comments stay on the Mac until the
user copies, exports or shares them. The review found no app account, upload service,
advertising or third-party analytics SDK. The executable links Apple libraries.
Apple's opt-in analytics and crash reports are the only planned launch diagnostics.

The two Help commands pass fixed public URLs to the default browser without attaching
identifiers or content. Email support is voluntary and handled outside the app.
Review hosting logs, mail processing, retention and any future integrations against
[Apple's privacy definitions](https://developer.apple.com/app-store/app-privacy-details/)
before making the final declaration.

## Manifest

[PrivacyInfo.xcprivacy](../App/PrivacyInfo.xcprivacy) declares no tracking, no tracking
domains and no collected data types. It documents these two app uses under
[Apple's API reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons).

| API category | Reason | Evidence |
|---|---|---|
| NSPrivacyAccessedAPICategoryUserDefaults | CA92.1 | [App preferences](../App/Shared/FixtureSession.swift) use the standard app domain for onboarding, capture request history, shelf, shortcut and export preferences. Test fixtures use an isolated domain. |
| NSPrivacyAccessedAPICategoryFileTimestamp | C617.1 | [Transfer cleanup](../App/Sharing/TransferFiles.swift) checks modification dates of its own temporary directories in the sandbox under BugDropTransfers. It uses the dates to resume the ten-minute cleanup timer after a restart. |

The Swift source and imported symbols for both arm64 and x86_64 in the unsigned
Store archive showed these uses and no additional required-reason categories.
The archive check compares Contents/Resources/PrivacyInfo.xcprivacy with the
reviewed source. This follows Apple's [manifest placement guidance](https://developer.apple.com/documentation/bundleresources/adding-a-privacy-manifest-to-your-app-or-third-party-sdk).
The check verifies packaging. It cannot detect every runtime behavior or replace
review of the [platform requirements](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api).

## Before release

1. Verify support mailbox delivery, monitoring, early deletion requests and provider
   retention. Use a fictional support case to verify that the team can delete all case
   emails, replies and attachments together at resolution. Check Trash, saved copies
   and any organizational retention rules before publishing.
2. Verify the published policy’s effective date. Verify /privacy/ and /support/ over HTTPS
   without sign-in. Test both Help commands and the fallback on the test Mac.
3. Review any dependency changes, the signed archive's entitlements and Organizer
   privacy report. Reconcile the report, policy and Store answers before Apple validation.
