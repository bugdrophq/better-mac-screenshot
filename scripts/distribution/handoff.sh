#!/bin/bash
# Public Actions artifacts must never carry a plaintext installable app.
set -euo pipefail
umask 077
: "${HANDOFF_PASSPHRASE:?missing handoff secret}"
[[ ${#HANDOFF_PASSPHRASE} -ge 32 && "$HANDOFF_PASSPHRASE" != *$'\n'* && "$HANDOFF_PASSPHRASE" != *$'\r'* ]] || exit 2
export GNUPGHOME
GNUPGHOME=$(mktemp -d)
trap 'rm -rf "$GNUPGHOME"' EXIT
mode=$1
dir=$2
payload=$3
options=(--batch --no-symkey-cache --pinentry-mode loopback --passphrase-fd 3)
case "$mode" in
    seal)
        gpg "${options[@]}" --symmetric --output "$payload" "$dir/BetterScreenshot.dmg" 3<<<"$HANDOFF_PASSPHRASE"
        ;;
    open)
        mkdir "$dir"
        gpg "${options[@]}" --decrypt --output "$dir/BetterScreenshot.dmg" "$payload" 3<<<"$HANDOFF_PASSPHRASE"
        ;;
    *) exit 2 ;;
esac
