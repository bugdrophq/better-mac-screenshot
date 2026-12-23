"""Prepare local release notes or ask the maintainer to create one lightweight tag."""

import argparse
import os
import subprocess

from archive import APP_NAME, ROOT, TAG, Release, require
from gate_release import REPO, api, verify_revision
from notes import notes_path, read_notes


def tag_order(tag):
    match = TAG.fullmatch(tag)
    number = tuple(int(n) for n in match[1].split("."))
    return (*number, match[2] is None, int(match[2] or 0))


def check_order(tag, tags):
    for prior in tags:
        if TAG.fullmatch(prior):
            require(tag_order(tag) > tag_order(prior), f"Choose a version newer than {prior}")


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def candidate(release):
    require(not git("status", "--porcelain"), "Release checkout must be clean")
    remote = git("remote", "get-url", "--push", "--all", "origin")
    require(remote.removesuffix(".git") in (f"https://github.com/{REPO}", f"git@github.com:{REPO}",
                                           f"ssh://git@github.com/{REPO}"), "Unexpected release remote")
    sha = git("rev-parse", "HEAD")
    read_notes(release)
    path = notes_path(release)
    relative = path.relative_to(ROOT).as_posix()
    committed = subprocess.check_output(["git", "show", f"{sha}:{relative}"], cwd=ROOT)
    require(committed == path.read_bytes(), "Release notes must match the reviewed commit")
    verify_revision(sha, release, qa=True)
    refs = git("ls-remote", "--tags", "--refs", remote, "refs/tags/v*")
    check_order(release.tag, [line.split("refs/tags/")[1] for line in refs.splitlines()])
    require(api("actions/variables/RELEASE_ENABLED")["value"] == "true", "Distribution is disabled")
    return sha


def cut(release):
    sha = candidate(release)
    print(f"Create {release.tag} at {sha} in {REPO}. This starts distribution validation.")
    require(input("Type the full tag to continue > ") == release.tag, "Cancelled")
    require(candidate(release) == sha, "Candidate changed during confirmation")
    # Push only this ref. No local tag or other branches are created.
    subprocess.run(["git", "push", "--no-follow-tags", "origin", f"{sha}:refs/tags/{release.tag}"],
                   cwd=ROOT, check=True)


def prepare(release):
    path = notes_path(release)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("x") as stream:
        stream.write(f"# {APP_NAME} {release.tag}\n\n- TODO replace with user-facing changes.\n")
    print(f"Edit {path.relative_to(ROOT)} and submit it for review before tagging.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("action", choices=("prepare", "cut"))
    args = parser.parse_args()
    # The actual build number is assigned only by the distribution workflow.
    version = Release("v" + os.environ.get("VERSION", ""), "1")
    (prepare if args.action == "prepare" else cut)(version)
