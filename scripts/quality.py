"""Time existing Quality commands without buffering their output or changing their status."""

import json
import os
import subprocess
import sys
import time
from pathlib import Path


PHASES = {
    "xcode": "Xcode version",
    "swift": "Swift version",
    "tools": "Install pinned tools",
    "distribution": "Distribution tests",
    "format": "Swift formatting",
    "lint": "SwiftLint",
    "project": "Generate Xcode project",
    "test": "Debug build and tests",
    "release": "Clean Release build",
    "periphery": "Unused code",
    "drift": "Verify checked-in Xcode project",
}


def record(phase):
    return Path(os.environ["RUNNER_TEMP"]) / f"quality-{phase}.json"


def run(phase, command):
    label = PHASES[phase]
    print(f"::group::{label}", flush=True)
    start = time.monotonic()
    try:
        status = subprocess.call(command)
        if status < 0:
            status = 128 - status
    except OSError as error:
        print(error, file=sys.stderr)
        status = 127 if isinstance(error, FileNotFoundError) else 126
    elapsed = time.monotonic() - start
    print("::endgroup::")
    print(f"{label} finished in {elapsed:.2f}s (exit {status})")
    if "RUNNER_TEMP" not in os.environ:
        return status
    try:
        record(phase).write_text(json.dumps([status, elapsed]))
    except OSError as error:
        print(f"::warning::Could not record {label} timing: {error}")
    return status


def summarize():
    rows = []
    first_failure = None
    for phase, label in PHASES.items():
        try:
            status, elapsed = json.loads(record(phase).read_text())
            if type(status) is not int or type(elapsed) not in (int, float):
                raise ValueError("Invalid timing record")
        except (OSError, TypeError, ValueError) as error:
            result = "Not run" if first_failure and isinstance(error, FileNotFoundError) else "No data"
            rows.append(f"| {label} | {result} | — |")
            continue
        result = f"Failed (exit {status})" if status else "Passed"
        if status and not first_failure:
            first_failure = label
        rows.append(f"| {label} | {result} | {elapsed:.2f}s |")
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
        print("## Quality\n", file=summary)
        if first_failure:
            print(f"**First failure — {first_failure}**\n", file=summary)
        print("| Phase | Result | Duration |\n| --- | --- | ---: |", file=summary)
        print(*rows, sep="\n", file=summary)


if __name__ == "__main__":
    if sys.argv[1] == "summary":
        summarize()
    else:
        sys.exit(run(sys.argv[1], sys.argv[2:]))
