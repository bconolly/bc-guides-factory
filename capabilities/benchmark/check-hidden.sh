#!/usr/bin/env bash
set -euo pipefail
usage() { echo "usage: check-hidden.sh --builder <dir> --hidden <dir>" >&2; exit 2; }
refuse() { echo "refusing: $1" >&2; exit 2; }
builder=""; hidden=""
while [ $# -gt 0 ]; do
  case "$1" in
    --builder) [ $# -ge 2 ] || usage; builder="$2"; shift 2 ;;
    --hidden) [ $# -ge 2 ] || usage; hidden="$2"; shift 2 ;;
    *) usage ;;
  esac
done
[ -n "$builder" ] && [ -n "$hidden" ] || usage
[ -d "$builder" ] && [ -d "$hidden" ] || refuse "both folders must exist"
command -v git >/dev/null || refuse "git is required"
builder=$(cd "$builder" && pwd -P); hidden=$(cd "$hidden" && pwd -P)
case "$hidden/" in "$builder"/*) refuse "the hidden tree is inside the builder tree" ;; esac
case "$builder/" in "$hidden"/*) refuse "the builder tree is inside the hidden tree" ;; esac

sha() {
  if command -v sha256sum >/dev/null; then sha256sum -- "$1" | cut -d' ' -f1; else shasum -a 256 -- "$1" | cut -d' ' -f1; fi
}

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
: > "$tmp/hashes"; : > "$tmp/names"; : > "$tmp/files"; : > "$tmp/blobs"
count=0
while IFS= read -r -d '' f; do
  case "$f" in *$'\n'*) refuse "a hidden file name contains a newline" ;; esac
  sha "$f" >> "$tmp/hashes"
  basename -- "$f" >> "$tmp/names"
  printf '%s\0' "$f" >> "$tmp/files"
  git hash-object -- "$f" >> "$tmp/blobs"
  count=$((count + 1))
done < <(find "$hidden" -type f -print0)
[ "$count" -gt 0 ] || refuse "the hidden tree holds no files, so there is nothing to check"

leaks=0
report() { echo "LEAK: $1"; leaks=$((leaks + 1)); }

while IFS= read -r -d '' p; do
  grep -qxF -- "$(basename -- "$p")" "$tmp/names" && report "name matches a hidden file: $p"
  if [ -L "$p" ] && [ ! -e "$p" ]; then report "dangling symlink, cannot be checked: $p"; continue; fi
  [ -f "$p" ] || continue
  h=$(sha "$p") || { report "unreadable, cannot be checked: $p"; continue; }
  grep -qxF -- "$h" "$tmp/hashes" && report "content matches a hidden file: $p"
done < <(find -L "$builder" -print0 2>/dev/null)

while IFS= read -r -d '' hf; do
  while IFS= read -r -d '' p; do report "hard link or link to a hidden file: $p"; done < <(find -L "$builder" -samefile "$hf" -print0 2>/dev/null)
done < "$tmp/files"

while IFS= read -r -d '' g; do
  [ -d "$g" ] || continue
  while IFS= read -r blob; do
    git -c core.fsmonitor=false --git-dir="$g" cat-file -e "$blob" 2>/dev/null && report "hidden content is in the git object store: $g"
  done < "$tmp/blobs"
done < <(find "$builder" -name .git -print0)

if [ "$leaks" -gt 0 ]; then echo "check-hidden: FAILED, $leaks finding(s)" >&2; exit 1; fi
echo "check-hidden: ok ($count hidden files, none readable from the builder tree)"
