#!/usr/bin/env python3
"""Flag dependencies added since BASE that are missing from their registry or too new.

Usage: check-new-deps.py BASE_SHA [--min-age-days N]

A name an LLM invented can be registered by an attacker ("slopsquatting"). npm ci and cargo
only check that a package exists, so a new direct dependency must have been first published
30 days ago. A hijacked maintainer can publish a bad version of a good package, so each version a
Cargo.lock or npm lock file gains, transitive ones included, must be 7 days old and come from
crates.io or registry.npmjs.org.
npm ci installs a URL, git or tarball source named in a package.json even where the lock file
shows the registry version, so no package.json or override may newly ask for one.
Exit 0: none flagged. Exit 1: something flagged. Exit 2: no answer (fails closed).
In .github/new-dependency-allowlist.txt, a line `cargo:<name>` or `npm:<name>` allows a new name,
and a dated exception allows one locked version or source. Details: docs/security-checks.md.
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
    from ci_text import say, shown
    from dependency_files import (NPM_NAME, NPM_REGISTRY, NPM_SHRINKWRAP, NPM_TAG, NPM_UNRESOLVED,
                                  READERS, allowlist, cargo_names, locked_by, npm_names, offered, source_need)
except Exception as err:
    print(f"check-new-deps: cannot load ci_text.py or dependency_files.py ({type(err).__name__})", file=sys.stderr)
    sys.exit(2)

MIN_VERSION_AGE_DAYS = 7
Published = namedtuple("Published", "date url hashes", defaults=["", frozenset()])
ALLOWLIST = ".github/new-dependency-allowlist.txt"
USER_AGENT = "armature-new-deps-check"
PROBLEMS = {NPM_UNRESOLVED: "from no resolved URL", NPM_SHRINKWRAP: "from own npm-shrinkwrap.json", NPM_TAG: None}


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


def locked_at(rev, unreadable_is_empty):
    """Every locked version in every lock file of one commit, and every other source a package.json
    of it asks for, each found in that commit's own tree, with the package.json to name for it."""
    reads = []
    for entry in git("ls-tree", "-r", "-z", "--full-tree", rev).split("\0"):
        meta, _, path = entry.partition("\t")
        reader = READERS.get(path.rsplit("/", 1)[-1])
        if reader is None:
            continue
        mode, _, sha = meta.split()
        try:
            if mode not in ("100644", "100755"):
                raise ValueError("not a regular file")
            blob = subprocess.run(["git", "cat-file", "blob", sha], capture_output=True)
            if blob.returncode != 0:
                raise CheckError(f"cannot read {path} at {rev}")
            reads.append((path, reader(blob.stdout.decode("utf-8"))))
        except (ValueError, RecursionError, AttributeError) as err:
            if not unreadable_is_empty:
                raise CheckError(f"cannot read {path} at {rev}: {err}") from err
    return locked_by(reads)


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
    text = re.sub(r"^(?!npm:|[\w.+-]+://(?:git|\*{3})@(?!.*@[^/@:]+:))[^/@:]+:.*@(?=[^/@:]+:)", "***@", re.sub(r"://(?!git@)[^/?#]*@", "://***@", text))
    return re.sub(r"\?[^#]*", "?***", text)


def version_label(item):
    return f"{item.kind}:{item.name}@{redacted(item.version)}"


def needs_lookup(item):
    """Whether only the registry can judge a locked entry. A source that cannot be the public one needs
    no lookup; an npm URL on the registry is compared with the one the registry gives."""
    declared = item.source == item.version
    return not item.source or (item.kind == "npm" and not declared and item.source.startswith(NPM_REGISTRY))


def foreign_findings(item, asked_in=""):
    """What is wrong with an entry that needs no lookup, each with what an exception must name to accept
    it. A spec an entry asks for by tag says why in its issue, and no line accepts it: npm ci may fetch
    whatever the tag points at."""
    found = []
    if item.issue != NPM_TAG:
        where = f" in {asked_in}" if asked_in else ""
        source = redacted(item.source)
        found.append((source_need(item.source, source), f"{version_label(item)}: not from the public registry ({source}){where}"))
    if item.issue:
        found.append((PROBLEMS[item.issue], f"{version_label(item)}: {item.issue}"))
    return found


def answered(label, need, exceptions):
    """Whether an exception for exactly this version names what is needed. A need of "" is the 7-day rule,
    which any exception for the version answers. Both sides are compared as printed, so a line copied
    from the output matches, and holds no credential."""
    start = shown(need and f"{need} ")
    return any(shown(f"{e.target} ") == shown(f"{label.strip()} ") and shown(e.reason).startswith(start)
               for e in exceptions)


def settle(judged, exceptions, now):
    """For (entry, its (need, message) findings, when it is old enough), print what no exception answers
    and the lines that would; a line that names a problem answers the 7-day rule too. Return whether
    anything is left, and the day every young one is old enough."""
    flagged, cleared, offers, waits = [], [], [], []
    for item, findings, until in judged:
        label = version_label(item)
        whole = source_need(item.version, redacted(item.version))
        left = [(need if whole else None, line) for need, line in findings
                if need is None or not whole or not answered(label, need, exceptions)]
        if findings and not left:
            cleared.append(f"allowed  {label} (exception in {ALLOWLIST})")
        flagged += [line for _, line in left]
        needs = [need for need, _ in left if need is not None]
        offers += filter(None, [offered(label, n, until, now, MIN_VERSION_AGE_DAYS) for n in [n for n in needs if n] or needs[:1]])
        waits += [until] if until and "" in needs else []
    for line in dict.fromkeys(cleared):
        say(line)
    report(dict.fromkeys(flagged))
    heading = [f"To accept one, check it; then the owner adds its line to {ALLOWLIST}:"] if offers else []
    for line in dict.fromkeys(heading + offers):
        say(line)
    return bool(flagged), max(waits, default=None)


def publish_dates(wanted, fixture):
    """The registry's answer for one (kind, name), or the error that stopped it."""
    try:
        return PUBLISH_DATES[wanted[0]](wanted[1], fixture)
    except CheckError as err:
        return err


def check_versions(added, asked_in, exceptions, fixture, now):
    """Print each new locked version, those from another source first so a failed lookup cannot
    hide them. A URL for a version the registry lacks counts as another source. Return whether any was
    flagged, and the day by which every young one is old enough."""
    foreign, _ = settle([(v, foreign_findings(v, asked_in[v]), None) for v in sorted(added) if not needs_lookup(v)],
                        exceptions, now)
    looked_up = sorted(v for v in added if needs_lookup(v))
    wanted = sorted({(v.kind, v.name) for v in looked_up})
    with ThreadPoolExecutor(max_workers=8) as pool:
        dates = dict(zip(wanted, pool.map(lambda w: publish_dates(w, fixture), wanted)))
    limit, judged = timedelta(days=MIN_VERSION_AGE_DAYS), []
    for item in looked_up:
        label = version_label(item)
        versions = dates[item.kind, item.name]
        if isinstance(versions, CheckError):
            continue
        published = versions.get(item.version)
        found, until = [], None
        if published is None:
            found.append((source_need(item.source, redacted(item.source)) if item.source else "", f"{label}: not found in the registry"))
        elif item.source and item.source != published.url:
            found += foreign_findings(item._replace(issue=""))
        elif not set(item.integrity.split()) <= published.hashes:
            found.append((None, f"{label}: integrity is not the registry's"))
        elif published.date is None:
            found.append(("", f"{label}: no publish date"))
        elif now - published.date < limit:
            found.append(("", f"{label}: published {published.date:%d/%m/%Y}, under {MIN_VERSION_AGE_DAYS} days ago"))
            until = published.date + limit
        if item.issue:
            found.append((PROBLEMS[item.issue], f"{label}: {item.issue.format(f'{now - limit:%Y-%m-%d}')}"))
        if not found:
            say(f"ok       {label} (published {published.date:%d/%m/%Y})")
        judged.append((item, found, until))
    flagged, ready = settle(judged, exceptions, now)
    failed = next((v for v in dates.values() if isinstance(v, CheckError)), None)
    if failed:
        raise failed
    return foreign or flagged, ready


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


def read_allowlist(now):
    """The allowed names, and the exceptions still in date. An expired one is reported."""
    if not os.path.isfile(ALLOWLIST) or os.path.islink(ALLOWLIST):
        return set(), []
    today = now.astimezone(timezone.utc).date()
    try:
        with open(ALLOWLIST, encoding="utf-8-sig") as handle:
            names, exceptions = allowlist(handle.read(), today)
    except ValueError as err:
        raise CheckError(f"{ALLOWLIST} {err}") from err
    for old in exceptions:
        if old.expires < today:
            say(f"expired  {ALLOWLIST} line {old.line} (expired {old.expires:%d/%m/%Y}), clears nothing")
    return names, [e for e in exceptions if e.expires >= today]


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
    (allowed, exceptions), flagged, failed = read_allowlist(now), [], None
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
    head = locked_at("HEAD", False)
    versions = head.keys() - locked_at(base, True).keys()
    bad_versions, ready = check_versions(versions, head, exceptions, fixture, now)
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
