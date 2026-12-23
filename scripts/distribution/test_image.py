import subprocess
import tempfile
import unittest
import uuid
from pathlib import Path
from unittest.mock import patch

from archive import Release
from image import checksum, deliver, notarize, main


class ImageTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.folder = Path(directory.name)
        self.image = self.folder / "BetterScreenshot.dmg"
        self.image.write_bytes(b"test")
        self.release = Release("v1.2.3", "5")

    @patch("image.subprocess.run")
    @patch("image.notary")
    def test_only_accepted_matching_submission_can_staple(self, notary, run):
        log = patch("builtins.print")
        log.start()
        self.addCleanup(log.stop)
        ticket = {"id": str(uuid.uuid4())}
        for receipt in ({**ticket, "status": "Invalid"}, {"id": str(uuid.uuid4()), "status": "Accepted"},
                        subprocess.CalledProcessError(1, "notarytool")):
            notary.side_effect = [ticket, receipt]
            with self.assertRaises((ValueError, subprocess.CalledProcessError)):
                notarize(self.image)
            self.assertEqual((self.folder / "submission.txt").read_text().strip(), ticket["id"])
            (self.folder / "submission.txt").unlink()
        run.assert_not_called()
        notary.side_effect = [ticket, {**ticket, "status": "Accepted"}]
        notarize(self.image)
        run.assert_called_once_with(["xcrun", "stapler", "staple", self.image], check=True)

    @patch("image.inspect")
    @patch("image.notarize")
    @patch("image.package")
    @patch("image.sign_app")
    @patch("image.Identity.configured")
    def test_checksums_only_after_final_verification(self, configured, sign, package, submit, inspect):
        package.return_value = self.image
        submit.side_effect = lambda image: image.write_bytes(b"stapled")
        original = checksum(self.image)
        digest = self.image.with_suffix(".dmg.sha256")
        inspect.side_effect = ValueError("Gatekeeper denied")
        with self.assertRaises(ValueError):
            deliver(self.folder, self.release, self.folder, True)
        self.assertFalse(digest.exists())
        self.image.write_bytes(b"new image")
        inspect.side_effect = None
        deliver(self.folder, self.release, self.folder, True)
        self.assertEqual(digest.read_text(), checksum(self.image))
        self.assertNotEqual(digest.read_text(), original)
        self.assertTrue(digest.read_text().endswith("  BetterScreenshot.dmg\n"))

    @patch("image.inspect")
    @patch("image.verify_app")
    @patch("image.package")
    @patch("image.notarize")
    @patch("image.Identity.configured")
    def test_rehearsal_stays_offline(self, configured, submit, package, verify, inspect):
        package.return_value = self.image
        deliver(self.folder, self.release, self.folder, False)
        configured.assert_not_called()
        submit.assert_not_called()
        inspect.assert_called_once_with(self.image, self.release, None)

    @patch("image.deliver")
    @patch("sys.stderr")
    def test_signing_flag_cannot_authorize_submission(self, stderr, submit):
        for flag in ("--sign", "--sign-and"):
            with self.assertRaises(SystemExit) as error:
                main(["v0.1.0", "1", "archive", "out", flag])
            self.assertEqual(error.exception.code, 2)
        submit.assert_not_called()

    @patch("image.notary")
    @patch("builtins.print")
    def test_submission_visible_even_when_disk_is_full(self, log, notary):
        ticket = str(uuid.uuid4())
        notary.return_value = {"id": ticket}
        with patch.object(Path, "write_text", side_effect=OSError("disk full")), self.assertRaises(OSError):
            notarize(self.image)
        log.assert_called_once_with(f"Apple submission {ticket}", flush=True)
