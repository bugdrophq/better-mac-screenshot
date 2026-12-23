import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from archive import Release
from draft import create
from gate_release import CODEQL, QUALITY, REPO, event, verify_revision
from image import checksum

SHA = "a" * 40
BETA = Release("v1.2.3-beta.1", "5")
ENV = dict(GITHUB_REPOSITORY=REPO, GITHUB_REF_PROTECTED="true", GITHUB_SHA=SHA, GITHUB_RUN_NUMBER="5",
           GITHUB_EVENT_NAME="push", GITHUB_REF=f"refs/tags/{BETA.tag}")


class AutomationTests(unittest.TestCase):
    def test_only_protected_tags_or_main_qa(self):
        self.assertEqual(event(ENV), (BETA, False))
        qa = dict(ENV, GITHUB_EVENT_NAME="workflow_dispatch", GITHUB_REF="refs/heads/main", QA_VERSION=BETA.tag)
        self.assertEqual(event(qa), (BETA, True))
        for invalid in (dict(ENV, GITHUB_REPOSITORY="example/fork"), dict(ENV, GITHUB_REF_PROTECTED="false"),
                        dict(ENV, GITHUB_EVENT_NAME="pull_request"), dict(ENV, GITHUB_REF="refs/heads/v1.2.3"),
                        dict(qa, GITHUB_REF="refs/heads/dev")):
            with self.assertRaises(ValueError):
                event(invalid)

    @patch("gate_release.api")
    def test_tag_retarget_and_late_failure(self, api):
        runs = [dict(head_branch="main", head_sha=SHA, event=trigger, path=path, id=1,
                     conclusion="success", status="completed") for path, trigger in [QUALITY, CODEQL]]
        pull = dict(merged_at="yesterday", merge_commit_sha=SHA, base={"ref": "main"})
        responses = [{"sha": SHA}, {"object": {"type": "commit", "sha": SHA}}, [pull], {"workflow_runs": runs}]
        api.side_effect = responses
        verify_revision(SHA, BETA, False)
        for i, bad in enumerate(({"sha": "moved"}, {"object": {"type": "commit", "sha": "other"}},
                                 [], {"workflow_runs": runs + [dict(runs[0], id=2, conclusion="failure")]})):
            api.side_effect = responses[:i] + [bad] + responses[i + 1:]
            with self.assertRaises(ValueError):
                verify_revision(SHA, BETA, False)

    @patch("draft.read_notes", return_value="User-facing changes")
    @patch("draft.subprocess.run")
    @patch("draft.subprocess.check_output")
    def test_draft_only(self, query, run, notes):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            image = folder / "BetterScreenshot.dmg"
            image.write_bytes(b"payload")
            digest = checksum(image).split()[0]
            with self.assertRaises(ValueError):
                create(BETA, folder, SHA, "wrong")
            query.assert_not_called()
            query.return_value = json.dumps([[{"tag_name": BETA.tag}]])
            with self.assertRaises(ValueError):
                create(BETA, folder, SHA, digest)
            run.assert_not_called()
            for release in [BETA, Release("v1.2.3", "6")]:
                assets = [dict(name=p.name, state="uploaded", size=p.stat().st_size,
                               digest="sha256:" + checksum(p).split()[0]) for p in folder.iterdir()]
                record = {"isDraft": True, "isPrerelease": release.beta, "assets": assets}
                query.side_effect = ["[[]]", "Release notes", json.dumps(record)]
                create(release, folder, SHA, digest)
                self.assertIn("User-facing changes", run.call_args.kwargs["input"])
                command = run.call_args.args[0]
                self.assertEqual(command[-2:], [image, folder / "BetterScreenshot.dmg.sha256"])
                title = f"Better Screenshot {release.tag}"
                self.assertEqual(command[command.index("--title") + 1], title)
                self.assertTrue(run.call_args.kwargs["input"].startswith(title + " •"))
                self.assertIn("--draft", command)
                self.assertIn("--verify-tag", command)
                self.assertNotIn("--clobber", command)
                self.assertEqual("--prerelease" in command, release.beta)
                record["assets"][0]["digest"] = "sha256:altered"
                query.side_effect = ["[[]]", "Release notes", json.dumps(record)]
                with self.assertRaises(ValueError):
                    create(release, folder, SHA, digest)
