#!/bin/bash
# The macos-26 runner is Apple silicon. Verify release archives before execution.
set -euo pipefail
[[ "$(uname -m)" == arm64 && "$(uname -s)" == Darwin ]]
tools=$(mktemp -d)
trap 'rm -rf "$tools"' EXIT

extract_tool() {
    local url=$1 digest=$2 member=$3
    curl --fail --silent --show-error --location --retry 3 \
        "https://github.com/$url" -o "$tools/archive.tar.gz"
    echo "$digest  $tools/archive.tar.gz" | shasum -a 256 --check
    tar -xzf "$tools/archive.tar.gz" -C "$tools" "$member"
}

extract_tool rhysd/actionlint/releases/download/v1.7.12/actionlint_1.7.12_darwin_arm64.tar.gz \
    aba9ced2dee8d27fecca3dc7feb1a7f9a52caefa1eb46f3271ea66b6e0e6953f actionlint
extract_tool koalaman/shellcheck/releases/download/v0.11.0/shellcheck-v0.11.0.darwin.aarch64.tar.gz \
    339b930feb1ea764467013cc1f72d09cd6b869ebf1013296ba9055ab2ffbd26f shellcheck-v0.11.0/shellcheck
shellcheck="$tools/shellcheck-v0.11.0/shellcheck"
"$tools/actionlint" -version
"$shellcheck" --version
"$tools/actionlint" -shellcheck="$shellcheck" .github/workflows/{mac-app-store,store-rehearsal}.yml
"$shellcheck" scripts/distribution/{lint-store,store-archive}.sh
