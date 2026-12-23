import unittest
from pathlib import Path

from archive import Release, archived_app, check_info


class ArchiveTests(unittest.TestCase):
    def test_tag(self):
        stable = Release("v1.2.3", "12")
        beta = Release("v1.2.3-beta.1", "11")
        self.assertEqual(stable.version, beta.version)
        self.assertFalse(stable.beta)
        self.assertTrue(beta.beta)
        for tag in ("1.2.3", "v1", "v0.01.1", "v0.0.1-beta.0", "v1.0.0-rc", "v1.2.3\n", "v0.1.0/other"):
            with self.subTest(tag=tag), self.assertRaises(ValueError):
                Release(tag, "1")
        for build in ("0", "01", "-1", "1.0", "", "abc"):
            with self.subTest(build=build), self.assertRaises(ValueError):
                Release("v1.0.0", build)

    def test_archived_app(self):
        root = Path("/Local QA/Shipping Build.xcarchive")
        self.assertEqual(archived_app(root), root / "Products/Applications/Better Screenshot.app")

    def test_shipping_identity(self):
        release = Release("v0.1.0-beta.1", "13")
        info = dict(CFBundleIdentifier="dev.bugdrop.BetterMacScreenshot", CFBundleDisplayName="Better Screenshot",
                    CFBundleExecutable="Better Screenshot",
                    CFBundleVersion="13", CFBundleShortVersionString="0.1.0", CFBundleIconName="BugDrop",
                    LSMinimumSystemVersion="15.0")
        check_info(info, release)
        for key in info:
            with self.subTest(key=key), self.assertRaises(ValueError):
                check_info({**info, key: "changed"}, release)
