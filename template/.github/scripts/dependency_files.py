"""What the Cargo and npm manifests and lock files of a project name, for check-new-deps.py.

Text in, names or locked versions out: no Git, file or network access.
"""

import json
import re
import tomllib
import unicodedata
from collections import namedtuple

CARGO_PUBLIC_SOURCES = ("registry+https://github.com/rust-lang/crates.io-index", "sparse+https://index.crates.io/")
NPM_REGISTRY = "https://registry.npmjs.org/"
NPM_NAME = r"(@[\w.~!*'()-]+/)?[\w~!*'()-][\w.~!*'()-]*"
NPM_NUMBER = r"(0|[1-9]\d{0,14})"
NPM_PART = rf"({NPM_NUMBER}|[xX*])"
NPM_PRE = rf"({NPM_NUMBER}|\d{{0,14}}[A-Za-z-][0-9A-Za-z-]{{0,60}})"
NPM_VERSION = rf"v?{NPM_PART}(\.{NPM_PART}(\.{NPM_PART}(-{NPM_PRE}(\.{NPM_PRE}){{0,8}})?)?)?"
NPM_COMPARATOR = rf"([~^]|[<>]=?|=)? *{NPM_VERSION}"
NPM_SET = rf"({NPM_VERSION} +- +{NPM_VERSION}|{NPM_COMPARATOR}( +{NPM_COMPARATOR})*)?"
NPM_SEMVER_LIMIT = 256
NPM_TARBALL = (".tgz", ".tar.gz", ".tar")
NPM_LOCAL_PROTOCOLS = ("workspace:", "link:", "portal:", "catalog:")
NPM_FOLDER = r"(file:|\.|/|~/|[a-z]:[\\/])"
NPM_SHRINKWRAP = "has its own npm-shrinkwrap.json, so npm installs what that lists, unchecked"
NPM_UNRESOLVED = ('no "resolved" URL, and npm install does not add one to an existing lock file: delete it and '
                  "node_modules, then run npm install --omit-lockfile-registry-resolved=false --before={}")
NPM_TAG = ("an entry asks for this tag, and an entry of that name is a link or has no registry URL, "
           "so npm ci may fetch the tag instead")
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
    if spec[:4].lower() != "npm:":
        return None
    name, at, wanted = spec[4:].rpartition("@")
    return (name, wanted) if name else (spec[4:], "")


def npm_specs(data):
    """(where, name, spec) for every spec a package.json gives, `where` being "dependency" or the
    override that holds it. A `$name` is the spec of that direct dependency. npm reads `overrides`,
    yarn `resolutions` and pnpm `pnpm.overrides`."""
    direct = {}
    for table in NPM_TABLES:
        for name, spec in (data.get(table) or {}).items():
            direct[name] = str(spec)
            yield "dependency", name, str(spec)
    todo = [("overrides", (), data.get("overrides")), ("resolutions", (), data.get("resolutions")),
            ("pnpm.overrides", (), (data.get("pnpm") or {}).get("overrides"))]
    while todo:
        field, chain, value = todo.pop()
        if isinstance(value, dict):
            todo += [(field, (*chain, key), inner) for key, inner in value.items()]
        elif chain:
            chain = chain[:-1] if chain[-1] == "." and chain[:-1] else chain
            last = re.split(r"(?<![ |@<=])>", chain[-1])[-1]
            name = re.search(r"(@[^/@]+/)?[^/@]+(?=(@[^/]*)?$)", last)
            spec = str(value)
            spec = direct.get(spec[1:], spec) if spec.startswith("$") else spec
            yield f"{field} {' > '.join(chain)}", name[0] if name else last, spec


def npm_names(text):
    """Registry dependency names in a package.json, using the real name for npm: aliases."""
    names = set()
    for where, key, spec in npm_specs(json.loads(text)):
        if where == "dependency":
            alias = npm_alias(spec)
            if alias:
                names.add(alias[0])
            elif registry_spec(spec):
                names.add(key)
    return {f"npm:{n}" for n in names}


def cargo_locked(text):
    """Locked versions in a Cargo.lock. An entry with no source is a workspace or path crate. A public
    source is stored as "", however the lock file spells it. Cargo also builds the one package of an
    old `[root]` table. It asks for no npm tag, so the last two parts of the answer are empty."""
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
    return locked, (), {}


def registry_spec(spec):
    """Whether a dependency spec is a range or tag, which npm takes from the registry. For a URL, git
    or file spec, npm ci can install that in place of the locked package."""
    alias = npm_alias(spec)
    spec = alias[1] if alias else spec
    return not (spec.startswith(".") or spec.lower().endswith(NPM_TARBALL)
                or any(c in spec for c in ":/\\"))


def local_spec(spec):
    """Whether a spec names a folder or a workspace package of the project. A tarball file is not one."""
    spec = spec.lower()
    return spec.startswith(NPM_LOCAL_PROTOCOLS) or bool(re.match(NPM_FOLDER, spec)) and not spec.endswith(NPM_TARBALL)


def npm_range(spec):
    """Whether a registry spec is surely a range. npm takes what is not one as a tag. Each part is
    matched alone, its spaces collapsed: one pattern over the whole spec can take exponential time."""
    alias = npm_alias(spec)
    text = alias[1] if alias else spec
    if len(text) > NPM_SEMVER_LIMIT:
        return False
    return all(re.fullmatch(NPM_SET, re.sub(" +", " ", part).strip(" "), re.ASCII) for part in text.split("||"))


def npm_key(name):
    """A package name as npm matches it against folders."""
    return unicodedata.normalize("NFKD", name).lower()


def npm_location(location):
    """The folder name an entry is installed under, or None for a local folder. A location npm would
    not write is refused: npm would read it as another."""
    parts = location.split("/")
    while parts[:1] == [".."]:
        parts.pop(0)
    at = next((i for i, part in enumerate(parts) if part.lower() == "node_modules"), None)
    tail = "" if at is None else "/".join(parts[at:])
    if ("\\" in location or any(part in ("", ".", "..") for part in parts)
            or (tail and not re.fullmatch(rf"node_modules/{NPM_NAME}(/node_modules/{NPM_NAME})*", tail, re.ASCII))):
        raise ValueError(f'entry "{location}" is not a location npm writes')
    return tail.rpartition("node_modules/")[2] or None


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
        if "link" in entry and type(entry["link"]) is not bool:
            raise ValueError(f'entry "{location}": link is not true or false, and npm may read it as a link')
    return packages


def npm_locked(text):
    """Locked versions in a package-lock.json or npm-shrinkwrap.json, the tag specs its entries ask for,
    and the folder names that are a link or have no registry URL. npm installs what is under a node_modules folder, whatever the
    entry says of itself; the root, a workspace folder and a link are local."""
    packages = npm_entries(json.loads(text))
    bundlers = tuple(f"{at}/node_modules/" for at, entry in packages.items()
                     if at and isinstance(entry.get("bundleDependencies"), list) and entry["bundleDependencies"])
    locked, tags, doubtful = set(), [], {}
    for location, entry in packages.items():
        if not location:
            continue
        folder = npm_location(location)
        if entry.get("link") is True:
            if folder:
                doubtful.setdefault(npm_key(folder), []).append((location,))
            continue
        for table in NPM_TABLES:
            specs = entry.get(table) or {}
            if not (isinstance(specs, dict) and all(isinstance(spec, str) for spec in specs.values())):
                raise ValueError(f'entry "{location}": {table} is not a table of text')
            for dep, spec in specs.items():
                if registry_spec(spec):
                    tags += [] if npm_range(spec) else [(dep, spec)]
                elif folder or not spec.startswith(("file:", ".")):
                    locked.add(Locked("npm", dep, spec, spec))
        if not folder:
            continue
        name = entry.get("name") or folder
        version, resolved, integrity = ("" if entry.get(k) is None else entry[k]
                                        for k in ("version", "resolved", "integrity"))
        foreign = resolved and not str(resolved).startswith(NPM_REGISTRY)
        if not (all(isinstance(f, str) for f in (name, version, resolved, integrity)) and (version or foreign)):
            raise ValueError(f'entry "{location}" needs a version, and its fields must be text')
        issue = NPM_SHRINKWRAP if entry.get("hasShrinkwrap") not in (None, False) else ""
        if not resolved.startswith(NPM_REGISTRY):
            doubtful.setdefault(npm_key(folder), []).append((location, name, version, resolved))
        if not resolved and not (entry.get("inBundle") is True and location.startswith(bundlers)):
            issue = issue or NPM_UNRESOLVED
        locked.add(Locked("npm", name, version, resolved, integrity, issue))
    return locked, tags, doubtful


def npm_sources(text):
    """The sources other than the registry that a package.json asks for, and its tag specs. npm ci
    installs such a source even where the lock file still shows the registry version."""
    locked, tags = set(), []
    for where, name, spec in npm_specs(json.loads(text)):
        if registry_spec(spec):
            tags += [] if npm_range(spec) else [(name, spec)]
        elif not local_spec(spec):
            locked.add(Locked("npm", name, spec, spec, where))
    return locked, tags, {}


def locked_by(reads):
    """The entries that the files of one commit give together, with each tag spec that npm ci may
    fetch for a folder name which any lock file links or gives no registry URL."""
    locked, tags, doubtful = set(), set(), {}
    for found, asked, places in reads:
        locked |= found
        tags.update(asked)
        for key, at in places.items():
            doubtful.setdefault(key, set()).update(at)
    locked.update(Locked("npm", dep, spec, spec, str(sorted(doubtful[npm_key(dep)])), NPM_TAG)
                  for dep, spec in tags if npm_key(dep) in doubtful)
    return locked


READERS = {"Cargo.lock": cargo_locked, "package-lock.json": npm_locked, "npm-shrinkwrap.json": npm_locked,
           "package.json": npm_sources}
