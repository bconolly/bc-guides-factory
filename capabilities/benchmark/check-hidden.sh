#!/usr/bin/env bash
set -euo pipefail
usage() { echo "usage: check-hidden.sh --builder <dir> --hidden <dir>" >&2; exit 2; }
refuse() { echo "refusing: $1" >&2; exit 2; }
builder=""; hidden=""; scan_work=0
while [ $# -gt 0 ]; do
  case "$1" in
    --scan-work) scan_work=1; shift ;;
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

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

sha() {
  if command -v sha256sum >/dev/null; then sha256sum -- "$1" | cut -d' ' -f1; else shasum -a 256 -- "$1" | cut -d' ' -f1; fi
}

probe_git() {
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0 \
    git -c core.sshCommand=false -c protocol.allow=never -c core.fsmonitor=false --git-dir="$tmp/probe" "$@"
}

list_to() {
  local out="$1"; shift
  find "$@" -print0 > "$out" 2> "$tmp/err" || refuse "find failed: $(head -c 300 "$tmp/err")"
}

git init -q --bare "$tmp/probe" 2>/dev/null || refuse "could not create the probe repository"
: > "$tmp/hashes"; : > "$tmp/names"; : > "$tmp/blobs"
list_to "$tmp/hidden.list" "$hidden" -type f
count=0
while IFS= read -r -d '' f; do
  case "$f" in *$'\n'*) refuse "a hidden file name contains a newline" ;; esac
  sha "$f" >> "$tmp/hashes"
  basename -- "$f" >> "$tmp/names"
  probe_git hash-object -- "$f" >> "$tmp/blobs"
  count=$((count + 1))
done < "$tmp/hidden.list"
[ "$count" -gt 0 ] || refuse "the hidden tree holds no files, so there is nothing to check"

leaks=0
report() { echo "LEAK: $1"; leaks=$((leaks + 1)); }

list_to "$tmp/builder.list" -L "$builder"
while IFS= read -r -d '' p; do
  if [ "$scan_work" = 1 ]; then case "$p" in */target/*|*/factory/*) continue ;; esac; fi
  if [ "$scan_work" = 0 ] && grep -qxF -- "$(basename -- "$p")" "$tmp/names"; then report "name matches a hidden file: $p"; fi
  if [ -L "$p" ] && [ ! -e "$p" ]; then
    if [ "$scan_work" = 1 ]; then echo "WARN: dangling symlink, not checked: $p"; else report "dangling symlink, cannot be checked: $p"; fi
    continue
  fi
  if [ -f "$p" ] && [ "$(basename -- "$p")" = .git ]; then report "gitlink file, cannot be checked: $p"; continue; fi
  [ -f "$p" ] || continue
  h=$(sha "$p") || { report "unreadable, cannot be checked: $p"; continue; }
  grep -qxF -- "$h" "$tmp/hashes" && report "content matches a hidden file: $p"
done < "$tmp/builder.list"

list_to "$tmp/stores.list" -L "$builder" -type d -name objects
while IFS= read -r -d '' o; do
  if [ "$scan_work" = 1 ]; then case "$o" in */target/*|*/factory/*) continue ;; esac; fi
  [ -f "$(dirname -- "$o")/HEAD" ] || continue
  case "$o" in *:*) report "git store path contains a colon, cannot be checked: $o"; continue ;; esac
  while IFS= read -r blob; do
    if GIT_ALTERNATE_OBJECT_DIRECTORIES="$o" probe_git cat-file -e "$blob" 2>/dev/null; then
      report "hidden content is in a git object store: $(dirname -- "$o")"
    fi
  done < "$tmp/blobs"
done < "$tmp/stores.list"

if [ "$leaks" -gt 0 ]; then echo "check-hidden: FAILED, $leaks finding(s)" >&2; exit 1; fi
echo "check-hidden: ok, no copy or link under the builder tree ($count hidden files checked)"
