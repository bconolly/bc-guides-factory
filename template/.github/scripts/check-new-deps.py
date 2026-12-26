#!/usr/bin/env python3
"""Flag dependencies added since BASE that are missing from their registry or too new.

Usage: check-new-deps.py BASE_SHA [--min-age-days N]

A name an LLM invented can be registered by an attacker ("slopsquatting"). npm ci and cargo
only check that a package exists, so a new direct dependency must have been first published
30 days ago. A hijacked maintainer can publish a bad version of a good package, so each version a
Cargo.lock gains, transitive ones included, must be 7 days old and come from crates.io.
Exit 0: none flagged. Exit 1: something flagged. Exit 2: no answer (fails closed).
Allow a reviewed package with a line `cargo:<name>` or `npm:<name>` in
.github/new-dependency-allowlist.txt. Details: docs/security-checks.md.
"""

import http.client
import json
import os
import re
import subprocess
import sys
import tomllib
import urllib.error
import urllib.parse
import urllib.request
from collections import namedtuple
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    from ci_text import say
except Exception as err:
    print(f"check-new-deps: cannot load ci_text.py ({type(err).__name__})", file=sys.stderr)
    sys.exit(2)

MIN_VERSION_AGE_DAYS = 7
CARGO_PUBLIC_SOURCES = ("registry+https://github.com/rust-lang/crates.io-index", "sparse+https://index.crates.io/")
Locked = namedtuple("Locked", "kind name version source")
ALLOWLIST = ".github/new-dependency-allowlist.txt"
CARGO_TABLES = ("dependencies", "dev-dependencies", "build-dependencies")
NPM_TABLES = ("dependencies", "devDependencies", "optionalDependencies", "peerDependencies")
NON_REGISTRY_NPM = ("file:", "link:", "workspace:", "git", "http:", "https:", "github:", "portal:")
USER_AGENT = "armature-new-deps-check"


class CheckError(Exception):
    """A git, parse or registry problem: the check cannot give an answer."""


def git(*args):
    result = subprocess.run(["git", *args], capture_output=True, text=True, errors="surrogateescape")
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


def cargo_locked(text):
    """Locked versions in a Cargo.lock. An entry with no source is a workspace or path crate. A public
    source is stored as "", however the lock file spells it. Cargo also builds the one package of an
    old `[root]` table."""
    data = tomllib.loads(text)
    packages = data.get("package", [])
    if not isinstance(packages, list):
        raise ValueError("package is not a list of tables")
    if "root" in data:
        packages = [*packages, data["root"]]
    locked = set()
    for package in packages:
        fields = [package.get(k, "") for k in ("name", "version", "source")] if isinstance(package, dict) else []
        if not (fields and all(isinstance(f, str) for f in fields) and fields[0] and fields[1]):
            raise ValueError("a package needs a name and a version, as text")
        name, version, source = fields
        if "source" in package:
            if not source:
                raise ValueError("a source cannot be empty")
            locked.add(Locked("cargo", name, version, "" if source in CARGO_PUBLIC_SOURCES else source))
    return locked


LOCK_READERS = {"Cargo.lock": cargo_locked}


def locked_at(rev, unreadable_is_empty):
    """Every locked version in every lock file of one commit, each found in that commit's own tree."""
    locked = set()
    for entry in git("ls-tree", "-r", "-z", "--full-tree", rev).split("\0"):
        meta, _, path = entry.partition("\t")
        reader = LOCK_READERS.get(path.rsplit("/", 1)[-1])
        if reader is None:
            continue
        mode, _, sha = meta.split()
        try:
            if mode not in ("100644", "100755"):
                raise ValueError("not a regular file")
            blob = subprocess.run(["git", "cat-file", "blob", sha], capture_output=True)
            if blob.returncode != 0:
                raise CheckError(f"cannot read {path} at {rev}")
            locked |= reader(blob.stdout.decode("utf-8"))
        except (ValueError, RecursionError) as err:
            if not unreadable_is_empty:
                raise CheckError(f"cannot read {path} at {rev}: {err}") from err
    return locked


def fetch(url, fixture):
    """The text at `url`, or None for a 404. A fixture maps a URL to its text, or to an HTTP status."""
    if fixture is not None:
        body = fixture.get(url)
        if isinstance(body, int):
            raise CheckError(f"{url}: HTTP {body}")
        return body
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return response.read().decode("utf-8")
    except urllib.error.HTTPError as err:
        if err.code == 404:
            return None
        raise CheckError(f"{url}: HTTP {err.code}") from err
    except (OSError, ValueError, http.client.HTTPException) as err:
        raise CheckError(f"{url}: {err}") from err


def parsed_date(value):
    """A registry date with its time zone, or None for anything else."""
    try:
        date = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except (AttributeError, ValueError):
        return None
    return date if date.tzinfo else None


def cargo_dates(name, fixture):
    """Publish date of each version of a crate, from the crates.io sparse index."""
    if not re.fullmatch(r"[A-Za-z0-9_-]+", name):
        return {}
    low = name.lower()
    folder = str(len(low)) if len(low) < 3 else f"3/{low[0]}" if len(low) == 3 else f"{low[:2]}/{low[2:4]}"
    url = f"https://index.crates.io/{folder}/{low}"
    body = fetch(url, fixture)
    try:
        lines = [json.loads(line) for line in (body or "").splitlines() if line]
        return {line["vers"]: parsed_date(line.get("pubtime")) for line in lines}
    except (ValueError, KeyError, TypeError, AttributeError) as err:
        raise CheckError(f"{url}: unreadable reply ({type(err).__name__})") from err


PUBLISH_DATES = {"cargo": cargo_dates}


def report(flagged):
    for line in flagged:
        say(f"FLAGGED  {line}")


def version_label(item):
    return f"{item.kind}:{item.name}@{item.version}"


def check_versions(added, fixture, now):
    """Print each new locked version, those from another source first so a failed lookup cannot
    hide them. Return whether any was flagged, and the day by which every young one is old enough."""
    foreign = [f"{version_label(v)}: not from the public registry ({v.source})" for v in sorted(added) if v.source]
    report(foreign)
    wanted = sorted({(v.kind, v.name) for v in added if not v.source})
    with ThreadPoolExecutor(max_workers=8) as pool:
        dates = dict(zip(wanted, pool.map(lambda w: PUBLISH_DATES[w[0]](w[1], fixture), wanted)))
    limit, flagged, ready = timedelta(days=MIN_VERSION_AGE_DAYS), [], None
    for item in sorted(v for v in added if not v.source):
        label = version_label(item)
        published = dates[item.kind, item.name]
        date = published.get(item.version)
        if item.version not in published:
            flagged.append(f"{label}: not found in the registry")
        elif date is None:
            flagged.append(f"{label}: no publish date")
        elif now - date < limit:
            flagged.append(f"{label}: published {date:%d/%m/%Y}, under {MIN_VERSION_AGE_DAYS} days ago")
            ready = max(ready or date + limit, date + limit)
        else:
            say(f"ok       {label} (published {date:%d/%m/%Y})")
    report(flagged)
    return bool(foreign or flagged), ready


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
    body = fetch(url, None)
    if body is None:
        return None
    try:
        data = json.loads(body)
    except json.JSONDecodeError as err:
        raise CheckError(f"{url}: {err}") from err
    created = data["crate"]["created_at"] if kind == "cargo" else (data.get("time") or {}).get("created")
    date = parsed_date(created)
    if date is None:
        raise CheckError(f"{url}: no creation time in the response")
    return date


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
            say(f"allowed  {dep} (in {ALLOWLIST})")
            continue
        created = registry_created(dep, fixture)
        if created is None:
            flagged.append(f"{dep}: not found in the registry")
        elif now - created < timedelta(days=min_age):
            flagged.append(f"{dep}: first published {created.date().isoformat()}, under {min_age} days ago")
        else:
            say(f"ok       {dep} (first published {created.date().isoformat()})")
    report(flagged)
    if flagged:
        say(f"Check each flagged package is the one you meant, then add it to {ALLOWLIST}.", sys.stderr)
    versions = locked_at("HEAD", False) - locked_at(base, True)
    bad_versions, ready = check_versions(versions, fixture, now)
    if ready:
        say(f"Wait until {ready:%d/%m/%Y}, then run the check again.", sys.stderr)
    if flagged or bad_versions:
        return 1
    say(f"{len(added)} new direct dependencies checked.")
    say(f"{len(versions)} new locked versions checked.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except CheckError as err:
        say(f"check-new-deps: {err}", sys.stderr)
        sys.exit(2)
    except Exception as err:
        say(f"check-new-deps: unexpected error: {type(err).__name__}: {err}", sys.stderr)
        sys.exit(2)
