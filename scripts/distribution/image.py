"""Build and check a Finder disk image. Rehearsals never use Apple credentials."""

import argparse
import hashlib
import json
import os
import subprocess
import tempfile
import uuid
from pathlib import Path

from archive import APP_BUNDLE, APP_NAME, Release, archived_app, require, verify_app
from signing import Identity, check_entitlements, sign_app

IMAGE_NAME = "BetterScreenshot.dmg"
HERE = Path(__file__).resolve().parent


def package(app, output):
    output.mkdir(parents=True)
    image = output / IMAGE_NAME
    # Keep Apple credentials out of the third-party layout tool.
    env = {k: os.environ[k] for k in ("HOME", "PATH", "TMPDIR") if k in os.environ}
    env.update(BUGDROP_APP=str(app), BUGDROP_BACKGROUND=str(HERE / "background.png"))
    subprocess.run(["dmgbuild", "-s", HERE / "layout.py", APP_NAME, image], check=True, env=env)
    return image


def inspect(image, release, identity=None):
    subprocess.run(["hdiutil", "verify", image], check=True)
    if identity:
        identity.verify(image, app=False)
        subprocess.run(["xcrun", "stapler", "validate", image], check=True)
        subprocess.run(["spctl", "-a", "-t", "open", "--context", "context:primary-signature", image], check=True)

    with tempfile.TemporaryDirectory() as tmp:
        mount = Path(tmp) / "volume"
        mount.mkdir()
        subprocess.run(["hdiutil", "attach", "-readonly", "-nobrowse", "-mountpoint", mount, image], check=True)
        try:
            app = mount / APP_BUNDLE
            require(not app.is_symlink() and app.is_dir(), "Invalid application")
            require(os.readlink(mount / "Applications") == "/Applications", "Unexpected install link")
            require((mount / ".DS_Store").is_file(), "Missing Finder layout")
            require((mount / ".background.png").read_bytes() == (HERE / "background.png").read_bytes(),
                    "Unexpected installer artwork")
            verify_app(app, release)
            check_entitlements(app)
            if identity:
                identity.verify(app, app=True)
                subprocess.run(["spctl", "-a", "-t", "execute", app], check=True)
        finally:
            subprocess.run(["hdiutil", "detach", mount], check=True)


def notary(command, subject, *options):
    credentials = ["--key", os.environ["NOTARY_KEY_PATH"], "--key-id", os.environ["APP_STORE_CONNECT_KEY_ID"],
                   "--issuer", os.environ["APP_STORE_CONNECT_ISSUER_ID"]]
    response = subprocess.check_output(["xcrun", "notarytool", command, subject, *credentials, *options,
                                        "--output-format", "json", "--no-progress"])
    return json.loads(response)


def notarize(image):
    submission = str(uuid.UUID(notary("submit", image)["id"]))
    print(f"Apple submission {submission}", flush=True)
    (image.parent / "submission.txt").write_text(submission + "\n")
    receipt = notary("wait", submission, "--timeout", "20m")
    require(receipt["id"] == submission and receipt["status"] == "Accepted",
            f"Check Apple submission {submission} before retrying")
    subprocess.run(["xcrun", "stapler", "staple", image], check=True)


def checksum(image):
    return hashlib.sha256(image.read_bytes()).hexdigest() + "  " + image.name + "\n"


def deliver(app, release, output, live):
    identity = None
    if live:
        identity = Identity.configured()
        sign_app(app, release, identity)
    else:
        verify_app(app, release)
    image = package(app, output)
    if identity:
        identity.sign(image, app=False)
        notarize(image)
    inspect(image, release, identity)
    image.with_suffix(".dmg.sha256").write_text(checksum(image))
    return image


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("tag")
    parser.add_argument("build")
    parser.add_argument("archive", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--sign-and-submit", action="store_true", help="Sign and send the DMG to Apple")
    args = parser.parse_args(argv)
    print(deliver(archived_app(args.archive.resolve()),
                  Release(args.tag, args.build), args.output.absolute(), args.sign_and_submit))


if __name__ == "__main__":
    main()
