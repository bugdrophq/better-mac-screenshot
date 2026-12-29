"""Archive locally for later Organizer distribution. Unsigned unless --signed is supplied."""

import argparse
import os
import plistlib
import re
import subprocess
from pathlib import Path

from archive import APP_BUNDLE, BUNDLE_ID, ROOT, Release, archived_app, require, verify_payload
from signing import check_entitlements

SCHEME = "BetterScreenshotStore"


def check_archive_info(info, release, team):
    require(info.get("SchemeName") == SCHEME, "Unexpected archive scheme")
    properties = info["ApplicationProperties"]
    expected = {
        "ApplicationPath": f"Applications/{APP_BUNDLE}",
        "CFBundleIdentifier": BUNDLE_ID,
        "CFBundleShortVersionString": release.version,
        "CFBundleVersion": release.build,
        "Team": team,
    }
    for key, value in expected.items():
        require(properties.get(key) == value, f"Unexpected archive {key}")
    require(properties.get("SigningIdentity", "").startswith("Apple Development: "),
            "Expected a development-signed archive")


def check_development_signature(details, team):
    require(f"Identifier={BUNDLE_ID}" in details.splitlines(), "Unexpected signing identifier")
    require(f"TeamIdentifier={team}" in details.splitlines(), "Unexpected signing team")
    require(re.search(r"^Authority=Apple Development: ", details, re.M), "Expected Apple Development")
    require(re.search(r"^CodeDirectory .*flags=.*\bruntime\b", details, re.M), "Missing hardened runtime")


def verify_store(target, release, team=None):
    app = archived_app(target)
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    purpose = plistlib.loads((ROOT / "Config/Store-Info.plist").read_bytes())["NSScreenCaptureUsageDescription"]
    require(purpose.strip() and info.get("NSScreenCaptureUsageDescription") == purpose,
            "Screen capture wording missing or changed")
    require(info.get("LSApplicationCategoryType") == "public.app-category.productivity", "Unexpected category")
    manifest = app / "Contents/Resources/PrivacyInfo.xcprivacy"
    require(manifest.is_file(), "Missing privacy manifest")
    # Compare plist types as well as values, since False and 0 compare equal in Python.
    packaged = plistlib.loads(manifest.read_bytes())
    reviewed = plistlib.loads((ROOT / "App/PrivacyInfo.xcprivacy").read_bytes())
    require(plistlib.dumps(packaged) == plistlib.dumps(reviewed),
            "Packaged privacy manifest differs from the reviewed source")
    verify_payload(app, release)
    if team is None:
        return

    check_archive_info(plistlib.loads((target / "Info.plist").read_bytes()), release, team)
    subprocess.run(["codesign", "--verify", "--deep", "--strict", "--all-architectures",
                    "-R=anchor apple generic", app], check=True)
    # This macOS app uses only the sandbox and user-selected file access.
    # Neither requires an embedded profile for the development archive.
    check_entitlements(app)
    for arch in ("arm64", "x86_64"):
        details = subprocess.run(["codesign", "-d", "--arch", arch, "--verbose=4", app],
                                 check=True, capture_output=True, text=True).stderr
        check_development_signature(details, team)


def archive_store(release, output, signed=False):
    require(not release.beta, "Use a stable vX.Y.Z version for the Store")
    # This environment setting takes precedence over command-line signing options.
    require(not os.environ.get("XCODE_XCCONFIG_FILE"), "Unset XCODE_XCCONFIG_FILE before archiving")
    team = None
    settings = ["CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO"]
    if signed:
        team = os.environ.get("APPLE_TEAM_ID", "")
        require(re.fullmatch("[A-Z0-9]{10}", team), "Set APPLE_TEAM_ID to the confirmed Store team")
        settings = [f"STORE_TEAM_ID={team}"]

    output.mkdir(parents=True)
    target = output / ("Development.xcarchive" if signed else "Unsigned.xcarchive")
    subprocess.run([
        "xcodebuild", "-quiet", "-project", "BetterMacScreenshot.xcodeproj", "-scheme", SCHEME,
        "-destination", "generic/platform=macOS", "-derivedDataPath", output / "DerivedData",
        "-archivePath", target, f"MARKETING_VERSION={release.version}", f"STORE_BUILD={release.build}",
        *settings, "archive",
    ], cwd=ROOT, check=True)
    verify_store(target, release, team)
    return target


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("tag", help="Stable version label, e.g. v0.1.0. No tag is created.")
    parser.add_argument("build")
    parser.add_argument("output", type=Path)
    parser.add_argument("--signed", action="store_true", help="Archive with automatic Apple Development signing")
    args = parser.parse_args()
    print(archive_store(Release(args.tag, args.build), args.output.absolute(), args.signed))
