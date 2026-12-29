"""No network, Apple credentials or Keychain access."""

import os
import plistlib
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from archive import ROOT, Release
from store_dispatch import APP, MAC, REPO, Connect, check, check_upload, main, submit, upload

SHA = "b" * 40
RELEASE = Release("v1.2.3", "23")
ENV = dict(GITHUB_REPOSITORY=REPO, GITHUB_EVENT_NAME="workflow_dispatch", GITHUB_REF_PROTECTED="true",
           GITHUB_REF="refs/tags/v1.2.3", GITHUB_REF_NAME="v1.2.3", GITHUB_SHA=SHA, STORE_COMMIT=SHA,
           STORE_ENABLED="true", STORE_OPERATION="upload", STORE_BUILD="23", DRAFT_ID="", TESTED_BUILD_ID="",
           RUNNER_OS="macOS", RUNNER_ENVIRONMENT="github-hosted")


def page(*entries):
    return dict(data=list(entries), links={})


class DispatchTests(unittest.TestCase):
    @patch("store_dispatch.verify_checks")
    @patch("store_dispatch.api")
    @patch("store_dispatch.subprocess.check_output", return_value=SHA)
    def test_gate(self, git, api, checks):
        ref = dict(object=dict(type="commit", sha=SHA))
        history = dict(status="ahead")
        runs = dict(workflow_runs=[dict(run_number=22)])
        api.side_effect = [runs, ref, history]
        self.assertEqual(check(ENV), RELEASE)
        checks.assert_called_once_with(SHA)
        review = dict(ENV, STORE_REVIEW_ENABLED="true", STORE_OPERATION="submit", DRAFT_ID="draft", TESTED_BUILD_ID="123")
        api.side_effect = [ref, history]
        self.assertEqual(check(review), RELEASE)
        for fields in [dict(GITHUB_REF="refs/heads/main"), dict(GITHUB_REF_PROTECTED="false"),
                       dict(GITHUB_REF_NAME="v1.2.3-beta.1", GITHUB_REF="refs/tags/v1.2.3-beta.1"),
                       dict(GITHUB_EVENT_NAME="push"), dict(STORE_COMMIT="a" * 40), dict(STORE_BUILD="0"),
                       dict(STORE_OPERATION="submit", STORE_REVIEW_ENABLED="true"), dict(STORE_OPERATION="release"), dict(DRAFT_ID="draft"),
                       dict(STORE_OPERATION="submit", STORE_REVIEW_ENABLED="true", DRAFT_ID="../other", TESTED_BUILD_ID="123")]:
            with self.subTest(fields=fields), self.assertRaises(ValueError):
                check(dict(ENV, **fields))
        for responses in [[dict(workflow_runs=[dict(run_number=23)])],
                          [runs, dict(object=dict(type="commit", sha="moved"))],
                          [runs, ref, dict(status="diverged")]]:
            api.side_effect = responses
            with self.assertRaises(ValueError):
                check(ENV)

    @patch("store_dispatch.Connect")
    @patch("store_dispatch.api")
    @patch("store_dispatch.subprocess.check_output")
    def test_blocked_operations_never_select_an_environment_or_contact_apple(self, git, api, connect):
        for operation in ("upload", "submit", "Submit", "other", ""):
            for enabled in (None, "false", "true"):
                for review in (None, "false", "true"):
                    if enabled == "true" and (operation == "upload" or (operation == "submit" and review == "true")):
                        continue
                    env = dict(ENV, STORE_OPERATION=operation)
                    if enabled is None:
                        del env["STORE_ENABLED"]
                    else:
                        env["STORE_ENABLED"] = enabled
                    if review is not None:
                        env["STORE_REVIEW_ENABLED"] = review
                    if operation == "submit":
                        env.update(TESTED_BUILD_ID="123", DRAFT_ID="draft")
                    for mode in ("check", "deliver"):
                        with self.subTest(operation=operation, enabled=enabled, review=review, mode=mode):
                            with self.assertRaises(ValueError):
                                main(mode, env)
        git.assert_not_called()
        api.assert_not_called()
        connect.assert_not_called()

    @patch("store_dispatch.verify_checks")
    @patch("store_dispatch.api")
    @patch("store_dispatch.subprocess.check_output", return_value=SHA)
    def test_only_validated_dispatches_emit_the_intended_target(self, git, api, checks):
        ref = dict(object=dict(type="commit", sha=SHA))
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "output"
            env = dict(ENV, GITHUB_OUTPUT=str(path))
            api.side_effect = [dict(workflow_runs=[dict(run_number=22)]), ref, dict(status="identical")]
            main("check", env)
            self.assertEqual(path.read_text(), "target=store-upload\n")
            env.update(STORE_OPERATION="submit", STORE_REVIEW_ENABLED="true", TESTED_BUILD_ID="123", DRAFT_ID="draft")
            api.side_effect = [ref, dict(status="ahead")]
            main("check", env)
            self.assertEqual(path.read_text(), "target=store-upload\ntarget=store-review\n")
            checks.side_effect = ValueError("missing main check")
            api.side_effect = [ref, dict(status="ahead")]
            with self.assertRaisesRegex(ValueError, "missing main check"):
                main("check", env)
            self.assertEqual(len(path.read_text().splitlines()), 2)

    @patch("store_dispatch.subprocess.run")
    @patch("store_dispatch.verify_store")
    @patch.dict(os.environ, XCODE_XCCONFIG_FILE="")
    def test_archive_and_export(self, verify, run):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            client = Mock(auth=["-authenticationKeyID", "example"], side_effect=[
                page(dict(attributes=dict(version="22"))), page(dict(attributes=dict(cfBundleVersion="21")))])
            upload(client, RELEASE, root, "TEAM000000")
            verify.assert_called_once_with(root.parent / "store-archive/Development.xcarchive", RELEASE, "TEAM000000")
            options = plistlib.loads((root / "ExportOptions.plist").read_bytes())
            self.assertEqual((options["method"], options["destination"]), ("app-store-connect", "upload"))
            self.assertFalse(options["manageAppVersionAndBuildNumber"])
            self.assertFalse(options["testFlightInternalTestingOnly"])
            self.assertIn("-exportArchive", run.call_args.args[0])
            run.side_effect = subprocess.CalledProcessError(1, "xcodebuild")
            client.side_effect = [page(), page()]
            with self.assertRaises(subprocess.CalledProcessError):
                upload(client, RELEASE, root, "TEAM000000")
            self.assertEqual(run.call_count, 2)

    def test_archive_wrapper_without_real_keychains(self):
        from test_runner import SECURITY
        for case in ("success", "register", "restore", "archive"):
            with self.subTest(case=case), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                for tool in ("mktemp", "base64", "openssl", "rm", "cut", "python3"):
                    (root / tool).symlink_to(shutil.which(tool))
                stub = root / "security"
                stub.write_text(SECURITY)
                stub.chmod(0o700)
                original = "/tmp/Original Keychain.keychain-db\n"
                (root / "current").write_text(original)
                script = root / "scripts/distribution/store.py"
                script.parent.mkdir(parents=True)
                script.write_text("""
import os, sys
from pathlib import Path
assert sys.argv[1:] == ["v1.2.3", "23", os.environ["RUNNER_TEMP"] + "/store-archive", "--signed"]
assert "STORE_DEVELOPMENT_PASSWORD" not in os.environ
assert "STORE_DEVELOPMENT_P12" not in os.environ
assert "archive.keychain-db" in Path("current").read_text()
Path("attempted").touch()
sys.exit(int(os.environ["CASE"] == "archive"))
""")
                env = dict(ENV, CASE=case, RUNNER_TEMP=tmp, STORE_DEVELOPMENT_P12="ZmFrZQ==",
                           STORE_DEVELOPMENT_PASSWORD="fixture", HOME=tmp, PATH=tmp)
                wrapper = ROOT / "scripts/distribution/store-archive.sh"
                result = subprocess.run(["/bin/bash", wrapper], cwd=root, env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode == 0, case == "success", result.stderr)
                self.assertEqual((root / "attempted").exists(), case != "register")
                self.assertTrue((root / "deleted").exists())
                self.assertEqual((root / "current").read_text(), original)
                self.assertFalse(list(root.glob("store.*")))

    def test_existing_build_and_pending_or_paginated_upload(self):
        for responses in [[page(dict(attributes=dict(version="24")))],
                          [page(), page(dict(attributes=dict(cfBundleVersion="23")))],
                          [dict(data=[], links={"next": "another"})]]:
            with self.assertRaises(ValueError):
                check_upload(Mock(side_effect=responses), RELEASE)

    @patch("store_dispatch.check", return_value=RELEASE)
    @patch("store_dispatch.Connect")
    @patch("store_dispatch.upload")
    def test_wrong_app_stops_before_export_and_cleans_up(self, export, connect, gate):
        connect.return_value.return_value = dict(data=dict(attributes=dict(bundleId="wrong")))
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(ValueError):
                main("deliver", dict(ENV, RUNNER_TEMP=tmp, STORE_PRIVATE_KEY="fixture"))
            self.assertEqual(list(Path(tmp).iterdir()), [])
            export.assert_not_called()

    @patch("store_dispatch.subprocess.run")
    @patch("store_dispatch.http.client.HTTPSConnection")
    def test_api_failure_no_retry_or_response_leak(self, https, run):
        run.return_value = Mock(stdout="", stderr="altool\n\na.b.c\n")
        with patch.dict(os.environ, STORE_KEY_ID="key", STORE_ISSUER_ID="issuer"):
            connect = Connect("placeholder")
        connection = https.return_value
        connection.getresponse.return_value.status = 409
        with self.assertRaisesRegex(ValueError, "409"):
            connect("reviewSubmissions/draft", patch={"data": {}})
        connection.request.assert_called_once()
        self.assertEqual(connection.request.call_args.args[:2], ("PATCH", "/v1/reviewSubmissions/draft"))
        connection.close.assert_called_once()


class ReviewTests(unittest.TestCase):
    def setUp(self):
        self.version = dict(platform=MAC, versionString="1.2.3", releaseType="MANUAL",
                            appVersionState="READY_FOR_REVIEW")
        self.build = dict(version="23", processingState="VALID", expired=False,
                          buildAudienceType="APP_STORE_ELIGIBLE", usesNonExemptEncryption=False)
        self.metadata = dict(locale="en-US", description="Fixture", keywords="sample", supportUrl="https://example.org")
        self.versions = page(dict(id="version", attributes=self.version,
                                  relationships=dict(build=dict(data=dict(type="builds", id="123")))))
        self.versions["included"] = [dict(type="builds", id="123", attributes=self.build),
                                     dict(type="appStoreVersionLocalizations", attributes=self.metadata)]
        self.draft = dict(id="draft", attributes=dict(platform=MAC, state="READY_FOR_REVIEW"),
                          relationships=dict(app=dict(data=dict(id=APP))))
        self.item = dict(attributes=dict(state="READY_FOR_REVIEW"), relationships=dict(
            appStoreVersion=dict(data=dict(type="appStoreVersions", id="version"))))
        self.items = page(self.item)
        self.receipt = dict(data=dict(id="draft", attributes=dict(state="WAITING_FOR_REVIEW")))
        self.client = Mock(side_effect=[self.versions, dict(data=self.draft), self.items, self.receipt])

    def test_only_write_submits_exact_draft(self):
        submit(self.client, RELEASE, "123", "draft")
        self.client.assert_called_with("reviewSubmissions/draft", patch={
            "data": {"type": "reviewSubmissions", "id": "draft", "attributes": {"submitted": True}}})
        self.assertEqual(sum("patch" in c.kwargs for c in self.client.call_args_list), 1)
        self.assertEqual(self.client.call_args_list[0].args, (f"apps/{APP}/appStoreVersions",))

    def test_reject_drift_without_writes(self):
        for target, key, bad in [
            (self.version, "releaseType", "AFTER_APPROVAL"), (self.version, "platform", "IOS"),
            (self.version, "versionString", "1.2.4"), (self.version, "appVersionState", "IN_REVIEW"),
            (self.build, "version", "24"), (self.build, "processingState", "PROCESSING"),
            (self.build, "expired", True), (self.build, "buildAudienceType", "INTERNAL_ONLY"),
            (self.build, "usesNonExemptEncryption", None), (self.metadata, "description", " "),
            (self.draft["attributes"], "state", "WAITING_FOR_REVIEW"),
            (self.draft["relationships"]["app"]["data"], "id", "other"),
            (self.items, "data", [self.item, self.item]), (self.items, "links", {"next": "more"}),
            (self.item["relationships"]["appStoreVersion"]["data"], "id", "other"),
        ]:
            with self.subTest(key=key, bad=bad), patch.dict(target, {key: bad}):
                client = Mock(side_effect=[self.versions, dict(data=self.draft), self.items])
                with self.assertRaises(ValueError):
                    submit(client, RELEASE, "123", "draft")
                self.assertFalse(any("patch" in c.kwargs for c in client.call_args_list))
        with self.assertRaises(ValueError):
            submit(self.client, RELEASE, "456", "draft")

    def test_uncertain_outcome_never_retries(self):
        for result in (TimeoutError(), dict(data=dict(id="draft", attributes=dict(state="READY_FOR_REVIEW")))):
            client = Mock(side_effect=[self.versions, dict(data=self.draft), self.items, result])
            with self.assertRaises((TimeoutError, ValueError)):
                submit(client, RELEASE, "123", "draft")
            self.assertEqual(client.call_count, 4)
