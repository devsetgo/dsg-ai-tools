#!/usr/bin/env python3
"""Set, unset, or check one key in a Claude Code settings.json.

Used by install.sh, e.g. for DSG_SUBAGENT_MODEL -> env.CLAUDE_CODE_SUBAGENT_MODEL
and the marketplace's autoUpdate flag. Only the named key is touched; the rest
of the file is left as it was.

usage: settings_json.py {set|update|unset|check} SETTINGS_JSON KEY.PATH [JSON_VALUE]
       KEY.PATH is dot-separated (keys must not contain dots); JSON_VALUE is
       parsed as JSON, e.g. true or '"sonnet"'. update is set, but only
       when the parent object already exists. unset also drops parent
       objects it leaves empty.
exit:  0 ok / already in the wanted state, 1 check failed or update's
       parent missing (file unchanged),
       3 settings.json unreadable (left untouched)
"""
import json
import os
import sys
import tempfile


class Unreadable(Exception):
    """settings.json exists but isn't a JSON object; never overwrite it."""


def load(path):
    """Return (resolved path, data). Raises Unreadable."""
    # Write through a symlinked settings.json (e.g. someone else's dotfiles)
    # rather than replacing the link with a regular file.
    path = os.path.realpath(path)
    if not os.path.exists(path):
        return path, {}
    try:
        with open(path) as f:
            data = json.load(f)
    except (OSError, ValueError) as e:
        raise Unreadable(f"{path}: can't parse ({e}); not modifying it.")
    if not isinstance(data, dict):
        raise Unreadable(f"{path}: top level isn't a JSON object; not modifying it.")
    return path, data


def save(path, data):
    """Atomically replace path with data, keeping the file's mode."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".settings-")
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(data, f, indent=2)
            f.write("\n")
        if os.path.exists(path):
            os.chmod(tmp, os.stat(path).st_mode & 0o777)
        os.replace(tmp, path)
    except BaseException:
        os.unlink(tmp)
        raise


def main():
    mode, path, dotted = sys.argv[1:4]
    value = json.loads(sys.argv[4]) if len(sys.argv) > 4 else None
    keys = dotted.split(".")
    try:
        path, data = load(path)
    except Unreadable as e:
        print(e, file=sys.stderr)
        return 3

    # Walk to the parent object, remembering the chain for unset's cleanup.
    chain = [data]
    for k in keys[:-1]:
        nxt = chain[-1].get(k)
        if not isinstance(nxt, dict):
            if mode != "set":
                return 0 if mode == "unset" else 1
            nxt = chain[-1][k] = {}
        chain.append(nxt)
    parent, leaf = chain[-1], keys[-1]

    if mode == "check":
        return 0 if leaf in parent and parent[leaf] == value else 1

    before = json.dumps(data, sort_keys=True)
    if mode in ("set", "update"):
        parent[leaf] = value
    elif leaf in parent:
        del parent[leaf]
        for i in range(len(chain) - 1, 0, -1):
            if chain[i]:
                break
            del chain[i - 1][keys[i - 1]]
    if json.dumps(data, sort_keys=True) != before:
        save(path, data)
    return 0


if __name__ == "__main__":
    sys.exit(main())
