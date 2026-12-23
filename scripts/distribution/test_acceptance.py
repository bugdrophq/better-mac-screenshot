import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from archive import ROOT, Release
from cut import candidate, check_order, cut, prepare
from notes import notes_path, read_notes

BETA = Release("v0.1.0-beta.1", "1")
SHA = "a" * 40


class AcceptanceTests(unittest.TestCase):
    def test_order(self):
        tags = ["v0.1.0-beta.9", "v0.0.9", "unrelated"]
        check_order("v0.1.0-beta.10", tags)
        check_order("v0.1.0", tags)
        for tag in ("v0.1.0-beta.9", "v0.1.0-beta.2", "v0.0.8"):
            with self.assertRaises(ValueError):
                check_order(tag, tags)
        with self.assertRaises(ValueError):
            check_order("v0.1.0-beta.10", ["v0.1.0"])

    def test_notes_require_a_reviewable_summary(self):
        with tempfile.TemporaryDirectory() as temp, patch("notes.ROOT", Path(temp)), patch("cut.ROOT", Path(temp)):
            with patch("builtins.print"):
                prepare(BETA)
            path = notes_path(BETA)
            self.assertEqual(path.read_text().splitlines()[0], "# Better Screenshot v0.1.0-beta.1")
            with self.assertRaises(FileExistsError):
                prepare(BETA)
            with self.assertRaises(ValueError):
                read_notes(BETA)
            path.write_text("# BugDrop v0.1.0-beta.1\n\nOld title")
            with self.assertRaises(ValueError):
                read_notes(BETA)
            path.write_text("# Better Screenshot v1.0.0\n\nSomething changed")
            with self.assertRaises(ValueError):
                read_notes(BETA)
            path.write_text("# Better Screenshot v0.1.0-beta.1\n\nPin a detail on a screenshot.")
            self.assertEqual(read_notes(BETA), "Pin a detail on a screenshot.")

    @patch("cut.git")
    def test_checkout_must_be_clean_and_canonical(self, git):
        for responses in (["modified"], ["", "https://github.com/other/owner.git"]):
            git.side_effect = responses
            with self.assertRaises(ValueError):
                candidate(BETA)

    @patch("cut.verify_revision")
    @patch("cut.subprocess.check_output")
    @patch("cut.git")
    def test_notes_must_match_the_exact_commit(self, git, show, verify):
        with tempfile.TemporaryDirectory() as temp, patch("notes.ROOT", Path(temp)), patch("cut.ROOT", Path(temp)):
            path = notes_path(BETA)
            path.parent.mkdir(parents=True)
            path.write_text("# Better Screenshot v0.1.0-beta.1\n\nPin a detail on a screenshot.")
            git.side_effect = ["", "https://github.com/bugdrophq/better-mac-screenshot.git", SHA] * 2
            show.side_effect = [subprocess.CalledProcessError(128, "git"), b"different notes"]
            for error in (subprocess.CalledProcessError, ValueError):
                with self.assertRaises(error):
                    candidate(BETA)
                show.assert_called_with(["git", "show", f"{SHA}:docs/releases/{BETA.tag}.md"], cwd=Path(temp))
            verify.assert_not_called()

    @patch("builtins.print")
    @patch("cut.subprocess.run")
    @patch("cut.candidate")
    @patch("builtins.input")
    def test_no_tag_on_cancel_or_change(self, confirm, check, run, log):
        check.return_value = SHA
        confirm.return_value = "no"
        with self.assertRaises(ValueError):
            cut(BETA)
        confirm.return_value = BETA.tag
        check.side_effect = [SHA, "b" * 40]
        with self.assertRaises(ValueError):
            cut(BETA)
        run.assert_not_called()
        check.side_effect = None
        cut(BETA)
        run.assert_called_once_with(["git", "push", "--no-follow-tags", "origin", f"{SHA}:refs/tags/{BETA.tag}"],
                                    cwd=ROOT, check=True)

    def test_signing_runner_rejects_missing_credentials(self):
        # Never inherit the operator's local credentials or invoke the security utility.
        script = ROOT / "scripts/distribution/sign-runner.sh"
        result = subprocess.run(["/bin/bash", script], env={"PATH": "/nonexistent"}, capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b"DEVELOPER_ID_CERT_BASE64", result.stderr)

    def test_handoff_requires_a_long_single_line(self):
        for phrase in ("short", "abc\n" + "y" * 32, "x" * 32 + "\r"):
            env = {"HANDOFF_PASSPHRASE": phrase, "PATH": "/nonexistent"}
            result = subprocess.run(["/bin/bash", ROOT / "scripts/distribution/handoff.sh", "seal"],
                                    env=env, capture_output=True)
            self.assertEqual(result.returncode, 2)
