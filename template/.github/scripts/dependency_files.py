"""What the Cargo and npm manifests and lock files of a project name, for check-new-deps.py.

Text in, names or locked versions out: no Git, file or network access.
"""

import json
import re
import tomllib
from collections import namedtuple

CARGO_PUBLIC_SOURCES = ("registry+https://github.com/rust-lang/crates.io-index", "sparse+https://index.crates.io/")
NPM_REGISTRY = "https://registry.npmjs.org/"
NPM_RANGE_WORD = r"-|[\^~<>=]*(v?(\d+|[xX*])(\.(\d+|[xX*])(\.(\d+|[xX*])([-+][\w.+-]+)?)?)?)?"
NPM_SHRINKWRAP = "has its own npm-shrinkwrap.json, so npm installs what that lists, unchecked"
NPM_UNRESOLVED = 'no "resolved" URL: set it to {} and keep npm\'s omit-lockfile-registry-resolved off'
NPM_TAG = "an entry asks for this tag, which npm ci may fetch in place of an entry with no resolved URL"
Locked = namedtuple("Locked", "kind name version source integrity issue", defaults=["", ""])
CARGO_TABLES = ("dependencies", "dev-dependencies", "build-dependencies")
NPM_TABLES = ("dependencies", "devDependencies", "optionalDependencies", "peerDependencies")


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


def npm_alias(spec):
    """The package name and the range of an `npm:` alias, or None for any other spec."""
    if not spec.startswith("npm:"):
        return None
    name, at, wanted = spec[4:].rpartition("@")
    return (name, wanted) if name else (spec[4:], "")


def npm_names(text):
    """Registry dependency names in a package.json, using the real name for npm: aliases."""
    data = json.loads(text)
    names = set()
    for table in NPM_TABLES:
        for key, spec in (data.get(table) or {}).items():
            spec = str(spec)
            alias = npm_alias(spec)
            if alias:
                names.add(alias[0])
            elif registry_spec(spec):
                names.add(key)
    return {f"npm:{n}" for n in names}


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
    alias = npm_alias(spec)
    spec = alias[1] if alias else spec
    return not (spec.startswith((".", "~/")) or spec.lower().endswith((".tgz", ".tar.gz", ".tar"))
                or any(c in spec for c in ":/\\"))


def npm_range(spec):
    """A range is made of version-like words; npm takes any other registry spec as a tag."""
    alias = npm_alias(spec)
    words = re.split(r"\s+|\|\|", alias[1] if alias else spec)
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
