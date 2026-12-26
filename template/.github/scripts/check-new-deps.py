#!/usr/bin/env python3
"""Flag dependencies added since BASE that are missing from their registry or too new.

Usage: check-new-deps.py BASE_SHA [--min-age-days N]

A name an LLM invented can be registered by an attacker ("slopsquatting"). npm ci and cargo
only check that a package exists, so a new direct dependency must have been first published
30 days ago. A hijacked maintainer can publish a bad version of a good package, so each version a
Cargo.lock or npm lock file gains, transitive ones included, must be 7 days old and come from
crates.io or registry.npmjs.org.
Exit 0: none flagged. Exit 1: something flagged. Exit 2: no answer (fails closed).
Allow a reviewed package with a line `cargo:<name>` or `npm:<name>` in
.github/new-dependency-allowlist.txt. Details: docs/security-checks.md.
"""

import base64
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
NPM_REGISTRY = "https://registry.npmjs.org/"
NPM_NAME = r"(@[\w.~!*'()-]+/)?[\w~!*'()-][\w.~!*'()-]*"
NPM_RANGE_WORD = r"-|[\^~<>=]*(v?(\d+|[xX*])(\.(\d+|[xX*])(\.(\d+|[xX*])([-+][\w.+-]+)?)?)?)?"
NPM_SHRINKWRAP = "has its own npm-shrinkwrap.json, so npm installs what that lists, unchecked"
NPM_UNRESOLVED = 'no "resolved" URL: set it to {} and keep npm\'s omit-lockfile-registry-resolved off'
NPM_TAG = "an entry asks for this tag, which npm ci may fetch in place of an entry with no resolved URL"
Locked = namedtuple("Locked", "kind name version source integrity issue", defaults=["", ""])
Published = namedtuple("Published", "date url hashes", defaults=["", frozenset()])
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


def registry_spec(spec):
    """Whether a dependency spec is a range or tag, which npm takes from the registry. For a URL, git
    or file spec, npm ci can install that in place of the locked package."""
    if spec.startswith("npm:"):
        spec = spec.rpartition("@")[2] if spec.rfind("@") > 4 else ""
    return not (spec.startswith((".", "~/")) or spec.lower().endswith((".tgz", ".tar.gz", ".tar"))
                or any(c in spec for c in ":/\\"))


def npm_range(spec):
    """A range is made of version-like words; npm takes any other registry spec as a tag."""
    words = re.split(r"\s+|\|\|", spec.rpartition("@")[2] if spec.startswith("npm:") else spec)
    return all(re.fullmatch(NPM_RANGE_WORD, word, re.ASCII) for word in words if word)


def npm_entries(data):
    """The entries of a lock file in the shape npm 7 and later write. In any other shape npm reads
    fields this check would not, so it is refused."""
    version, packages = (data.get("lockfileVersion"), data.get("packages")) if isinstance(data, dict) else (0, 0)
    if type(version) is not int or version not in (2, 3) or not isinstance(packages, dict):
        raise ValueError("not lockfileVersion 2 or 3 with a packages table: run npm install with npm 7 or later")
    for location, entry in packages.items():
        if not isinstance(entry, dict):
            raise ValueError(f'entry "{location}" is not a table')
        if any(key.startswith("_") for key in entry):
            raise ValueError(f'entry "{location}" has a key starting with _, which npm obeys but does not write')
    return packages


def npm_locked(text):
    """Locked versions in a package-lock.json or npm-shrinkwrap.json, and the specs in it that npm ci
    could install something else for. npm installs what is under a node_modules folder, whatever the
    entry says of itself; the root, a workspace folder and a link are local."""
    packages = npm_entries(json.loads(text))
    bundlers = tuple(f"{at}/node_modules/" for at, entry in packages.items()
                     if at and isinstance(entry.get("bundleDependencies"), list) and entry["bundleDependencies"])
    locked, tags, unresolved = set(), [], set()
    for location, entry in packages.items():
        if not location or entry.get("link") is True:
            continue
        installed = "node_modules" in location.lower().replace("\\", "/").split("/")
        for table in NPM_TABLES:
            specs = entry.get(table) or {}
            if not (isinstance(specs, dict) and all(isinstance(spec, str) for spec in specs.values())):
                raise ValueError(f'entry "{location}": {table} is not a table of text')
            for dep, spec in specs.items():
                if registry_spec(spec):
                    tags += [] if npm_range(spec) else [(dep, spec)]
                elif installed or not spec.startswith(("file:", ".")):
                    locked.add(Locked("npm", dep, spec, spec))
        if not installed:
            continue
        folder = location.rpartition("node_modules/")[2]
        name = entry.get("name") or folder
        version, resolved, integrity = ("" if entry.get(k) is None else entry[k]
                                        for k in ("version", "resolved", "integrity"))
        foreign = resolved and not str(resolved).startswith(NPM_REGISTRY)
        if not (all(isinstance(f, str) for f in (name, version, resolved, integrity)) and (version or foreign)):
            raise ValueError(f'entry "{location}" needs a version, and its fields must be text')
        issue = NPM_SHRINKWRAP if entry.get("hasShrinkwrap") not in (None, False) else ""
        if not resolved:
            unresolved.add(folder)
            if not (entry.get("inBundle") is True and location.startswith(bundlers)):
                issue = issue or NPM_UNRESOLVED
        locked.add(Locked("npm", name, version, resolved, integrity, issue))
    locked.update(Locked("npm", dep, spec, spec, issue=NPM_TAG) for dep, spec in tags if dep in unresolved)
    return locked


LOCK_READERS = {"Cargo.lock": cargo_locked, "package-lock.json": npm_locked, "npm-shrinkwrap.json": npm_locked}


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
        return {line["vers"]: Published(parsed_date(line.get("pubtime"))) for line in lines}
    except (ValueError, KeyError, TypeError, AttributeError) as err:
        raise CheckError(f"{url}: unreadable reply ({type(err).__name__})") from err


def npm_url(name):
    return NPM_REGISTRY + urllib.parse.quote(name, safe="@")


def npm_dates(name, fixture):
    """Publish date, tarball URL and hashes of each version of a package, from its npm packument."""
    if not re.fullmatch(NPM_NAME, name, re.ASCII):
        return {}
    url = npm_url(name)
    body = fetch(url, fixture)
    if body is None:
        return {}
    try:
        data = json.loads(body)
        found = {}
        for version, manifest in data.get("versions", {}).items():
            dist = manifest["dist"]
            sha1 = "sha1-" + base64.b64encode(bytes.fromhex(dist.get("shasum", ""))).decode()
            date = parsed_date(data.get("time", {}).get(version))
            found[version] = Published(date, dist["tarball"], frozenset({dist.get("integrity"), sha1}))
        return found
    except (ValueError, KeyError, TypeError, AttributeError) as err:
        raise CheckError(f"{url}: unreadable reply ({type(err).__name__})") from err


PUBLISH_DATES = {"cargo": cargo_dates, "npm": npm_dates}


def report(flagged):
    for line in flagged:
        say(f"FLAGGED  {line}")


def redacted(text):
    """A URL can carry a token or a presigned query, so neither is printed."""
    return re.sub(r"\?[^#]*", "?***", re.sub(r"://(?!git@)[^/?#]*@", "://***@", text))


def version_label(item):
    return f"{item.kind}:{item.name}@{redacted(item.version)}"


def needs_lookup(item):
    """Whether only the registry can judge a locked entry. A source that cannot be the public one needs
    no lookup; an npm URL on the registry is compared with the one the registry gives."""
    declared = item.source == item.version
    return not item.source or (item.kind == "npm" and not declared and item.source.startswith(NPM_REGISTRY))


def foreign_line(item):
    return f"{version_label(item)}: " + (item.issue or f"not from the public registry ({redacted(item.source)})")


def publish_dates(wanted, fixture):
    """The registry's answer for one (kind, name), or the error that stopped it."""
    try:
        return PUBLISH_DATES[wanted[0]](wanted[1], fixture)
    except CheckError as err:
        return err


def check_versions(added, fixture, now):
    """Print each new locked version, those from another source first so a failed lookup cannot
    hide them. Return whether any was flagged, and the day by which every young one is old enough."""
    foreign = [foreign_line(v) for v in sorted(added) if not needs_lookup(v)]
    report(foreign)
    looked_up = sorted(v for v in added if needs_lookup(v))
    wanted = sorted({(v.kind, v.name) for v in looked_up})
    with ThreadPoolExecutor(max_workers=8) as pool:
        dates = dict(zip(wanted, pool.map(lambda w: publish_dates(w, fixture), wanted)))
    limit, flagged, ready = timedelta(days=MIN_VERSION_AGE_DAYS), [], None
    for item in looked_up:
        label = version_label(item)
        versions = dates[item.kind, item.name]
        if isinstance(versions, CheckError):
            continue
        published = versions.get(item.version)
        if published is None:
            flagged.append(f"{label}: not found in the registry")
        elif item.source and item.source != published.url:
            flagged.append(foreign_line(item))
        elif not set(item.integrity.split()) <= published.hashes:
            flagged.append(f"{label}: integrity is not the registry's")
        elif published.date is None:
            flagged.append(f"{label}: no publish date")
        elif now - published.date < limit:
            flagged.append(f"{label}: published {published.date:%d/%m/%Y}, under {MIN_VERSION_AGE_DAYS} days ago")
            ready = max(ready or published.date + limit, published.date + limit)
        elif item.issue:
            flagged.append(f"{label}: {item.issue.format(published.url)}")
        else:
            say(f"ok       {label} (published {published.date:%d/%m/%Y})")
    report(flagged)
    failed = next((v for v in dates.values() if isinstance(v, CheckError)), None)
    if failed:
        raise failed
    return bool(foreign or flagged), ready


def registry_created(dep, fixture):
    """First publish time of a package, or None if the registry does not have it."""
    if fixture is not None:
        value = fixture.get(dep)
        if isinstance(value, int):
            raise CheckError(f"{dep}: HTTP {value}")
        return datetime.fromisoformat(value) if value else None
    kind, name = dep.split(":", 1)
    if kind == "cargo":
        url = f"https://crates.io/api/v1/crates/{urllib.parse.quote(name, safe='')}"
    else:
        url = npm_url(name)
    body = fetch(url, None)
    if body is None:
        return None
    try:
        data = json.loads(body)
        created = data["crate"]["created_at"] if kind == "cargo" else data["time"]["created"]
    except (ValueError, KeyError, TypeError, AttributeError) as err:
        raise CheckError(f"{url}: unreadable reply ({type(err).__name__})") from err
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
    allowed, flagged, failed = read_allowlist(), [], None
    for dep in added:
        if dep in allowed:
            say(f"allowed  {dep} (in {ALLOWLIST})")
            continue
        try:
            created = registry_created(dep, fixture)
        except CheckError as err:
            failed = failed or err
            continue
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
    if failed:
        raise failed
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
