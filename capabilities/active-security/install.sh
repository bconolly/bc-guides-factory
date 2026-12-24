#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd -P)"
factory="$(cd "$here/../.." && pwd -P)"
. "$factory/capabilities/_lib/sha256.sh"
. "$factory/capabilities/_lib/plain.sh"

command -v jq >/dev/null 2>&1 || { echo "active-security: jq is required" >&2; exit 2; }
die() { echo "active-security: $(clean "$*")" >&2; exit 2; }
say() { echo "active-security: $(clean "$*")"; }
row() { echo "  $(clean "$*")"; }

usage() {
  echo "usage: install.sh install|status|uninstall --project DIR [--force]" >&2
  exit 2
}

[ $# -ge 1 ] || usage
cmd="$1"; shift
case "$cmd" in install|status|uninstall) ;; *) usage ;; esac
project=""; force=0; fresh=0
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
resolved="$(CDPATH= cd -- "$project" 2>/dev/null && pwd -P)" || die "project folder cannot be entered: $project"
project="$resolved"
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

first_link() {
  local seg segs part="$project"
  IFS=/ read -ra segs <<<"$1"
  for seg in "${segs[@]}"; do
    part="$part/$seg"
    [ ! -L "$part" ] || { printf '%s\n' "$part"; return 0; }
  done
  return 1
}

check_path() {
  local link
  ! link="$(first_link "$1")" || die "refusing to write through a symbolic link: $link"
}

check_dest() {
  local rel="$1" dir
  check_path "$rel"
  [ ! -e "$project/$rel" ] || [ -f "$project/$rel" ] || die "refusing to replace what is not a regular file: $project/$rel"
  dir="$(dirname "$rel")"
  while [ "$dir" != . ]; do
    [ ! -e "$project/$dir" ] || [ -d "$project/$dir" ] || die "not a folder: $project/$dir"
    dir="$(dirname "$dir")"
  done
}

record_rel=.armature/active-security.sha256

unseen() {
  local dir="$project/$1"
  ! armature_unentered "$project" >/dev/null || return 0
  while dir="${dir%/*}"; [ "$dir" != "$project" ] && [ ! -e "$dir" ]; do [ ! -L "$dir" ] || return 0; done
  [ -d "$dir" ] && [ ! -x "$dir" ]
}

record_safe() { armature_plain "$project" "$project/$record_rel"; }

record_readable() { record_safe && [ -f "$project/$record_rel" ] && [ -r "$project/$record_rel" ]; }
record_text() { LC_ALL=C sed $'s/\r*$//' "$project/$record_rel"; }
record_ends_whole() { [ "$(tail -c1 "$project/$record_rel" 2>/dev/null | wc -l)" -eq 1 ]; }
record_usable() { record_readable && record_ends_whole && record_text >/dev/null 2>&1 && LC_ALL=C grep -a -q . <(record_text) && ! LC_ALL=C grep -a -qvE '^[0-9a-f]{64}  [^[:cntrl:]]+$' <(record_text); }
record_absent() { record_safe && [ ! -e "$project/$record_rel" ]; }
record_refused() { ! record_usable && ! record_absent; }
record_trouble="$record_rel is not a readable plain file of sha256 lines"

lines_for() { LC_ALL=C awk -v p="$2" 'substr($0, 67) == p' "$1"; }
recorded_lines() { record_usable || return 0; lines_for <(record_text) "$1"; }

unedited() {
  local hash known
  hash="$(sha256_of "$project/$1" 2>/dev/null)" || return 1
  ! record_refused || return 1
  known="$(recorded_lines "$1")"
  [ -n "$known" ] || known="$(lines_for "$here/released.sha256" "$1")"
  LC_ALL=C grep -qxF -- "$hash  $1" <<<"$known"
}

kept_mark="$(printf '%064d' 0)"
marked() { record_readable && LC_ALL=C grep -a -qxF -- "$kept_mark  $1" <(record_text); }
keep_mark() { hashes+="$kept_mark  $1"$'\n'; }
plain_file() { [ ! -L "$project/$1" ] && [ -f "$project/$1" ]; }
present() { [ -e "$project/$1" ] || [ -L "$project/$1" ] || unseen "$1"; }
claimed() { present "$2" && { marked "$2" || { [ "$1" = seed ] && [ "$fresh" = 1 ]; }; }; }
binding() { [ "$force" = 0 ] || [ "$1" = seed ]; }
held() { claimed "$1" "$2" && binding "$1"; }

listed() {
  local entry
  for entry in "${list[@]}"; do [ "${entry#*$'\t'}" != "$1" ] || return 0; done
  return 1
}

orphan_marks() {
  local line rel
  record_readable || return 0
  while IFS= read -r line; do
    rel="${line:66}"
    case "/$rel/" in *//*|*/../*|*/./*|*[[:cntrl:]]*) continue ;; esac
    if ! listed "$rel" && { first_link "${rel%/*}" >/dev/null || present "$rel"; }; then keep_mark "$rel"; fi
  done < <(record_text | LC_ALL=C grep -a "^$kept_mark  " | LC_ALL=C sort -u)
}

say_held() {
  if [ "$1" = seed ]; then say "kept your $2 (it is yours, so it is never replaced)"
  else say "kept your $2 (an uninstall kept it)"; kept=1; fi
}

add_line() {
  local hash
  hash="$(sha256_of "$1")" && hashes+="$hash  $2"$'\n'
}

keep_line() {
  local old
  if ! record_refused; then old="$(recorded_lines "$1")"; hashes+="${old:+$old$'\n'}"
  elif present "$1"; then keep_mark "$1"; fi
}

save_record() {
  local tmp
  [ -n "$1" ] || return 0
  if ! record_safe; then say "did not write $record_rel: it or .armature is not a plain file or folder"; return 0; fi
  mkdir -p "$project/.armature"
  tmp="$(mktemp "$project/.armature/.hashes.XXXXXX")"
  printf '%s' "$1" > "$tmp"
  chmod 644 "$tmp"
  mv -f "$tmp" "$project/$record_rel"
}

install_one() {
  local kind="$1" rel="$2" dest="$project/$2" source
  source="$(src "$kind" "$rel")"
  if [ -n "${claim[$rel]:-}" ] && binding "$kind"; then
    keep_mark "$rel"
    cmp -s "$source" "$dest" || say_held "$kind" "$rel"
    return 0
  fi
  if ! cmp -s "$source" "$dest"; then
    if [ -e "$dest" ]; then
      if [ "$kind" = seed ]; then say_held "$kind" "$rel"; return 0; fi
      if [ "$force" = 0 ] && ! unedited "$rel"; then
        say "kept your $rel (it differs and is not known to be unedited)"
        keep_line "$rel"
        kept=1; return 0
      fi
    fi
    mkdir -p "$(dirname "$dest")"
    cp "$source" "$dest"
    wrote="$rel"
    case "$rel" in *.sh) chmod +x "$dest" ;; esac
    say "wrote $rel"
  fi
  if [ "$kind" != seed ]; then add_line "$source" "$rel" || true; fi
}

record_progress() {
  local entry kind rel source
  for entry in "${list[@]:done_count}"; do
    IFS=$'\t' read -r kind rel <<<"$entry"
    if [ -n "${claim[$rel]:-}" ] && [ "$rel" != "$wrote" ]; then keep_mark "$rel"; continue; fi
    [ "$kind" != seed ] || continue
    source="$(src "$kind" "$rel")"
    { cmp -s "$source" "$project/$rel" && add_line "$source" "$rel"; } || keep_line "$rel"
  done
  save_record "$hashes"
}

check_permissions() {
  local need
  if need="$(armature_unwritable "$project")" ||
    { [ "$force" = 0 ] && need="$(armature_unreadable "$project" "read, write and search" "$project/$record_rel")"; }; then
    die "nothing changed: give yourself $need, then run this again"
  fi
}

do_install() {
  local entry kind rel
  check_permissions
  list=(); hashes=""; kept=0; done_count=0; wrote=""
  declare -gA claim=()
  record_usable || fresh=1
  local fate="differing files are kept"
  [ "$force" = 0 ] || fate="--force replaces differing files, never docs/plan/scope.toml"
  if record_refused; then say "ignoring the hash record: $record_trouble, so $fate"; fi
  mapfile -t list < <(files)
  for entry in "${list[@]}"; do
    IFS=$'\t' read -r kind rel <<<"$entry"
    check_dest "$rel"
    if claimed "$kind" "$rel" || { record_refused && cmp -s "$(src "$kind" "$rel")" "$project/$rel"; }; then claim[$rel]=1; fi
  done
  orphan_marks
  trap record_progress EXIT
  for entry in "${list[@]}"; do
    IFS=$'\t' read -r kind rel <<<"$entry"
    install_one "$kind" "$rel"
    done_count=$((done_count+1))
  done
  trap - EXIT
  save_record "$hashes"
  cat <<EOF
active-security: next steps
  1. Fill in docs/plan/scope.toml (who authorised it, dates as dd/mm/yyyy, targets). Nothing runs until it is valid.
  2. Install the local tools: see docs/active-security.md.
  3. Optional, the Claude Code skills:
       claude plugin marketplace add $(clean "$factory/plugins")
       claude plugin install armature-active-security@armature
EOF
  [ "$kept" = 0 ] || { say_kept; exit 1; }
}

say_kept() {
  say "some files were kept, so this install is not complete. Compare them with $here/project."
  say "To replace every kept file, losing your edits to them:"
  printf '  bash %q install active-security --project %q -- --force\n' "$factory/capabilities/cap.sh" "$project"
}

do_status() {
  local kind rel dest bad=0
  while IFS=$'\t' read -r kind rel; do
    dest="$project/$rel"
    if ! present "$rel"; then row "missing  $rel"; bad=1
    elif ! plain_file "$rel"; then row "blocked  $rel (it cannot be seen, or a link, folder or pipe is in its place)"; bad=1
    elif cmp -s "$(src "$kind" "$rel")" "$dest"; then row "current  $rel"
    else row "changed  $rel"; fi
  done < <(files)
  for t in srt bwrap socat schemathesis nuclei docker cargo-fuzz; do
    if command -v "$t" >/dev/null 2>&1; then echo "  tool     $t found"; else echo "  tool     $t not found"; fi
  done
  return "$bad"
}

removable() {
  ! held "$1" "$2" && plain_file "$2" && { [ "$1" != seed ] || record_usable; } &&
    { [ "$force" = 1 ] || ! record_refused; } &&
    { cmp -s "$(src "$1" "$2")" "$project/$2" || { [ "$1" != seed ] && unedited "$2"; }; }
}

remove_file() {
  local dir
  rm -f "$project/$1"; say "removed $1"
  dir="$(dirname "$1")"
  while [ "$dir" != . ] && rmdir "$project/$dir" 2>/dev/null; do dir="$(dirname "$dir")"; done
}

forget_record() {
  if record_safe; then rm -f "$project/$record_rel"; rmdir "$project/.armature" 2>/dev/null || true; fi
}

do_uninstall() {
  local entry kind rel old marks lasting=0 gone=() stay=()
  check_permissions
  mapfile -t list < <(files)
  if record_refused && [ "$force" = 0 ]; then say "$record_trouble, so a file you kept cannot be told apart and none is removed; --force removes those that match the factory"; fi
  hashes=""
  orphan_marks
  [ -z "$hashes" ] || lasting=1
  for entry in "${list[@]}"; do
    IFS=$'\t' read -r kind rel <<<"$entry"
    present "$rel" || continue
    unseen "$rel" || check_path "$(dirname "$rel")"
    if removable "$kind" "$rel"; then gone+=("$rel"); continue; fi
    stay+=("$rel")
    [ "$kind" = seed ] || lasting=1
  done
  for rel in ${stay[@]+"${stay[@]}"}; do keep_mark "$rel"; done
  marks="$hashes"
  [ "$lasting" = 0 ] || record_safe ||
    die "cannot record the files to keep, so nothing was removed: move aside $record_rel or .armature, which is not a plain file or folder"
  if [ -n "$marks" ] && record_safe; then
    for rel in ${gone[@]+"${gone[@]}"}; do old="$(recorded_lines "$rel")"; hashes+="${old:+$old$'\n'}"; done
    save_record "$hashes"
  fi
  for rel in ${gone[@]+"${gone[@]}"}; do remove_file "$rel"; done
  for rel in ${stay[@]+"${stay[@]}"}; do say "kept your $rel; remove it yourself if you no longer need it"; done
  if [ "$lasting" = 1 ]; then save_record "$marks"; else forget_record; fi
}

"do_$cmd"
