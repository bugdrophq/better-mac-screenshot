"""Exercise the hosted signing wrapper without access to real credentials or Keychains."""

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from archive import ROOT

SECURITY = r"""#!/bin/bash
set -eu
case "$1" in
    list-keychains)
        [[ "$2 $3" == "-d user" ]] || exit 2
        if [[ $# == 3 ]]; then
            [[ "$CASE" != snapshot ]] || exit 1
            while IFS= read -r key; do printf '    "%s"\n' "$key"; done < current
        else
            [[ "$4" == -s ]] || exit 2
            shift 4
            : > current
            for key in "$@"; do printf '%s\n' "$key" >> current; done
            if [[ "$CASE" == register && "$1" == "$SIGNING_KEYCHAIN" ]]; then exit 1; fi
            if [[ "$CASE" == restore && "$1" != "$SIGNING_KEYCHAIN" ]]; then exit 1; fi
        fi ;;
    create-keychain) : > "$SIGNING_KEYCHAIN" ;;
    delete-keychain) : > deleted ;;
    find-identity)
        [[ "$*" == "find-identity -v -p codesigning" ]] || exit 2
        grep -Fx "$SIGNING_KEYCHAIN" current >/dev/null
        if [[ "$CASE" != missing ]]; then echo "  1) $DEVELOPER_ID_SHA1 fixture"; fi ;;
    set-keychain-settings|unlock-keychain|import|set-key-partition-list) ;;
    *) exit 2 ;;
esac
"""

IMAGE = """
import os
from pathlib import Path

Path("attempted").touch()
expected = [os.environ["SIGNING_KEYCHAIN"], *Path("original").read_text().splitlines()]
if Path("current").read_text().splitlines() != expected:
    raise SystemExit("Wrong keychain search list")
if os.environ["CASE"] == "sign":
    raise SystemExit("Signing failed")
Path("image").mkdir()
Path("image/BetterScreenshot.dmg.sha256").write_text("a" * 64 + "  BetterScreenshot.dmg")
"""


class RunnerTests(unittest.TestCase):
    def test_search_list_and_cleanup(self):
        for case in ("success", "empty", "snapshot", "register", "missing", "sign", "restore"):
            with self.subTest(case=case), tempfile.TemporaryDirectory(prefix="test runner ") as tmp:
                root = Path(tmp)
                original = "" if case == "empty" else "/tmp/Login Chain.keychain-db\n/tmp/Other.keychain-db\n"
                (root / "original").write_text(original)
                (root / "current").write_text(original)
                for tool in ("mktemp", "base64", "openssl", "grep", "rm", "cut", "python3"):
                    (root / tool).symlink_to(shutil.which(tool))
                (root / "security").write_text(SECURITY)
                (root / "security").chmod(0o700)
                image = root / "scripts/distribution/image.py"
                image.parent.mkdir(parents=True)
                image.write_text(IMAGE)
                env = dict(PATH=tmp, HOME=tmp, CASE=case, RUNNER_TEMP=tmp, RUNNER_OS="macOS",
                           RUNNER_ENVIRONMENT="github-hosted", GITHUB_OUTPUT="out", GITHUB_STEP_SUMMARY="summary",
                           TAG="v0.1.0-beta.1", GITHUB_RUN_NUMBER="2", APPLE_TEAM_ID="TEST000000",
                           DEVELOPER_ID_SHA1="A" * 40, DEVELOPER_ID_CERT_BASE64="ZmFrZQ==",
                           DEVELOPER_ID_CERT_PASSWORD="fake", APP_STORE_CONNECT_PRIVATE_KEY="fixture",
                           APP_STORE_CONNECT_ISSUER_ID="fake", APP_STORE_CONNECT_KEY_ID="fake")
                result = subprocess.run(["/bin/bash", ROOT / "scripts/distribution/sign-runner.sh"],
                                        cwd=root, env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode == 0, case in ("success", "empty"), result.stderr)
                self.assertEqual((root / "attempted").exists(), case in ("success", "empty", "sign", "restore"))
                self.assertEqual((root / "deleted").exists(), case != "snapshot")
                self.assertEqual((root / "current").read_text(), original)
                self.assertFalse(list(root.glob("credentials.*")))
