#!/usr/bin/env python3
"""Count duplicate blocks added between two commits.

Usage: check-duplicates.py --base <sha> [--head <ref>] [--fail] [--min-lines N]

A duplicate block is a run of at least MIN_LINES consecutive normalised lines added by the diff
that also occurs elsewhere in the tree at the head. Normalising strips leading and trailing white
space and drops blank lines, so re-indenting a copy never hides it. Only git blobs are read.
Prints `DUP <new path>:<line> = <existing path>:<line> (<n> lines)` per block, then
`DUP-BLOCKS: <n>`. Exit 0 in report mode; with --fail, exit 1 when n > 0. Exit 2: bad arguments
or a git error. Skipped: binary files (a NUL byte), symlinks, lock files, the vendored
security-audit skill (only at the repo root), and paths listed in .github/duplicate-allowlist.txt,
one `<path> <reason>` per line (a line without a reason is ignored). Lock files are the exact
names in lock-files.txt beside this script. File names round-trip through os.fsdecode, and
printed paths escape control and non-UTF-8 characters. File contents decode with replacement.
Each repeated pair is reported once, and a block never overlaps itself in one file.
"""

import argparse
import os
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

MIN_LINES = 6
ALLOWLIST = ".github/duplicate-allowlist.txt"
VENDORED_PREFIX = ".claude/skills/security-audit/"
LOCK_FILES = Path(__file__).with_name("lock-files.txt")
HUNK = re.compile(r"^@@ -\S+ \+(\d+)(?:,(\d+))? @@")


class GitError(Exception):
    pass


def git(*args):
    proc = subprocess.run(["git", "--literal-pathspecs", "-c", "core.quotepath=off", *args], capture_output=True)
    if proc.returncode != 0:
        raise GitError(proc.stderr.decode("utf-8", "replace").strip() or "git failed")
    return proc.stdout


def load_lock_names():
    names = set()
    for line in LOCK_FILES.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            names.add(line)
    return names


def is_skipped_name(path, lock_names):
    return path.startswith(VENDORED_PREFIX) or path.rsplit("/", 1)[-1] in lock_names


def show(path):
    """Escape backslashes, control and non-ASCII bytes so a name cannot forge report lines."""
    text = os.fsencode(path).replace(b"\\", b"\\\\").decode("ascii", "backslashreplace")
    return re.sub(r"[\x00-\x1f\x7f]", lambda m: "\\x%02x" % ord(m.group()), text)


def parse_allowlist(text):
    allowed = set()
    for line in text.splitlines():
        parts = line.strip().split(None, 1)
        if len(parts) == 2 and not parts[0].startswith("#"):
            allowed.add(parts[0])
    return allowed


def read_blobs(shas):
    """Return {sha: bytes} using one `git cat-file --batch` process."""
    out = {}
    if not shas:
        return out
    request = "".join(s + "\n" for s in shas).encode()
    data = subprocess.run(["git", "cat-file", "--batch"], input=request, capture_output=True)
    if data.returncode != 0:
        raise GitError(data.stderr.decode("utf-8", "replace").strip() or "git cat-file failed")
    buf, pos = data.stdout, 0
    for sha in shas:
        end = buf.index(b"\n", pos)
        header = buf[pos:end].split()
        if len(header) != 3:
            raise GitError("missing blob " + sha)
        size = int(header[2])
        out[sha] = buf[end + 1:end + 1 + size]
        pos = end + 1 + size + 1
    return out


def normalise(blob):
    """Yield (line number, stripped text) for each non-blank line of a text blob."""
    if b"\0" in blob:
        return []
    text = blob.decode("utf-8", "replace")
    return [(n, s) for n, raw in enumerate(text.split("\n"), 1) if (s := raw.strip())]


def head_tree(head):
    """Return {path: sha} for regular files at head."""
    files = {}
    for entry in git("ls-tree", "-r", "-z", head).split(b"\0"):
        if not entry:
            continue
        meta, _, path = entry.partition(b"\t")
        mode, kind, sha = meta.decode().split()
        if kind == "blob" and mode.startswith("100"):
            files[os.fsdecode(path)] = sha
    return files


def added_lines(base, head, path):
    """Return the set of line numbers at head that the diff adds to path."""
    patch = git("diff", "-U0", "--no-color", "--no-ext-diff", "--no-textconv", "--no-renames",
                base, head, "--", path).decode("utf-8", "replace")
    added = set()
    for line in patch.splitlines():
        m = HUNK.match(line)
        if m:
            start, count = int(m.group(1)), int(m.group(2) if m.group(2) is not None else 1)
            added.update(range(start, start + count))
    return added


def changed_paths(base, head):
    raw = git("diff", "--name-only", "-z", "--diff-filter=AM", "--no-renames", base, head)
    return [os.fsdecode(p) for p in raw.split(b"\0") if p]


def build_index(files, blobs, min_lines):
    """Map each window of min_lines normalised lines to its (path, window index) places."""
    index = defaultdict(list)
    lines = {}
    for path, sha in files.items():
        lines[path] = norm = normalise(blobs[sha])
        for i in range(len(norm) - min_lines + 1):
            index[tuple(t for _, t in norm[i:i + min_lines])].append((path, i))
    return index, lines


def is_reportable(path, i, place, added_map, lines, min_lines):
    """A place is usable unless it overlaps this window or an earlier added copy already reported it."""
    other, j = place
    if other == path and abs(j - i) < min_lines:
        return False
    added = added_map.get(other)
    if added is None or place > (path, i):
        return True
    return not all(n in added for n, _ in lines[other][j:j + min_lines])


def find_blocks(path, norm, added_map, index, lines, min_lines):
    added = added_map[path]
    blocks = []
    i = 0
    while i <= len(norm) - min_lines:
        window = norm[i:i + min_lines]
        place = None
        if all(n in added for n, _ in window):
            key = tuple(t for _, t in window)
            place = next((p for p in sorted(index[key])
                          if is_reportable(path, i, p, added_map, lines, min_lines)), None)
        if place is None:
            i += 1
            continue
        length = min_lines
        other, j = place[0], place[1]
        while (i + length < len(norm) and j + length < len(lines[other])
               and norm[i + length][0] in added
               and norm[i + length][1] == lines[other][j + length][1]):
            length += 1
        blocks.append((norm[i][0], other, lines[other][j][0], length))
        i += length
    return blocks


def count_duplicates(base, head, min_lines):
    files = head_tree(head)
    allow_sha = files.get(ALLOWLIST)
    allowed = parse_allowlist(read_blobs([allow_sha])[allow_sha].decode("utf-8", "replace")) \
        if allow_sha else set()
    lock_names = load_lock_names()
    files = {p: s for p, s in files.items() if p not in allowed and not is_skipped_name(p, lock_names)}
    blobs = read_blobs(sorted(set(files.values())))
    index, lines = build_index(files, blobs, min_lines)
    changed = [p for p in sorted(changed_paths(base, head)) if p in files and lines[p]]
    added_map = {p: added_lines(base, head, p) for p in changed}
    report = []
    for path in changed:
        for line, other, other_line, length in find_blocks(
                path, lines[path], added_map, index, lines, min_lines):
            report.append("DUP %s:%d = %s:%d (%d lines)"
                          % (show(path), line, show(other), other_line, length))
    return report


def positive_int(text):
    value = int(text)
    if value < 1:
        raise argparse.ArgumentTypeError("must be at least 1")
    return value


def ref_arg(text):
    if not text or text.startswith("-"):
        raise argparse.ArgumentTypeError("not a valid ref")
    return text


def main(argv):
    parser = argparse.ArgumentParser(prog="check-duplicates.py", add_help=True)
    parser.add_argument("--base", required=True, type=ref_arg)
    parser.add_argument("--head", default="HEAD", type=ref_arg)
    parser.add_argument("--fail", action="store_true")
    parser.add_argument("--min-lines", type=positive_int, default=MIN_LINES)
    args = parser.parse_args(argv)
    try:
        base = git("rev-parse", "--verify", args.base + "^{commit}").decode().strip()
        head = git("rev-parse", "--verify", args.head + "^{commit}").decode().strip()
        report = count_duplicates(base, head, args.min_lines)
    except (GitError, OSError) as err:
        print("check-duplicates.py: " + str(err), file=sys.stderr)
        return 2
    for line in report:
        print(line)
    print("DUP-BLOCKS: %d" % len(report))
    return 1 if args.fail and report else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
