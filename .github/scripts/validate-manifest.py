#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Offline stand-in for `omarchy plugin validate`, used where Omarchy is not
installed (CI containers). It checks the rules PLAN.md records for the
Omarchy 4.0.0.alpha validator:

- manifest.json parses, schemaVersion is 1, and id/name/version are set;
- the id does not start with `omarchy.`;
- each kind names its entry point and that file exists in the repo
  (`service` -> entryPoints.service, `bar-widget` -> entryPoints.barWidget);
- no symlinks anywhere in the tree except under .git;
- upstream/lock.json parses and pins the same version for every component.

Usage: python3 -I .github/scripts/validate-manifest.py [REPO]
Exit 0 when valid, 1 with one line per problem otherwise.
"""
import json
import os
import pathlib
import sys

KIND_ENTRY = {"service": "service", "bar-widget": "barWidget"}


def main() -> int:
    repo = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    errors = []

    try:
        manifest = json.loads((repo / "manifest.json").read_text())
    except (OSError, ValueError) as exc:
        print(f"FAIL manifest.json: {exc}")
        return 1

    if manifest.get("schemaVersion") != 1:
        errors.append("schemaVersion must be 1")
    for key in ("id", "name", "version"):
        if not isinstance(manifest.get(key), str) or not manifest[key]:
            errors.append(f"{key} must be a non-empty string")
    pid = manifest.get("id", "")
    if isinstance(pid, str) and pid.startswith("omarchy."):
        errors.append("id must not start with 'omarchy.'")

    kinds = manifest.get("kinds") or []
    if not kinds:
        errors.append("kinds must list at least one kind")
    entry_points = manifest.get("entryPoints") or {}
    for kind in kinds:
        key = KIND_ENTRY.get(kind)
        if key is None:
            continue
        rel = entry_points.get(key)
        if not rel:
            errors.append(f"kind {kind!r} needs entryPoints.{key}")
        elif not (repo / rel).is_file():
            errors.append(f"entryPoints.{key} {rel!r} does not exist")
    if "bar-widget" in kinds and not isinstance(manifest.get("barWidget"), dict):
        errors.append("kind 'bar-widget' needs a barWidget object")

    for root, dirs, files in os.walk(repo):
        dirs[:] = [d for d in dirs if d != ".git"]
        for name in dirs + files:
            path = pathlib.Path(root, name)
            if path.is_symlink():
                errors.append(f"symlink not allowed: {path.relative_to(repo)}")

    try:
        lock = json.loads((repo / "upstream/lock.json").read_text())
        version = lock["version"]
        for comp, data in lock["components"].items():
            if f"-{version}.tar" not in data["url"] or data["git_tag"] != version:
                errors.append(f"lock.json: {comp} is not pinned at {version}")
            if len(data["sha256"]) != 64:
                errors.append(f"lock.json: {comp} sha256 is not 64 hex chars")
    except (OSError, ValueError, KeyError, TypeError) as exc:
        errors.append(f"upstream/lock.json: {exc!r}")

    for err in errors:
        print(f"FAIL {err}")
    if errors:
        return 1
    print(f"ok   {pid}: manifest, entry points, no symlinks, lock.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())
