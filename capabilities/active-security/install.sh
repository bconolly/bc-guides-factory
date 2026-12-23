#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd -P)"
factory="$(cd "$here/../.." && pwd -P)"
. "$factory/capabilities/_lib/sha256.sh"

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
case "$project/" in "$factory"/*) die "run this for a project, not inside the factory" ;; esac

lib_files=(.github/active-security/sandbox.sh)

files() {
  local kind
  {
    for kind in project seed; do
      (cd "$here/$kind" && find . -type f | sed "s#^\./#$kind\t#")
    done
    printf 'lib\t%s\n' "${lib_files[@]}"
  } | LC_ALL=C sort -t $'\t' -k2
}

src() {
  case "$1" in
    lib) printf '%s\n' "$factory/capabilities/_lib/${2##*/}" ;;
    *) printf '%s\n' "$here/$1/$2" ;;
  esac
}

check_path() {
  local rel="$1" part="$project"
  local IFS=/
  for seg in $rel; do
    part="$part/$seg"
    [ ! -L "$part" ] || die "refusing to write through a symbolic link: $part"
  done
}

record_rel=.armature/active-security.sha256

record_safe() {
  local dir="$project/.armature" file="$project/$record_rel"
  [ ! -L "$dir" ] && [ ! -L "$file" ] && { [ ! -e "$dir" ] || [ -d "$dir" ]; } && { [ ! -e "$file" ] || [ -f "$file" ]; }
}

record_usable() {
  local file="$project/$record_rel"
  record_safe && [ -f "$file" ] && [ -r "$file" ] && ! LC_ALL=C grep -qvE '^[0-9a-f]{64}  [^[:cntrl:]]+$' "$file"
}

recorded_lines() { record_usable || return 0; awk -v p="$1" 'substr($0, 67) == p' "$project/$record_rel"; }

unedited() {
  local hash
  hash="$(sha256_of "$project/$1" 2>/dev/null)" || return 1
  grep -qxF -- "$hash  $1" <<<"$(recorded_lines "$1")"
}

save_record() {
  local tmp
  if ! record_safe; then say "did not write $record_rel: it or .armature is not a plain file or folder"; return 0; fi
  mkdir -p "$project/.armature"
  tmp="$(mktemp "$project/.armature/.hashes.XXXXXX")"
  printf '%s' "$1" > "$tmp"
  chmod 644 "$tmp"
  mv -f "$tmp" "$project/$record_rel"
}

do_install() {
  local kind rel dest source kept=0 hashes="" hash old
  if { [ -e "$project/$record_rel" ] || [ -L "$project/$record_rel" ]; } && ! record_usable; then
    say "ignoring $record_rel: it is not a readable plain file of sha256 lines, so differing files are kept"
  fi
  while IFS=$'\t' read -r kind rel; do
    dest="$project/$rel"
    check_path "$rel"
    source="$(src "$kind" "$rel")"
    if ! cmp -s "$source" "$dest"; then
      if [ -e "$dest" ]; then
        if [ "$kind" = seed ]; then say "kept your $rel (it is yours, so it is never replaced)"; continue; fi
        if [ "$force" = 0 ] && ! unedited "$rel"; then
          say "kept your $rel (it differs and is not recorded as unedited)"
          old="$(recorded_lines "$rel")"; hashes+="${old:+$old$'\n'}"
          kept=1; continue
        fi
      fi
      mkdir -p "$(dirname "$dest")"
      cp "$source" "$dest"
      case "$rel" in *.sh) chmod +x "$dest" ;; esac
      say "wrote $rel"
    fi
    if [ "$kind" != seed ] && hash="$(sha256_of "$source")"; then hashes+="$hash  $rel"$'\n'; fi
  done < <(files)
  save_record "$hashes"
  cat <<EOF
active-security: next steps
  1. Fill in docs/plan/scope.toml (who authorised it, dates as dd/mm/yyyy, targets). Nothing runs until it is valid.
  2. Install the local tools: see docs/active-security.md.
  3. Optional, the Claude Code skills:
       claude plugin marketplace add $factory/plugins
       claude plugin install armature-active-security@armature
EOF
  [ "$kept" = 0 ] || { say_kept; exit 1; }
}

say_kept() {
  say "some files were kept, so this version is not recorded. Compare them with $here/project."
  say "To replace every kept file, losing your edits to them:"
  printf '  bash %q install active-security --project %q -- --force\n' "$factory/capabilities/cap.sh" "$project"
}

do_status() {
  local kind rel dest bad=0
  while IFS=$'\t' read -r kind rel; do
    dest="$project/$rel"
    if [ ! -e "$dest" ]; then echo "  missing  $rel"; bad=1
    elif cmp -s "$(src "$kind" "$rel")" "$dest"; then echo "  current  $rel"
    else echo "  changed  $rel"; fi
  done < <(files)
  for t in srt bwrap socat schemathesis nuclei docker cargo-fuzz; do
    if command -v "$t" >/dev/null 2>&1; then echo "  tool     $t found"; else echo "  tool     $t not found"; fi
  done
  return "$bad"
}

do_uninstall() {
  local kind rel dest dir
  while IFS=$'\t' read -r kind rel; do
    dest="$project/$rel"
    [ -e "$dest" ] || continue
    check_path "$rel"
    if cmp -s "$(src "$kind" "$rel")" "$dest" || unedited "$rel"; then
      rm -f "$dest"; say "removed $rel"
      dir="$(dirname "$rel")"
      while [ "$dir" != . ] && rmdir "$project/$dir" 2>/dev/null; do dir="$(dirname "$dir")"; done
    else say "kept your changed $rel; remove it yourself if you no longer need it"; fi
  done < <(files)
  if record_safe; then rm -f "$project/$record_rel"; rmdir "$project/.armature" 2>/dev/null || true; fi
}

"do_$cmd"
