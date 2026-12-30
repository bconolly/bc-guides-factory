#!/usr/bin/env bash
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/check-patterns.sh" || { echo "check.sh: check-patterns.sh missing" >&2; exit 2; }
shopt -s nocasematch
link_path=() link_sha=() reached_at=() reached_as=() passed=() links_cut=""

usage() {
  echo "check.sh: $1" >&2
  [ -n "${PR_CHECK_MAIN:-}" ] && echo "usage: check.sh --base SHA --head REF [--project DIR] [--skip protected-untouched]" >&2
  exit 2
}

parse_check_args() {
  local allowed=" $1 " flag
  shift
  while [ $# -gt 0 ]; do
    flag="$1"
    [[ "$allowed" == *" $flag "* ]] || usage "unknown argument"
    [ $# -ge 2 ] || usage "$flag needs a value"
    case "$flag" in
      --project) project="$2" ;; --base) base="$2" ;; --head) headref="$2" ;; --slice) slice="$2" ;;
      --skip) [ "$2" = protected-untouched ] || usage "--skip takes only protected-untouched"; skip="$2" ;;
    esac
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

find_link() {
  local i
  for ((i=0; i<${#link_path[@]}; i++)); do [[ "${link_path[i]}" != "$1" ]] || { found=$i; return 0; }; done
  return 1
}

reach() {
  local i as=$2
  if protected_path "$as/x"; then as=.claude; elif protected_path "${as##*/}"; then as=${as##*/}; fi
  for ((i=side; i<${#reached_at[@]}; i++)); do [[ "${reached_at[i]}" != "$1" || "${reached_as[i]}" != "$as" ]] || return 0; done
  reached_at+=("$1"); reached_as+=("$as")
}

walk() {
  local left=${1##*/} cur="" part next target hops=0
  [[ $1 != */* ]] || cur=${1%/*}
  while [ -n "$left" ]; do
    part=${left%%/*}
    [[ $left == */* ]] && left=${left#*/} || left=""
    case $part in
      ''|.) continue ;;
      ..) [ -n "$cur" ] || return 0; [[ $cur == */* ]] && cur=${cur%/*} || cur=""; continue ;;
    esac
    next=${cur:+$cur/}$part
    find_link "$next" || { cur=$next; continue; }
    passed+=("$next")
    (( ++hops <= 40 )) || { [ -z "$left" ] || links_cut=1; return 0; }
    target=$(g cat-file blob "${link_sha[found]}" && printf .) || { links_cut=1; return 0; }
    target=${target%.}
    [[ $target != /* ]] || return 0
    left=$target${left:+/$left}
  done
  reach "$cur" "$2"
}

follow_links() {
  local ref entry meta side i n at as rest found
  reached_at=() reached_as=() passed=() links_cut=""
  for ref in "$base" "$head"; do
    link_path=() link_sha=() side=${#reached_at[@]}
    while IFS= read -r -d '' entry; do
      case $entry in
        /0) ;;
        /*) links_cut=1 ;;
        120000\ *) meta=${entry%%$'\t'*}; link_path+=("${entry#*$'\t'}"); link_sha+=("${meta##* }") ;;
      esac
    done < <(g ls-tree -r -z --full-tree "$ref"; printf '/%s\0' "$?")
    for ((i=0; i<${#link_path[@]}; i++)); do ! protected_link "${link_path[i]}" || walk "${link_path[i]}" "${link_path[i]}"; done
    for ((n=side; n<${#reached_at[@]}; n++)); do
      [ $((n - side)) -lt 500 ] || { links_cut=1; break; }
      at=${reached_at[n]} as=${reached_as[n]}
      for ((i=0; i<${#link_path[@]}; i++)); do
        below "${link_path[i]}" "$at" && protected_link "$as$rest" || continue
        walk "${link_path[i]}" "$as$rest"
      done
    done
  done
}

alias_protected() {
  if [ -z "$2" ]; then protected_link "$1"; else protected_path "$1$2"; fi
}

reaches_protected() {
  local i rest
  ! protected_path "$1" || return 0
  for ((i=0; i<${#passed[@]}; i++)); do [[ "$1" != "${passed[i]}" ]] || return 0; done
  for ((i=0; i<${#reached_at[@]}; i++)); do
    ! { below "$1" "${reached_at[i]}" && alias_protected "${reached_as[i]}" "$rest"; } || return 0
  done
  return 1
}

check_protected() {
  local e path bad=""
  for e in ${changed[@]+"${changed[@]}"}; do
    path=${e#*:}
    ! reaches_protected "$path" || bad="$bad $path"
  done
  [ -z "$links_cut" ] || bad="$bad links-not-followed"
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
  check_tests
  [ "${1:-}" = protected-untouched ] || check_protected
  check_symlinks
}

pr_check_main() {
  local project="." base="" headref="" skip="" head overall changed prefix
  PR_CHECK_MAIN=1
  parse_check_args "--project --base --head --skip" "$@"
  init_checks
  run_pr_checks "$skip"
  if [ "$overall" = 0 ]; then echo "CHECKS PASS"; else echo "CHECKS FAIL"; fi
  return "$overall"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  set -u
  pr_check_main "$@"
  exit $?
fi
