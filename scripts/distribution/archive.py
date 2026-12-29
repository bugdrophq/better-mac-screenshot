"""Build the checked-in shipping target, leaving the development build alone."""

import argparse
import plistlib
import re
import subprocess
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BUNDLE_ID = "dev.bugdrop.BetterMacScreenshot"
APP_NAME = "Better Screenshot"
APP_BUNDLE = f"{APP_NAME}.app"
ICON_NAME = "BugDrop"
NUMBER = r"(?:0|[1-9][0-9]*)"
TAG = re.compile(rf"v({NUMBER}\.{NUMBER}\.{NUMBER})(?:-beta\.([1-9][0-9]*))?")


@dataclass(frozen=True)
class Release:
    tag: str
    build: str

    def __post_init__(self):
        if not TAG.fullmatch(self.tag):
            raise ValueError("Expected vX.Y.Z or vX.Y.Z-beta.N")
        if not re.fullmatch(r"[1-9][0-9]*", self.build):
            raise ValueError("Expected a positive decimal build number")

    @property
    def version(self):
        # The Apple marketing version is numeric even for prereleases.
        return self.tag[1:].split("-")[0]

    @property
    def beta(self):
        return "-beta." in self.tag


def require(condition, message):
    if not condition:
        raise ValueError(message)


def archived_app(archive):
    return archive / "Products" / "Applications" / APP_BUNDLE


def check_info(info, release):
    expected = {
        "CFBundleIdentifier": BUNDLE_ID,
        "CFBundleDisplayName": APP_NAME,
        "CFBundleExecutable": APP_NAME,
        "CFBundleShortVersionString": release.version,
        "CFBundleVersion": release.build,
        "CFBundleIconName": ICON_NAME,
        "LSMinimumSystemVersion": "15.0",
    }
    for key, value in expected.items():
        require(info.get(key) == value, f"Unexpected {key}, expected {value}")


def verify_payload(app, release):
    contents = app / "Contents"
    check_info(plistlib.loads((contents / "Info.plist").read_bytes()), release)
    for name in (f"{ICON_NAME}.icns", "Assets.car"):
        require((contents / "Resources" / name).is_file(), f"Missing {name}")
    binary = contents / "MacOS" / APP_NAME
    archs = subprocess.check_output(["lipo", "-archs", binary], text=True).split()
    require(sorted(archs) == ["arm64", "x86_64"], "Expected a universal binary")
    for arch in archs:
        load = subprocess.check_output(["xcrun", "vtool", "-arch", arch, "-show-build", binary], text=True)
        require(re.search(r"\bminos\s+15\.0(?:\.0)?\s*$", load, re.M), f"Unexpected deployment target for {arch}")


def verify_app(app, release):
    verify_payload(app, release)
    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)


def archive(release, output):
    # Never reuse a previous archive, even after a cancelled or failed build.
    output.mkdir(parents=True)
    target = output / "BugDrop.xcarchive"
    subprocess.run([
        "xcodebuild", "-quiet", "-project", "BetterMacScreenshot.xcodeproj", "-scheme", "BetterMacScreenshot",
        "-configuration", "Release", "-destination", "generic/platform=macOS",
        "-derivedDataPath", output / "DerivedData", "-archivePath", target,
        "ONLY_ACTIVE_ARCH=NO", "ARCHS=arm64 x86_64", "CODE_SIGN_IDENTITY=-",
        f"MARKETING_VERSION={release.version}", f"CURRENT_PROJECT_VERSION={release.build}", "archive",
    ], cwd=ROOT, check=True)
    app = archived_app(target)
    verify_app(app, release)
    return app


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag")
    parser.add_argument("build")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    print(archive(Release(args.tag, args.build), args.output.absolute()))
