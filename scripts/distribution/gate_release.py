"""Verify the release event and reviewed main revision before each privileged step."""

import json
import os
import re
import subprocess
from pathlib import Path

from archive import Release, require
from notes import read_notes

REPO = "bugdrophq/better-mac-screenshot"
QUALITY = (".github/workflows/quality.yml", "push")
CODEQL = ("dynamic/github-code-scanning/codeql", "dynamic")


def api(path):
    return json.loads(subprocess.check_output(["gh", "api", f"repos/{REPO}/{path}"]))


def event(env):
    require(env["GITHUB_REPOSITORY"] == REPO, "Unexpected repository")
    require(env["GITHUB_REF_PROTECTED"] == "true", "Protect the release ref first")
    require(re.fullmatch("[a-f0-9]{40}", env["GITHUB_SHA"]), "Expected a commit SHA")
    qa = env["GITHUB_EVENT_NAME"] == "workflow_dispatch"
    if qa:
        require(env["GITHUB_REF"] == "refs/heads/main", "QA runs only from main")
        tag = env["QA_VERSION"]
    else:
        require(env["GITHUB_EVENT_NAME"] == "push" and env["GITHUB_REF"].startswith("refs/tags/"),
                "Expected a version tag")
        tag = env["GITHUB_REF"][len("refs/tags/"):]
    return Release(tag, env["GITHUB_RUN_NUMBER"]), qa


def verify_revision(sha, release, qa):
    require(api("commits/main")["sha"] == sha, "Release candidate must match the current main commit")
    if not qa:
        # cut-release uses lightweight tags. Reject moved tags and annotated tag objects.
        ref = api("git/ref/tags/" + release.tag)["object"]
        require(ref["type"] == "commit" and ref["sha"] == sha, "Release tag changed")
    verify_checks(sha)


def verify_checks(sha):
    pulls = api(f"commits/{sha}/pulls")
    require(any(p["merged_at"] and p["base"]["ref"] == "main" and p["merge_commit_sha"] == sha for p in pulls),
            "Expected a merged main PR")
    runs = api(f"actions/runs?head_sha={sha}&per_page=100")["workflow_runs"]
    for path, trigger in (QUALITY, CODEQL):
        matches = [r for r in runs if r["head_sha"] == sha and r["head_branch"] == "main"
                   and r["event"] == trigger and r["path"] == path]
        latest = max(matches, key=lambda item: item["id"], default=None)
        require(latest and latest["status"] == "completed" and latest["conclusion"] == "success",
                f"Missing or unsuccessful {path} on main")


def gate():
    release, qa = event(os.environ)
    sha = os.environ["GITHUB_SHA"]
    require(subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip() == sha, "Wrong checkout")
    if not qa:
        read_notes(release)
    verify_revision(sha, release, qa)
    return release, qa


if __name__ == "__main__":
    candidate, _ = gate()
    with Path(os.environ["GITHUB_OUTPUT"]).open("a") as output:
        print("tag=" + candidate.tag, file=output)
