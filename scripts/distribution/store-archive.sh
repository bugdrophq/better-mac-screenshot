#!/bin/bash
# Disposable hosted runner only. Keep the development identity out of the upload step.
set -euo pipefail
umask 077
[[ "$RUNNER_ENVIRONMENT" == github-hosted && "$RUNNER_OS" == macOS && "$STORE_OPERATION" == upload ]]
: "${STORE_DEVELOPMENT_P12:?}" "${STORE_DEVELOPMENT_PASSWORD:?}" "${RUNNER_TEMP:?}"
private=$(mktemp -d "$RUNNER_TEMP/store.XXXXXXXX")
export SIGNING_KEYCHAIN="$private/archive.keychain-db"
cleanup() {
    local status=$?
    if [[ -e "$SIGNING_KEYCHAIN" ]]; then
        security list-keychains -d user -s "${original[@]:0}" || status=1
        security delete-keychain "$SIGNING_KEYCHAIN" || status=1
    fi
    rm -rf "$private"
    exit "$status"
}
trap cleanup EXIT
security list-keychains -d user > "$private/original"
original=()
entry='^[[:space:]]*"(.*)"[[:space:]]*$'
while IFS= read -r line; do
    [[ "$line" =~ $entry ]] || exit 1
    original+=("${BASH_REMATCH[1]}")
done < "$private/original"
printf '%s' "$STORE_DEVELOPMENT_P12" | base64 -D > "$private/development.p12"
unset STORE_DEVELOPMENT_P12
password=$(openssl rand -hex 32)
security create-keychain -p "$password" "$SIGNING_KEYCHAIN"
security set-keychain-settings -lut 1800 "$SIGNING_KEYCHAIN"
security unlock-keychain -p "$password" "$SIGNING_KEYCHAIN"
security import "$private/development.p12" -k "$SIGNING_KEYCHAIN" -P "$STORE_DEVELOPMENT_PASSWORD" -T /usr/bin/codesign
unset STORE_DEVELOPMENT_PASSWORD
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$SIGNING_KEYCHAIN" >/dev/null
security list-keychains -d user -s "$SIGNING_KEYCHAIN" "${original[@]:0}"
python3 -B scripts/distribution/store.py "$GITHUB_REF_NAME" "$STORE_BUILD" "$RUNNER_TEMP/store-archive" --signed
