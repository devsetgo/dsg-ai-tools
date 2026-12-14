#!/usr/bin/env python3
"""Fail when a devsetgo-libs reference is behind its library's latest release.

Each skills/devsetgo-libs/references/*.md starts with
  Written for version <v>. ... Source: https://github.com/<owner>/<repo>.
This compares <v> with the repo's latest GitHub release (a leading "v" on
either side is ignored). Run weekly by .github/workflows/lib-refs.yml; to
refresh a stale reference, follow .github/lib-reference-spec.md.
Uses GITHUB_TOKEN if set (higher API rate limit).
"""
import json
import os
import re
import sys
import urllib.request
from pathlib import Path

REFS = Path(__file__).resolve().parents[2] / "skills" / "devsetgo-libs" / "references"
HEADER = re.compile(r"Written for version (\S+?)\.?\s.*?Source: https://github\.com/([\w.-]+/[\w.-]+?)\.?\s*$", re.M)


def latest_release(repo):
    req = urllib.request.Request(f"https://api.github.com/repos/{repo}/releases/latest",
                                 headers={"Accept": "application/vnd.github+json"})
    token = os.environ.get("GITHUB_TOKEN")
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)["tag_name"]


def main():
    stale, errors = [], []
    for ref in sorted(REFS.glob("*.md")):
        m = HEADER.search(ref.read_text())
        if not m:
            errors.append(f"{ref.name}: no 'Written for version ... Source: https://github.com/<owner>/<repo>' line")
            continue
        written, repo = m.group(1), m.group(2)
        try:
            latest = latest_release(repo)
        except Exception as e:  # network or API error: report, don't guess
            errors.append(f"{ref.name}: couldn't read the latest release of {repo} ({e})")
            continue
        if written.lstrip("v") != latest.lstrip("v"):
            stale.append(f"{ref.name}: written for {written}, latest release of {repo} is {latest}")
        else:
            print(f"ok: {ref.name} ({written})")
    for line in stale:
        print(f"STALE: {line}")
    for line in errors:
        print(f"ERROR: {line}")
    if stale:
        print("Refresh each stale reference by following .github/lib-reference-spec.md.")
    return 1 if stale or errors else 0


if __name__ == "__main__":
    sys.exit(main())
