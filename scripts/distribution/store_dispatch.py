"""Separate, manual Store operations. Never release, create metadata or replace a build."""

import http.client
import json
import os
import plistlib
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import urlencode

from archive import BUNDLE_ID, Release, require
from gate_release import REPO, api, verify_checks
from store import verify_store

APP = "6853350419"
MAC = "MAC_OS"


def target_environment(env):
    require(env.get("STORE_ENABLED") == "true", "Store delivery is disabled")
    operation = env["STORE_OPERATION"]
    if operation == "upload":
        return "store-upload"
    require(operation == "submit", "Expected upload or submit")
    require(env.get("STORE_REVIEW_ENABLED") == "true", "Store review submission is disabled")
    return "store-review"


def check(env):
    target = target_environment(env)
    require(env["GITHUB_REPOSITORY"] == REPO and env["GITHUB_EVENT_NAME"] == "workflow_dispatch"
            and env["GITHUB_REF_PROTECTED"] == "true", "Dispatch from a protected version tag")
    release = Release(env["GITHUB_REF_NAME"], env["STORE_BUILD"])
    require(not release.beta and env["GITHUB_REF"] == f"refs/tags/{release.tag}", "Stable tag required")
    sha = env["STORE_COMMIT"]
    require(re.fullmatch("[a-f0-9]{40}", sha) and sha == env["GITHUB_SHA"]
            and sha == subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip(),
            "Expected the reviewed commit")
    if target == "store-upload":
        require(not env["TESTED_BUILD_ID"] and not env["DRAFT_ID"], "Unexpected review inputs")
        direct = api("actions/workflows/distribution.yml/runs?per_page=1")["workflow_runs"][0]
        require(int(release.build) > direct["run_number"], "Choose a build above the DMG counter")
    else:
        require(env["STORE_OPERATION"] == "submit" and all(
            re.fullmatch(r"[a-zA-Z0-9-]+", env[key]) for key in ("DRAFT_ID", "TESTED_BUILD_ID")),
            "Submit requires a tested build ID and a ready draft ID")

    ref = api("git/ref/tags/" + release.tag)["object"]
    require(ref["type"] == "commit" and ref["sha"] == sha, "Tag must point directly to the reviewed SHA")
    # Main may have advanced during TestFlight acceptance.
    require(api(f"compare/{sha}...main")["status"] in ("identical", "ahead"), "Tag outside main")
    verify_checks(sha)
    return release


class Connect:
    def __init__(self, key):
        self.auth = ["-authenticationKeyPath", str(key), "-authenticationKeyID", os.environ["STORE_KEY_ID"],
                     "-authenticationKeyIssuerID", os.environ["STORE_ISSUER_ID"]]
        # altool versions differ in which stream carries the token. Never log either.
        result = subprocess.run(["xcrun", "altool", "--generate-jwt", "--apiKey", self.auth[3],
                                 "--apiIssuer", self.auth[5], "--p8-file-path", str(key)],
                                capture_output=True, text=True, check=True)
        tokens = re.findall(r"^[\w-]+\.[\w-]+\.[\w-]+$", result.stdout + "\n" + result.stderr, re.M)
        require(len(tokens) == 1, "Unable to get Apple API authorization")
        self.token = tokens[0]

    def __call__(self, path, *, patch=None, **params):
        connection = http.client.HTTPSConnection("api.appstoreconnect.apple.com", timeout=45)
        try:
            route = "/v1/" + path + ("?" + urlencode(params) if params else "")
            connection.request("PATCH" if patch else "GET", route, json.dumps(patch) if patch else None,
                               {"Authorization": "Bearer " + self.token, "Content-Type": "application/json"})
            response = connection.getresponse()
            require(response.status == 200, f"Apple HTTP {response.status} on {path}. Inspect before retry.")
            return json.loads(response.read())
        finally:
            connection.close()


def only(page):
    require(len(page["data"]) == 1 and not page["links"].get("next"), "Expected exactly one result")
    return page["data"][0]


def included(page, parent, relation, kind):
    link = parent["relationships"][relation]["data"]
    require(link["type"] == kind, "Unexpected relationship")
    item, = [row for row in page["included"] if row["type"] == kind and row["id"] == link["id"]]
    return item


def check_upload(client, release):
    for resource, field, filters in (
        ("builds", "version", {"filter[app]": APP, "filter[preReleaseVersion.platform]": MAC}),
        (f"apps/{APP}/buildUploads", "cfBundleVersion", {"filter[platform]": MAC}),
    ):
        page = client(resource, limit=200, **filters)
        require(not page["links"].get("next"), "Review paginated Apple build history before uploading")
        for record in page["data"]:
            number = record["attributes"][field]
            require(re.fullmatch("[0-9]+", number) and int(number) < int(release.build),
                    "Build already used or below the Apple counter")


def upload(client, release, directory, team):
    archive = directory.parent / "store-archive/Development.xcarchive"
    require(re.fullmatch("[A-Z0-9]{10}", team) and not os.environ.get("XCODE_XCCONFIG_FILE"),
            "Check the Store team and signing environment")
    verify_store(archive, release, team)
    check_upload(client, release)
    options = directory / "ExportOptions.plist"
    options.write_bytes(plistlib.dumps(dict(method="app-store-connect", destination="upload",
                                           signingStyle="automatic", teamID=team, uploadSymbols=True,
                                           testFlightInternalTestingOnly=False, manageAppVersionAndBuildNumber=False)))
    print(f"Uploading {release.version} ({release.build}). Check Apple before any retry.", flush=True)
    subprocess.run(["xcodebuild", "-exportArchive", "-archivePath", archive, "-exportPath", directory / "export",
                    "-exportOptionsPlist", options, "-allowProvisioningUpdates", *client.auth], check=True)
    print("Upload command succeeded. Verify processing and record the Apple build ID before testing.")


def submit(client, release, build_id, draft_id):
    # A human selects the tested build and prepares all listing and compliance fields in Connect.
    versions = client(f"apps/{APP}/appStoreVersions", include="build,appStoreVersionLocalizations",
                      **{"filter[platform]": MAC, "filter[versionString]": release.version})
    version = only(versions)
    attrs = version["attributes"]
    require(attrs["platform"] == MAC and attrs["versionString"] == release.version
            and attrs["releaseType"] == "MANUAL" and attrs["appVersionState"] == "READY_FOR_REVIEW",
            "Prepare the matching macOS version with manual release")
    build = included(versions, version, "build", "builds")
    b = build["attributes"]
    require(build["id"] == build_id and b["version"] == release.build and b["processingState"] == "VALID"
            and b["expired"] is False and b["buildAudienceType"] == "APP_STORE_ELIGIBLE"
            and b["usesNonExemptEncryption"] is False, "Check tested build, audience and encryption")
    require(any(row["type"] == "appStoreVersionLocalizations" and row["attributes"]["locale"] == "en-US"
                and all((row["attributes"].get(field) or "").strip()
                        for field in ("description", "keywords", "supportUrl")) for row in versions["included"]),
            "Complete the English (U.S.) listing")

    path = "reviewSubmissions/" + draft_id
    draft = client(path, include="app")["data"]
    require(draft["id"] == draft_id and draft["relationships"]["app"]["data"]["id"] == APP
            and draft["attributes"]["state"] == "READY_FOR_REVIEW"
            and draft["attributes"].get("platform") in (None, MAC), "Check draft app, platform and status")
    item = only(client(path + "/items", include="appStoreVersion"))
    require(item["attributes"]["state"] == "READY_FOR_REVIEW" and
            item["relationships"]["appStoreVersion"]["data"] == {"type": "appStoreVersions", "id": version["id"]},
            "Expected only the selected macOS version in the draft")
    print(f"Submitting {draft_id} with {release.version} ({release.build}), build ID {build_id}. "
          "Reconcile any interruption in App Store Connect before retrying.", flush=True)
    receipt = client(path, patch={"data": {"type": "reviewSubmissions", "id": draft_id,
                                           "attributes": {"submitted": True}}})["data"]
    require(receipt["id"] == draft_id and receipt["attributes"]["state"] in ("WAITING_FOR_REVIEW", "IN_REVIEW"),
            "Unconfirmed result. Check the existing submission in App Store Connect.")
    print("Confirmed:", draft_id, receipt["attributes"]["state"])


def main(mode, env):
    require(env["RUNNER_ENVIRONMENT"] == "github-hosted" and env["RUNNER_OS"] == "macOS",
            "Use a disposable GitHub-hosted Mac")
    release = check(env)
    if mode == "check":
        # Only an exact, validated operation may select a protected environment.
        with Path(env["GITHUB_OUTPUT"]).open("a") as output:
            print("target=" + target_environment(env), file=output)
        return
    require(mode == "deliver", "Expected check or deliver")
    with tempfile.TemporaryDirectory(dir=env["RUNNER_TEMP"]) as tmp:
        key = Path(tmp) / "AuthKey.p8"
        key.write_text(env.pop("STORE_PRIVATE_KEY"))
        client = Connect(key)
        require(client(f"apps/{APP}")["data"]["attributes"]["bundleId"] == BUNDLE_ID, "Unexpected app")
        if env["STORE_OPERATION"] == "upload":
            upload(client, release, Path(tmp), env["APPLE_TEAM_ID"])
        else:
            submit(client, release, env["TESTED_BUILD_ID"], env["DRAFT_ID"])


if __name__ == "__main__":
    main(sys.argv[1], os.environ)
