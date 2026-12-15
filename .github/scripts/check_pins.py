#!/usr/bin/env python3
"""Fail when a hand-maintained version pin is behind upstream.

Dependabot bumps only the workflows' actions. This covers the other pins,
read straight from the files that hold them (so there's no second copy
to keep in step):
  - the Claude Code CLI in .github/workflows/skill-lint.yml   (npm latest)
  - kubernetes-mcp-server's VERSION in mcp/kubernetes.sh      (npm latest)
  - the sonarsource/sonarqube-mcp tag in mcp/sonarqube.sh     (Docker Hub)
  - the mcp/dockerhub digest in mcp/dockerhub.sh              (Docker Hub)
A Docker pin is current when it resolves to the same digest as the
image's `latest` tag. That matters because sonarqube-mcp publishes one
image under several tag schemes (e.g. 1.34.0.5518 and 2026.6.0), so
comparing tag names would report a pin as stale when it isn't.
Run weekly by .github/workflows/pins.yml. To update a pin, edit the file
named in the report, then run that file's tests.
"""
import json
import re
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def get_json(url):
    req = urllib.request.Request(url, headers={"Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


def npm_latest(package):
    return get_json(f"https://registry.npmjs.org/{package}/latest")["version"]


def hub_tag(repo, tag):
    return get_json(f"https://hub.docker.com/v2/repositories/{repo}/tags/{tag}")


def hub_latest(repo):
    """Return the digest of the image's `latest` tag and the version tags that share it."""
    digest = hub_tag(repo, "latest")["digest"]
    tags = get_json(f"https://hub.docker.com/v2/repositories/{repo}/tags?page_size=25&ordering=last_updated")
    names = [t["name"] for t in tags["results"] if t.get("digest") == digest and t["name"] != "latest"]
    return digest, names


def pin(path, pattern):
    m = re.search(pattern, (ROOT / path).read_text(), re.M)
    if not m:
        raise LookupError(f"no pin matching {pattern!r} in {path}")
    return m.group(1)


def check_npm(path, pattern, package):
    pinned = pin(path, pattern)
    latest = npm_latest(package)
    if pinned != latest:
        return f"{path}: {package} pinned at {pinned}, latest is {latest}"
    print(f"ok: {package} {pinned} ({path})")


def check_hub_tag(path, pattern, repo):
    pinned = pin(path, pattern)
    digest, names = hub_latest(repo)
    if hub_tag(repo, pinned)["digest"] != digest:
        return f"{path}: {repo}:{pinned} is not latest; latest is tagged {', '.join(names) or digest}"
    print(f"ok: {repo}:{pinned} ({path})")


def check_hub_digest(path, pattern, repo):
    pinned = pin(path, pattern)
    digest, _ = hub_latest(repo)
    if pinned != digest:
        return f"{path}: {repo} pinned at {pinned}, latest is {digest}"
    print(f"ok: {repo}@{pinned} ({path})")


CHECKS = [
    (check_npm, ".github/workflows/skill-lint.yml", r"@anthropic-ai/claude-code@(\S+)", "@anthropic-ai/claude-code"),
    (check_npm, "mcp/kubernetes.sh", r"^VERSION=(\S+)", "kubernetes-mcp-server"),
    (check_hub_tag, "mcp/sonarqube.sh", r"sonarsource/sonarqube-mcp:([\w.-]+)", "sonarsource/sonarqube-mcp"),
    (check_hub_digest, "mcp/dockerhub.sh", r"mcp/dockerhub@(sha256:[0-9a-f]{64})", "mcp/dockerhub"),
]


def main():
    stale, errors = [], []
    for check, *args in CHECKS:
        try:
            result = check(*args)
        except Exception as e:  # missing pin, network or API error: report, don't guess
            errors.append(f"{args[0]}: couldn't check ({e})")
            continue
        if result:
            stale.append(result)
    for line in stale:
        print(f"STALE: {line}")
    for line in errors:
        print(f"ERROR: {line}")
    return 1 if stale or errors else 0


if __name__ == "__main__":
    sys.exit(main())
