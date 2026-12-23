"""Keep a short reviewed summary for every tag, including beta tags."""

from archive import APP_NAME, ROOT, require


def notes_path(release):
    return ROOT / "docs" / "releases" / (release.tag + ".md")


def read_notes(release):
    path = notes_path(release)
    require(not path.is_symlink(), "Expected a regular release notes file")
    heading, _, body = path.read_text(encoding="utf-8").partition("\n")
    require(heading == f"# {APP_NAME} {release.tag}", "Notes heading and version disagree")
    require(body.strip() and "TODO" not in body.upper(), "Finish release notes first")
    return body.strip()
