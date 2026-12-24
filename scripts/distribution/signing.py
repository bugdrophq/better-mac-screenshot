"""Explicit Developer ID signing for the standalone Better Screenshot app and disk image."""

import argparse
import os
import plistlib
import re
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path

from archive import BUNDLE_ID, Release, archived_app, require, verify_app

ENTITLEMENTS = {
    "com.apple.security.app-sandbox": True,
    "com.apple.security.files.user-selected.read-write": True,
}


@dataclass(frozen=True)
class Certificate:
    team: str
    fingerprint: str

    def __post_init__(self):
        require(re.fullmatch("[A-Z0-9]{10}", self.team), "Invalid Apple team")
        require(re.fullmatch("[A-F0-9]{40}", self.fingerprint), "Expected a certificate SHA-1 selector")

    def verify(self, path, *, app):
        rule = ('anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists '
                f'and certificate leaf[subject.OU] = "{self.team}" and certificate leaf = H"{self.fingerprint}"')
        if app:
            rule += f' and identifier "{BUNDLE_ID}"'
        subprocess.run(["codesign", "--verify", "--strict", "--all-architectures", "-R=" + rule, path], check=True)
        for arch in (["arm64", "x86_64"] if app else [None]):
            cmd = ["codesign", "--display", "--verbose=4"]
            if arch:
                cmd += ["--arch", arch]
            details = subprocess.run([*cmd, path], check=True, capture_output=True, text=True).stderr
            check_signature(details, self.team, app)
        with tempfile.TemporaryDirectory() as temp:
            prefix = Path(temp) / "leaf"
            subprocess.run(["codesign", "-d", "--extract-certificates=" + str(prefix), path], check=True)
            check_expiration(prefix.with_name("leaf0"))


@dataclass(frozen=True)
class Identity(Certificate):
    keychain: Path

    def __post_init__(self):
        super().__post_init__()
        require(self.keychain.is_absolute(), "An explicit absolute keychain path is required")

    @classmethod
    def configured(cls):
        return cls(os.environ["APPLE_TEAM_ID"], os.environ["DEVELOPER_ID_SHA1"].upper(),
                   Path(os.environ["SIGNING_KEYCHAIN"]))

    def preflight(self):
        require(self.keychain.is_file(), "Signing keychain is missing")
        listing = subprocess.check_output(
            ["security", "find-identity", "-v", "-p", "codesigning", self.keychain], text=True)
        pattern = rf'\s*[0-9]+\) {self.fingerprint} "Developer ID Application: .* \({self.team}\)"\s*'
        require(any(re.fullmatch(pattern, line) for line in listing.splitlines()),
                "Valid Developer ID Application identity unavailable for this team")

    def sign(self, path, *, app):
        self.preflight()
        options = ["--options", "runtime", "--preserve-metadata=identifier,entitlements"] if app else []
        subprocess.run(["codesign", "--force", "--timestamp", "--keychain", self.keychain,
                        "--sign", self.fingerprint, *options, path], check=True)
        self.verify(path, app=app)


def check_signature(details, team, app):
    require(f"TeamIdentifier={team}" in details.splitlines(), "Unexpected signing team")
    require(re.search(r"^Authority=Developer ID Application: ", details, re.M), "Incorrect certificate class")
    require(re.search(r"^Timestamp=.+", details, re.M), "Missing secure timestamp")
    if app:
        require(re.search(r"^CodeDirectory .*flags=.*\(.*\bruntime\b", details, re.M), "Missing hardened runtime")


def check_expiration(certificate):
    cmd = ["openssl", "x509", "-inform", "DER", "-in", certificate, "-noout", "-checkend"]
    subprocess.run([*cmd, "0"], check=True, capture_output=True)
    if subprocess.run([*cmd, str(60 * 86400)], capture_output=True).returncode:
        print("Warning: Developer ID certificate expires within 60 days", file=sys.stderr)


def check_entitlements(app):
    for arch in ("arm64", "x86_64"):
        raw = subprocess.check_output(["codesign", "-d", "--arch", arch, "--entitlements", "-", "--xml", app])
        values = plistlib.loads(raw)
        require(isinstance(values, dict) and values.keys() == ENTITLEMENTS.keys()
                and all(value is True for value in values.values()), f"Unexpected {arch} app entitlements")


def sign_app(app, release, identity):
    verify_app(app, release)
    check_entitlements(app)
    identity.sign(app, app=True)
    verify_app(app, release)
    check_entitlements(app)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(allow_abbrev=False, description="Sign the Better Screenshot app in a universal archive in place.")
    parser.add_argument("tag")
    parser.add_argument("build")
    parser.add_argument("archive", type=Path)
    parser.add_argument("--sign", required=True, action="store_true")
    args = parser.parse_args()
    sign_app(archived_app(args.archive.resolve()),
             Release(args.tag, args.build), Identity.configured())
