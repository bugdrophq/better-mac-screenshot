import os
import plistlib
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch

from archive import APP_BUNDLE, BUNDLE_ID, ROOT, Release, archived_app
from store import SCHEME, archive_store, check_archive_info, check_development_signature, verify_store


class StoreTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.output = Path(tmp.name) / "Store rehearsal"
        self.stable = Release("v0.1.0", "12")

    def test_only_store_scheme_archives_store_configuration(self):
        schemes = ROOT / "BetterMacScreenshot.xcodeproj/xcshareddata/xcschemes"
        for name, config in ((SCHEME, "Store"), ("BetterMacScreenshot", "Release")):
            scheme = ET.parse(schemes / f"{name}.xcscheme")
            self.assertEqual(scheme.find("ArchiveAction").get("buildConfiguration"), config)
            archives = scheme.findall(".//BuildActionEntry[@buildForArchiving='YES']/BuildableReference")
            self.assertEqual([ref.get("BlueprintName") for ref in archives], ["BetterMacScreenshot"])

    @patch.dict(os.environ, XCODE_XCCONFIG_FILE="")
    @patch("store.subprocess.run")
    @patch("store.verify_store")
    def test_default_is_unsigned_even_with_credentials_configured(self, verify, run):
        with patch.dict(os.environ, APPLE_TEAM_ID="123456789A", STORE_PROFILE="Store"):
            target = archive_store(self.stable, self.output)
        self.assertEqual(target.name, "Unsigned.xcarchive")
        args = run.call_args.args[0]
        self.assertIn(SCHEME, args)
        self.assertIn("CODE_SIGNING_ALLOWED=NO", args)
        self.assertIn("STORE_BUILD=12", args)
        self.assertIn("MARKETING_VERSION=0.1.0", args)
        self.assertNotIn("-allowProvisioningUpdates", args)
        self.assertIsNone(verify.call_args.args[-1])
        with self.assertRaises(FileExistsError):
            archive_store(self.stable, self.output)
        run.assert_called_once()

    @patch.dict(os.environ, XCODE_XCCONFIG_FILE="")
    @patch("store.subprocess.run")
    @patch("store.verify_store")
    def test_signed_archive_stops_before_distribution(self, verify, run):
        with patch.dict(os.environ, APPLE_TEAM_ID="123456789A", STORE_PROFILE="unused"):
            target = archive_store(self.stable, self.output, signed=True)
        self.assertEqual(target.name, "Development.xcarchive")
        run.assert_called_once()
        args = run.call_args.args[0]
        self.assertEqual(args[-1], "archive")
        self.assertIn("STORE_TEAM_ID=123456789A", args)
        self.assertNotIn("-allowProvisioningUpdates", args)
        self.assertNotIn("-exportArchive", args)
        self.assertFalse(any(isinstance(x, str) and x.startswith(("CODE_SIGN", "STORE_PROFILE=")) for x in args))
        verify.assert_called_once_with(target, self.stable, "123456789A")

    @patch("store.subprocess.run")
    def test_rejects_beta_and_invalid_team_before_build(self, run):
        with self.assertRaises(ValueError):
            archive_store(Release("v0.1.0-beta.4", "11"), self.output)
        for env in ({}, {"APPLE_TEAM_ID": "-"}, {"APPLE_TEAM_ID": "123456789A extra"}):
            with patch.dict(os.environ, env, clear=True), self.assertRaises(ValueError):
                archive_store(self.stable, self.output, signed=True)
        run.assert_not_called()
        self.assertFalse(self.output.exists())

    @patch("store.subprocess.run")
    @patch("store.verify_store")
    def test_rejects_inherited_settings_before_xcode(self, verify, run):
        with patch.dict(os.environ, XCODE_XCCONFIG_FILE="/tmp/override.xcconfig", APPLE_TEAM_ID="123456789A"):
            for signed in (False, True):
                with self.subTest(signed=signed), self.assertRaisesRegex(ValueError, "XCODE_XCCONFIG_FILE"):
                    archive_store(self.stable, self.output, signed=signed)
        run.assert_not_called()
        verify.assert_not_called()
        self.assertFalse(self.output.exists())

    def test_requires_purpose_in_packaged_app(self):
        contents = archived_app(self.output) / "Contents"
        contents.mkdir(parents=True)
        (contents / "Info.plist").write_bytes(plistlib.dumps({}))
        with self.assertRaisesRegex(ValueError, "Screen capture"):
            verify_store(self.output, self.stable)

    def test_missing_and_changed_privacy_manifest_fail_before_signing_checks(self):
        contents = archived_app(self.output) / "Contents"
        (contents / "Resources").mkdir(parents=True)
        info = plistlib.loads((ROOT / "Config/Store-Info.plist").read_bytes())
        info["LSApplicationCategoryType"] = "public.app-category.productivity"
        (contents / "Info.plist").write_bytes(plistlib.dumps(info))
        with self.assertRaisesRegex(ValueError, "Missing privacy manifest"):
            verify_store(self.output, self.stable)
        (contents / "Resources/PrivacyInfo.xcprivacy").write_bytes(plistlib.dumps({"NSPrivacyTracking": True}))
        with self.assertRaisesRegex(ValueError, "manifest differs"):
            verify_store(self.output, self.stable)

    @patch("store.verify_payload")
    def test_rejects_integer_instead_of_tracking_boolean(self, verify):
        contents = archived_app(self.output) / "Contents"
        (contents / "Resources").mkdir(parents=True)
        info = plistlib.loads((ROOT / "Config/Store-Info.plist").read_bytes())
        info["LSApplicationCategoryType"] = "public.app-category.productivity"
        (contents / "Info.plist").write_bytes(plistlib.dumps(info))
        manifest = plistlib.loads((ROOT / "App/PrivacyInfo.xcprivacy").read_bytes())
        packaged = contents / "Resources/PrivacyInfo.xcprivacy"
        packaged.write_bytes(plistlib.dumps(manifest, fmt=plistlib.FMT_BINARY))
        verify_store(self.output, self.stable)
        manifest["NSPrivacyTracking"] = 0
        packaged.write_bytes(plistlib.dumps(manifest))
        with self.assertRaisesRegex(ValueError, "manifest differs"):
            verify_store(self.output, self.stable)
        verify.assert_called_once()

    def test_archive_metadata_matches_local_development_build(self):
        team = "123456789A"
        properties = dict(ApplicationPath=f"Applications/{APP_BUNDLE}", CFBundleIdentifier=BUNDLE_ID,
                          CFBundleShortVersionString="0.1.0", CFBundleVersion="12",
                          SigningIdentity="Apple Development: Example", Team=team)
        info = dict(SchemeName=SCHEME, ApplicationProperties=properties)
        check_archive_info(info, self.stable, team)
        for key in properties:
            with self.subTest(key=key), self.assertRaises(ValueError):
                check_archive_info(dict(info, ApplicationProperties={**properties, key: "wrong"}), self.stable, team)
        with self.assertRaises(ValueError):
            check_archive_info(dict(info, SchemeName="BetterMacScreenshot"), self.stable, team)

    def test_requires_development_signature_on_the_right_team(self):
        team = "123456789A"
        details = (f"Identifier={BUNDLE_ID}\nAuthority=Apple Development: Example\n"
                   f"TeamIdentifier={team}\nCodeDirectory flags=0x10000(runtime)")
        check_development_signature(details, team)
        for old, new in (("Apple Development", "Developer ID Application"),
                         ("Apple Development", "Apple Distribution"), ("runtime", ""),
                         (team, "OTHERTEAM1"), (BUNDLE_ID, BUNDLE_ID + ".Dev")):
            with self.subTest(new=new), self.assertRaises(ValueError):
                check_development_signature(details.replace(old, new), team)
