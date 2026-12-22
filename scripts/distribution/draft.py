"""Create one draft after verifying the exact output of this run's signing job."""

import json
import os
import subprocess
from pathlib import Path

from archive import require
from gate_release import REPO, gate
from image import checksum
from notes import read_notes


def create(release, folder, sha, digest):
    image = folder / "BugDrop.dmg"
    line = checksum(image)
    require(line.split()[0] == digest, "Handoff digest mismatch")
    sidecar = image.with_suffix(".dmg.sha256")
    sidecar.write_text(line)

    # List drafts as well as published releases and fail closed on API errors.
    existing = subprocess.check_output(["gh", "api", "--paginate", "--slurp",
                                        f"repos/{REPO}/releases?per_page=100"])
    require(not any(r["tag_name"] == release.tag for page in json.loads(existing) for r in page),
            "Release or partial draft already exists. Inspect it before recovery.")
    notes = subprocess.check_output([
        "gh", "api", "--method", "POST", f"repos/{REPO}/releases/generate-notes",
        "-f", "tag_name=" + release.tag, "-f", "target_commitish=" + sha, "--jq", ".body",
    ], text=True)
    body = f"BugDrop {release.tag} • build {release.build} • macOS 15+ • Apple Silicon and Intel\n\n{read_notes(release)}\n\n{notes}"
    command = ["gh", "release", "create", release.tag, "--repo", REPO, "--verify-tag", "--draft",
               "--title", "BugDrop " + release.tag, "--notes-file", "-", "--target", sha]
    if release.beta:
        command.append("--prerelease")
    subprocess.run([*command, image, sidecar], input=body, text=True, check=True)
    record = json.loads(subprocess.check_output(["gh", "release", "view", release.tag, "--repo", REPO,
                                                 "--json", "isDraft,isPrerelease,assets"]))
    require(record["isDraft"] and record["isPrerelease"] == release.beta, "Check draft visibility")
    assets = {a["name"]: (a["size"], a["digest"]) for a in record["assets"] if a["state"].lower() == "uploaded"}
    expected = {p.name: (p.stat().st_size, "sha256:" + checksum(p).split()[0]) for p in (image, sidecar)}
    require(assets == expected and len(record["assets"]) == 2, "Incomplete or mismatched draft assets")


if __name__ == "__main__":
    candidate, qa = gate()
    require(not qa, "QA cannot create a draft")
    create(candidate, Path(os.environ["RUNNER_TEMP"]) / "verified",
           os.environ["GITHUB_SHA"], os.environ["EXPECTED_DIGEST"])
