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
