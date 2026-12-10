#!/usr/bin/env python3
"""Flag direct dependencies added since BASE that are missing from their registry or too new.

Usage: check-new-deps.py BASE_SHA [--min-age-days N]

A name an LLM invented can be registered by an attacker ("slopsquatting"). npm ci and cargo
only check that a package exists, so this checks when it was first published. Exit 0: none
flagged. Exit 1: something flagged. Exit 2: usage, git or registry error (fails closed).
Allow a reviewed package with a line `cargo:<name>` or `npm:<name>` in
.github/new-dependency-allowlist.txt. Details: docs/security-checks.md.
"""

import json
import os
import subprocess
import sys
import tomllib
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

ALLOWLIST = ".github/new-dependency-allowlist.txt"
CARGO_TABLES = ("dependencies", "dev-dependencies", "build-dependencies")
NPM_TABLES = ("dependencies", "devDependencies", "optionalDependencies", "peerDependencies")
NON_REGISTRY_NPM = ("file:", "link:", "workspace:", "git", "http:", "https:", "github:", "portal:")
USER_AGENT = "armature-new-deps-check"


class CheckError(Exception):
    """A git, parse or registry problem: the check cannot give an answer."""


def git(*args):
    result = subprocess.run(["git", *args], capture_output=True, text=True)
    if result.returncode != 0:
        raise CheckError(f"git {' '.join(args)} failed: {result.stderr.strip()}")
    return result.stdout


def file_at(rev, path):
    result = subprocess.run(["git", "show", f"{rev}:{path}"], capture_output=True, text=True)
    return result.stdout if result.returncode == 0 else None


def cargo_names(text):
    """Registry dependency names in a Cargo.toml, using the real name when renamed."""
    data = tomllib.loads(text)
    tables = [data.get(t, {}) for t in CARGO_TABLES]
    tables.append(data.get("workspace", {}).get("dependencies", {}))
    for target in data.get("target", {}).values():
        tables.extend(target.get(t, {}) for t in CARGO_TABLES)
    names = set()
    for table in tables:
        for key, spec in table.items():
            if isinstance(spec, dict):
                if "path" in spec or "git" in spec or spec.get("workspace") is True:
                    continue
                names.add(spec.get("package", key))
            else:
                names.add(key)
    return {f"cargo:{n}" for n in names}


def npm_names(text):
    """Registry dependency names in a package.json, using the real name for npm: aliases."""
    data = json.loads(text)
    names = set()
    for table in NPM_TABLES:
        for key, spec in (data.get(table) or {}).items():
            spec = str(spec)
            if spec.startswith("npm:"):
                alias = spec[4:]
                names.add(alias.rsplit("@", 1)[0] if alias.rfind("@") > 0 else alias)
            elif not spec.startswith(NON_REGISTRY_NPM):
                names.add(key)
    return {f"npm:{n}" for n in names}


def manifest_names(rev, paths):
    names = set()
    for path in paths:
        text = file_at(rev, path)
        if text is None:
            continue
        try:
            names |= cargo_names(text) if path.endswith("Cargo.toml") else npm_names(text)
        except (tomllib.TOMLDecodeError, json.JSONDecodeError, AttributeError) as err:
            raise CheckError(f"cannot parse {path} at {rev}: {err}") from err
    return names


def registry_created(dep, fixture):
    """First publish time of a package, or None if the registry does not have it."""
    if fixture is not None:
        value = fixture.get(dep)
        return datetime.fromisoformat(value) if value else None
    kind, name = dep.split(":", 1)
    if kind == "cargo":
        url = f"https://crates.io/api/v1/crates/{urllib.parse.quote(name, safe='')}"
    else:
        url = f"https://registry.npmjs.org/{urllib.parse.quote(name, safe='@')}"
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            data = json.load(response)
    except urllib.error.HTTPError as err:
        if err.code == 404:
            return None
        raise CheckError(f"{url}: HTTP {err.code}") from err
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as err:
        raise CheckError(f"{url}: {err}") from err
    created = data["crate"]["created_at"] if kind == "cargo" else (data.get("time") or {}).get("created")
    if not created:
        raise CheckError(f"{url}: no creation time in the response")
    return datetime.fromisoformat(created.replace("Z", "+00:00"))


def read_allowlist():
    if not os.path.isfile(ALLOWLIST) or os.path.islink(ALLOWLIST):
        return set()
    with open(ALLOWLIST, encoding="utf-8") as handle:
        return {line.split("#", 1)[0].strip() for line in handle} - {""}


def parse_args(argv):
    if not argv or argv[0].startswith("-"):
        raise CheckError("usage: check-new-deps.py BASE_SHA [--min-age-days N]")
    base, rest, min_age = argv[0], argv[1:], 30
    if rest:
        if len(rest) != 2 or rest[0] != "--min-age-days" or not rest[1].isdigit():
            raise CheckError("usage: check-new-deps.py BASE_SHA [--min-age-days N]")
        min_age = int(rest[1])
    return base, min_age


def main(argv):
    base, min_age = parse_args(argv)
    os.chdir(git("rev-parse", "--show-toplevel").strip())
    git("rev-parse", "--verify", f"{base}^{{commit}}")
    paths = [p for p in git("ls-files", "-z").split("\0") if p.endswith(("Cargo.toml", "package.json"))]
    added = sorted(manifest_names("HEAD", paths) - manifest_names(base, paths))
    fixture_path = os.environ.get("ARMATURE_DEPS_REGISTRY_FIXTURE")
    fixture = json.load(open(fixture_path, encoding="utf-8")) if fixture_path else None
    now = datetime.fromisoformat(os.environ["ARMATURE_NOW"]) if os.environ.get("ARMATURE_NOW") else datetime.now(timezone.utc)
    allowed, flagged = read_allowlist(), []
    for dep in added:
        if dep in allowed:
            print(f"allowed  {dep} (in {ALLOWLIST})")
            continue
        created = registry_created(dep, fixture)
        if created is None:
            flagged.append(f"{dep}: not found in the registry")
        elif now - created < timedelta(days=min_age):
            flagged.append(f"{dep}: first published {created.date().isoformat()}, under {min_age} days ago")
        else:
            print(f"ok       {dep} (first published {created.date().isoformat()})")
    for line in flagged:
        print(f"FLAGGED  {line}")
    if flagged:
        print(f"Check each flagged package is the one you meant, then add it to {ALLOWLIST}.", file=sys.stderr)
        return 1
    print(f"{len(added)} new direct dependencies checked.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except CheckError as err:
        print(f"check-new-deps: {err}", file=sys.stderr)
        sys.exit(2)
