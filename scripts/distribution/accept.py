"""Verify downloaded release assets against independently recorded signing evidence."""

import argparse
import datetime
import hashlib
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path

from archive import Release, require
from image import IMAGE_NAME, checksum, inspect
from signing import Certificate


def verify(folder, release, certificate, expected):
    require(re.fullmatch("[0-9a-f]{64}", expected), "Expected the signing job's SHA-256")
    image = folder / IMAGE_NAME
    sidecar = folder / (IMAGE_NAME + ".sha256")
    for asset in (image, sidecar):
        require(asset.is_file() and not asset.is_symlink(), "Missing or linked release asset")
    line = f"{expected}  {IMAGE_NAME}\n".encode("ascii")
    require(sidecar.read_bytes() == line, "Downloaded checksum differs from signing evidence")
    # Check a private copy so that the bytes being mounted are the bytes we hashed.
    with tempfile.TemporaryDirectory() as directory:
        copy = Path(directory) / IMAGE_NAME
        copy.write_bytes(image.read_bytes())
        require(checksum(copy).encode("ascii") == line, "Downloaded image digest mismatch")
        inspect(copy, release, certificate)
    require(sidecar.read_bytes() == line and checksum(image).encode("ascii") == line,
            "Downloaded assets changed during verification")
    return {
        "verified_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "expected_tag": release.tag,
        "version": release.version,
        "build": release.build,
        "image_sha256": expected,
        "sidecar_sha256": hashlib.sha256(line).hexdigest(),
        "architectures": ["arm64", "x86_64"],
        "scope": "Downloaded file verification only. Installation and launch require separate acceptance.",
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("folder", type=Path)
    parser.add_argument("tag")
    parser.add_argument("build")
    parser.add_argument("--sha256", required=True, help="Digest from the trusted signing summary")
    parser.add_argument("--team", required=True, help="Expected Apple team ID")
    parser.add_argument("--certificate", required=True, help="Expected public Developer ID SHA-1 selector")
    parser.add_argument("--receipt", required=True, type=Path, help="New private JSON file outside the checkout")
    args = parser.parse_args(argv)
    try:
        release = Release(args.tag, args.build)
        certificate = Certificate(args.team, args.certificate.upper())
        result = verify(args.folder, release, certificate, args.sha256)
        with open(args.receipt, "x", encoding="utf-8", opener=private_file) as stream:
            json.dump(result, stream, indent=2)
            stream.write("\n")
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"Verification failed or receipt unavailable: {error}\n")
    print("Verified the signed disk image and bundled app. Saved a private receipt.")


def private_file(name, flags):
    return os.open(name, flags, 0o600)


if __name__ == "__main__":
    main()
