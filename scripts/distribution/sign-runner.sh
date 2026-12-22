#!/bin/bash
# Use only on disposable hosted macOS runners after environment approval.
set -euo pipefail
umask 077
: "${DEVELOPER_ID_CERT_BASE64:?}" "${DEVELOPER_ID_CERT_PASSWORD:?}" "${APPLE_TEAM_ID:?}"
: "${DEVELOPER_ID_SHA1:?}" "${APP_STORE_CONNECT_KEY_ID:?}" "${APP_STORE_CONNECT_ISSUER_ID:?}"
: "${APP_STORE_CONNECT_PRIVATE_KEY:?}" "${RUNNER_TEMP:?}"
[[ "$RUNNER_ENVIRONMENT" == github-hosted && "$RUNNER_OS" == macOS ]] || exit 2
private=$(mktemp -d "$RUNNER_TEMP/credentials.XXXXXXXX")
export SIGNING_KEYCHAIN="$private/release.keychain-db" NOTARY_KEY_PATH="$private/AuthKey.p8"
cleanup() {
    if [[ -e "$SIGNING_KEYCHAIN" ]]; then security delete-keychain "$SIGNING_KEYCHAIN" || echo "Keychain cleanup failed" >&2; fi
    rm -rf "$private"
}
trap cleanup EXIT
printf '%s' "$DEVELOPER_ID_CERT_BASE64" | base64 -D > "$private/release.p12"
printf '%s' "$APP_STORE_CONNECT_PRIVATE_KEY" > "$NOTARY_KEY_PATH"
unset DEVELOPER_ID_CERT_BASE64 APP_STORE_CONNECT_PRIVATE_KEY
password=$(openssl rand -hex 32)
security create-keychain -p "$password" "$SIGNING_KEYCHAIN"
security set-keychain-settings -lut 3600 "$SIGNING_KEYCHAIN"
security unlock-keychain -p "$password" "$SIGNING_KEYCHAIN"
security import "$private/release.p12" -k "$SIGNING_KEYCHAIN" -P "$DEVELOPER_ID_CERT_PASSWORD" -T /usr/bin/codesign
unset DEVELOPER_ID_CERT_PASSWORD
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$SIGNING_KEYCHAIN" >/dev/null
python3 -B scripts/distribution/image.py "$TAG" "$GITHUB_RUN_NUMBER" "$RUNNER_TEMP/archive/BugDrop.xcarchive" \
    "$RUNNER_TEMP/image" --sign-and-submit
digest=$(cut -d' ' -f1 "$RUNNER_TEMP/image/BugDrop.dmg.sha256")
[[ "$digest" =~ ^[a-f0-9]{64}$ ]] || exit 1
echo "digest=$digest" >> "$GITHUB_OUTPUT"
echo "Verified DMG SHA-256: $digest" >> "$GITHUB_STEP_SUMMARY"
