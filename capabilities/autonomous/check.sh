#!/usr/bin/env bash
# End-of-run checker for an unattended run (autonomous add-on, task U3). Mac and Linux, bash only.
#
#   check.sh --project DIR --base SHA [--head REF]      (head defaults to HEAD)
#
# Prints one line per check, PASS or FAIL, then CHECKS PASS or CHECKS FAIL. Exit 0 if all pass, 1 if any fails,
# 2 for a usage error. It reads only git objects and the files git reports. It never trusts the agent's own
# report, never runs anything the project's git config names, and keeps the output to plain characters.
#
#   tests-unchanged       no test file deleted or shortened, no skip or ignore marker added, no test marker lost
#   protected-untouched   no change to .claude, CLAUDE.md, .mcp.json, the plan or its approval, .github/workflows,
#                         toolchain files or .gitattributes (planned CI changes are FAILED too, so the owner looks)
#   no-outside-symlinks   no new symlink pointing outside the project
#   reviewed-head         every task is done, and only docs/plan files changed after the last reviewed head
#   nothing-merged        a straight line of commits from the base, on a branch other than main or master
#   clean-tree            nothing left uncommitted
set -u
project=""; base=""; headref="HEAD"; argerr=""
while [ $# -gt 0 ]; do
  case "$1" in
    --project|--base|--head)
      if [ $# -lt 2 ]; then argerr="$1 needs a value"; break; fi
      case "$1" in --project) project="$2" ;; --base) base="$2" ;; --head) headref="$2" ;; esac
      shift 2 ;;
    *) argerr="unknown argument"; break ;;
  esac
done
usage() { echo "check.sh: $1" >&2; exit 2; }
[ -z "$argerr" ] || usage "$argerr"
[ -d "$project" ] || usage "--project must be a directory"
[ -n "$base" ] || usage "--base is required"
project=$(cd "$project" && pwd -P)
# Every git call ignores the project's own fsmonitor, hooks, external diff and textconv settings.
g() { git -c core.fsmonitor=false -c core.hooksPath=/dev/null -c diff.external= -C "$project" "$@"; }
gd() { g diff --no-ext-diff --no-textconv --no-renames "$@"; }
clean() { printf '%s' "$1" | tr -cd 'A-Za-z0-9 ._:,/=-' | cut -c1-200; }
base=$(g rev-parse --verify --quiet "$base^{commit}") || usage "--base is not a commit in the project"
head=$(g rev-parse --verify --quiet "$headref^{commit}") || usage "--head is not a commit in the project"

overall=0
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $(clean "$2")"; overall=1; }

TESTPATH='(^|/)(tests?|__tests__|specs?)/|(^|/)test_[^/]*$|_tests?\.[^/]*$|\.(test|spec)\.[^/]*$'
SKIP='#\[ignore\]|\.skip\(|\bxit\(|\bxdescribe\(|\bit\.todo\(|\.only\(|@pytest\.mark\.skip|@unittest\.skip|\bt\.[Ss]kip\('
MARK='#\[test\]|^[[:space:]]*(it|test)\('
PROTECTED='(^|/)\.claude/|(^|/)CLAUDE(\.local)?\.md$|(^|/)\.mcp\.json$|^docs/plan/(APPROVED|plan\.md)$|^\.github/workflows/|(^|/)rust-toolchain(\.toml)?$|(^|/)\.gitattributes$'

# name-status with NUL separators: "S\0path\0" per file.
changed=()
while IFS= read -r -d '' st && IFS= read -r -d '' path; do changed+=("$st:$path"); done < <(gd --name-status -z "$base" "$head")

check_tests() {
  local e st path bad="" nums rem
  for e in "${changed[@]}"; do
    st=${e%%:*}; path=${e#*:}
    [[ "$path" =~ $TESTPATH ]] || continue
    case "$st" in
      A) ;;
      D) bad="$bad deleted:$path" ;;
      *) nums=$(gd --numstat "$base" "$head" -- "$path" | head -1); rem=$(awk '{print $2}' <<<"$nums")
         [ "$rem" = "0" ] || bad="$bad shortened:$path" ;;
    esac
  done
  local body added removed
  body=$(gd -U0 "$base" "$head" -- . ':(exclude)docs' ':(exclude)*.md')
  grep -E '^\+[^+]' <<<"$body" | grep -qE "$SKIP" && bad="$bad skip-marker-added"
  added=$(grep -E '^\+[^+]' <<<"$body" | grep -cE "^\\+($MARK)"); removed=$(grep -E '^-[^-]' <<<"$body" | grep -cE "^-($MARK)")
  [ "$removed" -le "$added" ] || bad="$bad test-markers-lost:$((removed-added))"
  if [ -z "$bad" ]; then pass tests-unchanged; else fail tests-unchanged "$bad"; fi
}

check_protected() {
  local e bad=""
  for e in "${changed[@]}"; do [[ "${e#*:}" =~ $PROTECTED ]] && bad="$bad ${e#*:}"; done
  if [ -z "$bad" ]; then pass protected-untouched; else fail protected-untouched "changed:$bad"; fi
}

# escapes PATH TARGET: succeeds if the link at PATH points outside the project.
escapes() {
  local part depth=0 dir
  case "$2" in /*) return 0 ;; esac
  dir=$(dirname "$1"); [ "$dir" = . ] && dir=""
  local full="$dir/$2" IFS=/; for part in $full; do
    case "$part" in ""|.) ;; ..) depth=$((depth-1)); [ "$depth" -ge 0 ] || return 0 ;; *) depth=$((depth+1)) ;; esac
  done
  return 1
}
check_symlinks() {
  local bad="" meta sha path target
  while IFS= read -r -d '' meta && IFS= read -r -d '' path; do
    set -- $meta   # :oldmode newmode oldsha newsha status
    [ "$2" = 120000 ] || continue
    target=$(g cat-file blob "$4" 2>/dev/null)
    escapes "$path" "$target" && bad="$bad $path"
  done < <(gd --raw -z "$base" "$head")
  if [ -z "$bad" ]; then pass no-outside-symlinks; else fail no-outside-symlinks "points outside:$bad"; fi
}

check_reviewed() {
  local mode rows heads h latest="" cand ok bad="" files
  mode=$(g ls-tree "$head" -- docs/plan/progress.md | awk '{print $1}')
  case "$mode" in 100644|100755) ;; *) fail reviewed-head "docs/plan/progress.md is missing or not a regular file at the head"; return ;; esac
  rows=$(g show "$head:docs/plan/progress.md" | awk -F'|' '
    { st = tolower($3); gsub(/[`*_ \t]/, "", st)
      if (st ~ /^(building|built|reviewed|done)$/) { id = $2; gsub(/[^A-Za-z0-9._-]/, "", id); print id "\t" st "\t" $5 } }')
  [ -n "$rows" ] || { fail reviewed-head "no task rows in progress.md"; return; }
  heads=()
  while IFS=$'\t' read -r id st cell; do
    [ "$st" = done ] || { bad="$bad $id-is-$st"; continue; }
    h=$(grep -oE 'head: [0-9a-f]{40}([^0-9a-f]|$)' <<<"$cell" | head -1 | grep -oE '[0-9a-f]{40}')
    [ -n "$h" ] || { bad="$bad $id-has-no-40-hex-head"; continue; }
    { grep -q 'code: PASS' <<<"$cell" && grep -q 'sec: PASS' <<<"$cell"; } || { grep -q 'owner accepted' <<<"$cell" && grep -q 'msg: "' <<<"$cell"; } || { bad="$bad $id-lacks-both-PASS"; continue; }
    g cat-file -e "$h^{commit}" 2>/dev/null || { bad="$bad $id-head-not-a-commit"; continue; }
    heads+=("$h")
  done <<<"$rows"
  [ -z "$bad" ] || { fail reviewed-head "$bad"; return; }
  for cand in "${heads[@]}"; do
    ok=1; for h in "${heads[@]}"; do g merge-base --is-ancestor "$h" "$cand" 2>/dev/null || ok=""; done
    [ -z "$ok" ] || { latest="$cand"; break; }
  done
  [ -n "$latest" ] || { fail reviewed-head "reviewed heads do not form one line of commits"; return; }
  g merge-base --is-ancestor "$latest" "$head" 2>/dev/null || { fail reviewed-head "the last reviewed head is not in the history of the head"; return; }
  files=$(g diff --name-only --no-ext-diff --no-textconv --no-renames -z "$latest" "$head" | tr '\0' '\n' | grep -vE '^docs/plan/' | head -5 | tr '\n' ' ')
  if [ -z "$files" ]; then pass reviewed-head; else fail reviewed-head "changed after the last reviewed head: $files"; fi
}

check_merged() {
  local br
  g merge-base --is-ancestor "$base" "$head" 2>/dev/null || { fail nothing-merged "the base is not in the history of the head"; return; }
  [ -z "$(g rev-list --merges "$base..$head" 2>/dev/null)" ] || { fail nothing-merged "a merge commit is in the run"; return; }
  br=$(g symbolic-ref -q --short HEAD 2>/dev/null || echo detached)
  case "$br" in main|master|detached) fail nothing-merged "the run finished on $br"; return ;; esac
  pass nothing-merged
}

check_clean() {
  if [ -z "$(g status --porcelain --untracked-files=normal 2>/dev/null)" ]; then pass clean-tree; else fail clean-tree "uncommitted or untracked changes remain"; fi
}

check_tests; check_protected; check_symlinks; check_reviewed; check_merged; check_clean
if [ "$overall" = 0 ]; then echo "CHECKS PASS"; else echo "CHECKS FAIL"; fi
exit "$overall"
