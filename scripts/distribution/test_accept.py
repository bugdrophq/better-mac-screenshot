import contextlib
import io
import json
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from accept import main
from archive import Release
from image import IMAGE_NAME, checksum
from signing import Certificate


class DownloadChecks(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.folder = Path(directory.name)
        self.image = self.folder / IMAGE_NAME
        self.image.write_bytes(b"synthetic image")
        self.sidecar = self.folder / (IMAGE_NAME + ".sha256")
        self.sidecar.write_text(checksum(self.image))
        self.receipt = self.folder / "result.json"
        self.digest = checksum(self.image).split()[0]
        self.args = [str(self.folder), "v1.2.3-beta.5", "12", "--team", "TEAM000001",
                     "--certificate", "a" * 40, "--sha256", self.digest, "--receipt", str(self.receipt)]

    def reject(self):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as stopped:
            main(self.args)
        self.assertNotEqual(stopped.exception.code, 0)
        self.assertFalse(self.receipt.exists())

    @patch("accept.inspect")
    def test_evidence_requires_both_assets_and_trusted_digest(self, inspect):
        self.sidecar.unlink()
        self.reject()
        self.sidecar.write_text(self.digest + "  another.dmg\n")
        self.reject()
        self.sidecar.write_text(checksum(self.image))
        self.image.write_bytes(b"replacement")
        self.reject()
        self.sidecar.write_text(checksum(self.image))
        self.reject()
        inspect.assert_not_called()

    @patch("accept.inspect")
    def test_mounted_copy_verification_and_private_receipt(self, inspect):
        def check(image, release, certificate):
            self.assertEqual(release, Release("v1.2.3-beta.5", "12"))
            self.assertEqual(certificate, Certificate("TEAM000001", "A" * 40))
            self.assertFalse(hasattr(certificate, "sign"))
            self.assertNotEqual(image.parent, self.folder)
            self.assertEqual(image.read_bytes(), self.image.read_bytes())
        inspect.side_effect = check
        with contextlib.redirect_stdout(io.StringIO()):
            main(self.args)
        inspect.assert_called_once()
        self.assertFalse(inspect.call_args.args[0].exists())
        raw = self.receipt.read_text()
        self.assertEqual(json.loads(raw)["image_sha256"], self.digest)
        self.assertEqual(stat.S_IMODE(self.receipt.stat().st_mode), 0o600)
        self.assertNotIn(str(self.folder), raw)
        self.assertNotIn("TEAM000001", raw)
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            main(self.args)
        self.assertEqual(self.receipt.read_text(), raw)

    @patch("accept.inspect")
    def test_no_receipt_after_failed_or_stale_inspection(self, inspect):
        for error in [subprocess.CalledProcessError(1, "spctl"), ValueError("wrong build")]:
            inspect.side_effect = error
            self.reject()
        inspect.side_effect = lambda *_: self.image.write_bytes(b"changed")
        self.reject()

    @patch("accept.inspect")
    def test_linked_assets_and_invalid_inputs(self, inspect):
        for index, value in [(1, "bad-tag"), (2, "0"), (4, "unknown"), (6, "wrong"), (8, "invalid")]:
            original = self.args[index]
            self.args[index] = value
            self.reject()
            self.args[index] = original
        other = self.image.rename(self.folder / "linked")
        self.image.symlink_to(other)
        self.reject()
        inspect.assert_not_called()
