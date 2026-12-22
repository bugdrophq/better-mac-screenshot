import plistlib
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from signing import ENTITLEMENTS, Identity, check_entitlements, check_expiration, check_signature

TEAM = "TEST000000"
SELECTOR = "A" * 40
DETAILS = """Authority=Developer ID Application: Example (TEST000000)
TeamIdentifier=TEST000000
Timestamp=Feb 1, 2026
CodeDirectory v=20500 size=14016 flags=0x10000(runtime)
"""


class SigningTests(unittest.TestCase):
    def test_rejects_missing_or_wrong_identity_before_signing(self):
        with tempfile.TemporaryDirectory() as tmp, patch("signing.subprocess.run") as run:
            path = Path(tmp) / "test.keychain-db"
            identity = Identity(TEAM, SELECTOR, path)
            with self.assertRaises(ValueError):
                identity.sign(Path("sample"), app=True)
            path.touch()
            entry = f' 1) {SELECTOR} "Developer ID Application: Example ({TEAM})"'
            with patch("signing.subprocess.check_output") as listing:
                for invalid in ("", entry.replace(TEAM, "OTHER00000"), entry.replace(SELECTOR, "B" * 40),
                                entry.replace("Developer ID Application", "Apple Development")):
                    listing.return_value = invalid
                    with self.assertRaises(ValueError):
                        identity.sign(Path("sample"), app=True)
                listing.return_value = entry
                identity.preflight()
            run.assert_not_called()

    def test_signature_requirements(self):
        check_signature(DETAILS, TEAM, True)
        for key in ("Authority", "Timestamp", "TeamIdentifier", "runtime"):
            with self.subTest(key=key), self.assertRaises(ValueError):
                check_signature(DETAILS.replace(key, "missing"), TEAM, True)

    @patch("signing.subprocess.check_output")
    def test_both_architectures_must_have_exact_entitlements(self, output):
        valid = plistlib.dumps(ENTITLEMENTS)
        for change in ({"com.apple.security.get-task-allow": True}, {"com.apple.security.app-sandbox": 1}):
            output.side_effect = [valid, plistlib.dumps({**ENTITLEMENTS, **change})]
            with self.subTest(change=change), self.assertRaises(ValueError):
                check_entitlements(Path("test.app"))

    @patch("signing.subprocess.run")
    def test_expiration(self, run):
        def expires_soon(command, **kwargs):
            return subprocess.CompletedProcess(command, int(int(command[-1]) >= 60 * 86400))

        run.side_effect = expires_soon
        with patch("sys.stderr") as stderr:
            check_expiration(Path("test.der"))
            self.assertIn("60 days", str(stderr.write.call_args_list))
        self.assertEqual([c.args[0][-1] for c in run.call_args_list], ["0", "5184000"])
        self.assertTrue(run.call_args_list[0].kwargs["check"])
        run.side_effect = subprocess.CalledProcessError(1, "openssl")
        with self.assertRaises(subprocess.CalledProcessError):
            check_expiration(Path("test.der"))
