#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd -P)"
factory="$(cd "$here/../.." && pwd -P)"
src="$here/project"

die() { echo "active-security: $*" >&2; exit 2; }
say() { echo "active-security: $*"; }

usage() {
  echo "usage: install.sh install|status|uninstall --project DIR [--force]" >&2
  exit 2
}

[ $# -ge 1 ] || usage
cmd="$1"; shift
case "$cmd" in install|status|uninstall) ;; *) usage ;; esac
project=""; force=0
while [ $# -gt 0 ]; do
  case "$1" in
    --project) [ $# -ge 2 ] || usage; project="$2"; shift ;;
    --force) force=1 ;;
    *) usage ;;
  esac
  shift
done
[ -n "$project" ] || usage
[ -d "$project" ] || die "project folder not found: $project"
[ ! -L "$project" ] || die "the project path is a symbolic link: $project"
project="$(cd "$project" && pwd -P)"
[ "$project" != "$factory" ] || die "run this for a project, not for the factory itself"

files() { (cd "$src" && find . -type f | sed 's#^\./##' | LC_ALL=C sort); }

check_path() {
  local rel="$1" part="$project"
  local IFS=/
  for seg in $rel; do
    part="$part/$seg"
    [ ! -L "$part" ] || die "refusing to write through a symbolic link: $part"
  done
}

do_install() {
  local rel dest kept=0
  while IFS= read -r rel; do
    dest="$project/$rel"
    check_path "$rel"
    if [ -e "$dest" ]; then
      if cmp -s "$src/$rel" "$dest"; then continue; fi
      if [ "$rel" = docs/plan/scope.toml ]; then say "kept your $rel (it is your authorisation, so it is never replaced)"; continue; fi
      if [ "$force" = 0 ]; then say "kept your changed $rel (use --force to replace it)"; kept=1; continue; fi
    fi
    mkdir -p "$(dirname "$dest")"
    cp "$src/$rel" "$dest"
    case "$rel" in *.sh) chmod +x "$dest" ;; esac
    say "wrote $rel"
  done < <(files)
  [ "$kept" = 0 ] || say "some files were kept; compare them with $src"
  cat <<EOF
active-security: next steps
  1. Fill in docs/plan/scope.toml (who authorised it, dates as dd/mm/yyyy, targets). Nothing runs until it is valid.
  2. Install the local tools: see docs/active-security.md.
  3. Optional, the Claude Code skills:
       claude plugin marketplace add $factory/plugins
       claude plugin install armature-active-security@armature
EOF
}

do_status() {
  local rel dest bad=0
  while IFS= read -r rel; do
    dest="$project/$rel"
    if [ ! -e "$dest" ]; then echo "  missing  $rel"; bad=1
    elif cmp -s "$src/$rel" "$dest"; then echo "  current  $rel"
    else echo "  changed  $rel"; fi
  done < <(files)
  for t in srt bwrap socat jq python3 schemathesis nuclei docker cargo-fuzz; do
    if command -v "$t" >/dev/null 2>&1; then echo "  tool     $t found"; else echo "  tool     $t not found"; fi
  done
  return "$bad"
}

do_uninstall() {
  local rel dest
  while IFS= read -r rel; do
    dest="$project/$rel"
    [ -e "$dest" ] || continue
    check_path "$rel"
    if cmp -s "$src/$rel" "$dest"; then rm -f "$dest"; say "removed $rel"
    else say "kept your changed $rel; remove it yourself if you no longer need it"; fi
  done < <(files)
  rmdir "$project/.github/active-security" 2>/dev/null || true
}

"do_$cmd"
