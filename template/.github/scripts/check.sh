#!/usr/bin/env bash
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/check-patterns.sh" || { echo "check.sh: check-patterns.sh missing" >&2; exit 2; }
shopt -s nocasematch
link_path=() link_to=() behind_at=() behind_as=() links_cut=""

usage() {
  echo "check.sh: $1" >&2
  [ -n "${PR_CHECK_MAIN:-}" ] && echo "usage: check.sh --base SHA --head REF [--project DIR]" >&2
  exit 2
}

parse_check_args() {
  local allowed=" $1 " flag
  shift
  while [ $# -gt 0 ]; do
    flag="$1"
    [[ "$allowed" == *" $flag "* ]] || usage "unknown argument"
    [ $# -ge 2 ] || usage "$flag needs a value"
    case "$flag" in --project) project="$2" ;; --base) base="$2" ;; --head) headref="$2" ;; --slice) slice="$2" ;; esac
    shift 2
  done
  [ -d "$project" ] || usage "--project must be a directory"
  [ -n "$base" ] || usage "--base is required"
  [ -n "$headref" ] || usage "--head is required"
  [[ "$base" != -* && "$headref" != -* ]] || usage "--base and --head may not start with a dash"
}

init_checks() {
  project=$(cd "$project" && pwd -P)
  export GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null GIT_ATTR_NOSYSTEM=1
  base=$(g rev-parse --verify --quiet "$base^{commit}") || usage "--base is not a commit in the project"
  head=$(g rev-parse --verify --quiet "$headref^{commit}") || usage "--head is not a commit in the project"
  prefix=$(g rev-parse --show-prefix)
  overall=0
  changed=()
  while IFS= read -r -d '' st && IFS= read -r -d '' path; do changed+=("$st:$path"); done < <(gd --name-status -z "$base" "$head")
  follow_links
}

g() { git --no-replace-objects -c core.fsmonitor=false -c core.hooksPath=/dev/null -c diff.external= -c core.attributesFile=/dev/null -c color.ui=never -c advice.graftFileDeprecated=false -C "$project" "$@"; }
gd() { g diff --no-color --text --no-ext-diff --no-textconv --no-renames --full-index "$@"; }
clean() { printf '%s' "$1" | tr -cd 'A-Za-z0-9 ._:,/=-' | cut -c1-200; }
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $(clean "$2")"; overall=1; }

count() { grep -cE -- "$1" || true; }

check_tests() {
  local e st path bad="" add rem body added removed jsadded
  for e in ${changed[@]+"${changed[@]}"}; do
    st=${e%%:*}; path=${e#*:}
    [[ "${path#"$prefix"}" =~ $TEST_PATH_RE ]] || continue
    case "$st" in
      A) ;;
      D) bad="$bad deleted:$path" ;;
      *) read -r add rem _ < <(gd --numstat "$base" "$head" -- ":(top,literal)$path")
         { [[ "$add" =~ ^[0-9]+$ ]] && [[ "$rem" =~ ^[0-9]+$ ]] && [ "$rem" -le "$add" ]; } || bad="$bad shortened:$path" ;;
    esac
  done
  body=$(gd -U0 "$base" "$head" -- . ':(exclude)docs' ':(exclude)*.md')
  added=$(grep -E '^\+[^+]' <<<"$body" | sed 's/^+//'); removed=$(grep -E '^-[^-]' <<<"$body" | sed 's/^-//')
  jsadded=$(gd -U0 "$base" "$head" -- '*.js' '*.jsx' '*.ts' '*.tsx' '*.mjs' '*.cjs' '*.mts' '*.cts' '*.vue' '*.svelte' ':(exclude)docs' | grep -E '^\+[^+]' | sed 's/^+//')
  { grep -qiE -- "$SKIP" <<<"$added" || grep -qE -- "$SKIPJS" <<<"$jsadded"; } && bad="$bad skip-marker-added"
  [ "$(count "$MARK" <<<"$removed")" -le "$(count "$MARK" <<<"$added")" ] || bad="$bad test-markers-lost"
  [ "$(count "$ASSERT" <<<"$removed")" -le "$(count "$ASSERT" <<<"$added")" ] || bad="$bad assertions-lost"
  [ $(( $(count "$SHOULD_PANIC" <<<"$added") - $(count "$SHOULD_PANIC" <<<"$removed") )) -le $(( $(count "$TESTMARK" <<<"$added") - $(count "$TESTMARK" <<<"$removed") )) ] || bad="$bad should-panic-added"
  if [ -z "$bad" ]; then pass tests-unchanged; else fail tests-unchanged "$bad"; fi
}

protected_path() { [[ "$1" =~ $PROTECTED || "${1#"$prefix"}" =~ $PROTECTED ]]; }
protected_link() {
  local under
  for under in '' / /plan.md /x/plan.md /plan/plan.md; do ! protected_path "$1$under" || return 0; done
  return 1
}

below() {
  if [ -z "$2" ]; then rest=/$1; elif [[ "$1" == "$2" || "$1" == "$2"/* ]]; then rest=${1:${#2}}; else return 1; fi
}

resolve_link() {
  local left=$2 part dir=""
  [[ $left != /* ]] || return 1
  [[ $1 != */* ]] || dir=${1%/*}
  while [ -n "$left" ]; do
    part=${left%%/*}
    [[ $left == */* ]] && left=${left#*/} || left=""
    case $part in
      ''|.) ;;
      ..) [ -n "$dir" ] || return 1; [[ $dir == */* ]] && dir=${dir%/*} || dir="" ;;
      *) dir=${dir:+$dir/}$part ;;
    esac
  done
  resolved=$dir
}

behind() {
  local i
  for ((i=0; i<${#behind_at[@]}; i++)); do [[ "${behind_at[i]}" != "$1" || "${behind_as[i]}" != "$2" ]] || return 0; done
  behind_at+=("$1"); behind_as+=("$2")
}

follow_links() {
  local ref meta path sha resolved rest at as to i n
  link_path=() link_to=() behind_at=() behind_as=() links_cut=""
  for ref in "$base" "$head"; do
    while IFS= read -r -d '' meta; do
      path=${meta#*$'\t'} sha=${meta%%$'\t'*}
      [[ $meta == 120000\ * ]] || continue
      resolve_link "$path" "$(g cat-file blob "${sha##* }")" || resolved=//
      link_path+=("$path"); link_to+=("$resolved")
      ! protected_link "$path" || behind "$resolved" "$path"
    done < <(g ls-tree -r -z --full-tree "$ref")
  done
  for ((n=0; n<${#behind_at[@]}; n++)); do
    [ "$n" -lt 500 ] || { links_cut=1; return; }
    at=${behind_at[n]} as=${behind_as[n]}
    for ((i=0; i<${#link_path[@]}; i++)); do
      if below "${link_path[i]}" "$at"; then behind "${link_to[i]}" "$as$rest"
      elif below "$at" "${link_path[i]}"; then to=${link_to[i]}$rest; behind "${to#/}" "$as"
      fi
    done
  done
}

reaches_protected() {
  local i rest seen is_link=""
  for ((i=0; i<${#link_path[@]}; i++)); do [[ "$1" != "${link_path[i]}" ]] || is_link=1; done
  if [ -n "$is_link" ]; then ! protected_link "$1" || return 0; else ! protected_path "$1" || return 0; fi
  for ((i=0; i<${#behind_at[@]}; i++)); do
    below "$1" "${behind_at[i]}" || continue
    seen=${behind_as[i]}$rest; seen=${seen#/}
    if [ -z "$rest" ] || [ -n "$is_link" ]; then ! protected_link "$seen" || return 0; else ! protected_path "$seen" || return 0; fi
  done
  return 1
}

check_protected() {
  local e path bad=""
  for e in ${changed[@]+"${changed[@]}"}; do
    path=${e#*:}
    ! reaches_protected "$path" || bad="$bad $path"
  done
  [ -z "$links_cut" ] || bad="$bad too-many-protected-links"
  if [ -z "$bad" ]; then pass protected-untouched; else fail protected-untouched "changed:$bad"; fi
}
check_symlinks() {
  local bad="" meta path target
  while IFS= read -r -d '' meta && IFS= read -r -d '' path; do
    set -- $meta 
    case "$2" in
      160000) bad="$bad submodule:$path" ;;
      120000) target=$(g cat-file blob "$4" 2>/dev/null)
              { [[ "$target" == /* ]] || [[ "$target" =~ (^|/)\.\.(/|$) ]]; } && bad="$bad $path" ;;
    esac
  done < <(gd --raw -z "$base" "$head")
  if [ -z "$bad" ]; then pass no-outside-symlinks; else fail no-outside-symlinks "not allowed:$bad"; fi
}


run_pr_checks() {
  check_tests; check_protected; check_symlinks
}

pr_check_main() {
  local project="." base="" headref="" head overall changed prefix
  PR_CHECK_MAIN=1
  parse_check_args "--project --base --head" "$@"
  init_checks
  run_pr_checks
  if [ "$overall" = 0 ]; then echo "CHECKS PASS"; else echo "CHECKS FAIL"; fi
  return "$overall"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  set -u
  pr_check_main "$@"
  exit $?
fi
