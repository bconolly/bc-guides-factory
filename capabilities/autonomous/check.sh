#!/usr/bin/env bash
# End-of-run checker for an unattended run (autonomous add-on, task U3). Mac and Linux, bash only.
#
#   check.sh --project DIR --base SHA [--head REF] [--slice ID]      (head defaults to HEAD)
#
# Prints one line per check, PASS or FAIL, then CHECKS PASS or CHECKS FAIL. Exit 0 if all pass, 1 if any fails,
# 2 for a usage error. It reads git objects and the files git reports. It never trusts the agent's own report,
# never runs anything the project's git config or attributes name, and keeps the output to plain characters.
#
#   tests-unchanged       no existing test file deleted or shortened (more lines removed than added), no skip or
#                         ignore marker added, no test marker or assertion line lost overall
#   protected-untouched   no change to .claude, CLAUDE.md, .mcp.json, .gitmodules, the plan or its approval,
#                         .github/workflows, toolchain files or .gitattributes (planned CI changes FAIL too)
#   no-outside-symlinks   no new symlink with an absolute or ".." target, and no new submodule
#   reviewed-head         every task of the slice has one done row, and only docs/plan files changed after the last
#                         reviewed head
#   nothing-merged        a straight line of commits from the base, no replace refs, grafts or shallow file, and a
#                         branch other than main or master
#   clean-tree            nothing left uncommitted (fails closed if the project defines git filter drivers)
set -u
source "$(dirname "$0")/../_lib/git-safe.sh"
shopt -s nocasematch
project=""; base=""; headref="HEAD"; slice=""; argerr=""
while [ $# -gt 0 ]; do
  case "$1" in
    --project|--base|--head|--slice)
      if [ $# -lt 2 ]; then argerr="$1 needs a value"; break; fi
      case "$1" in --project) project="$2" ;; --base) base="$2" ;; --head) headref="$2" ;; --slice) slice="$2" ;; esac
      shift 2 ;;
    *) argerr="unknown argument"; break ;;
  esac
done
usage() { echo "check.sh: $1" >&2; exit 2; }
[ -z "$argerr" ] || usage "$argerr"
[ -d "$project" ] || usage "--project must be a directory"
[ -n "$base" ] || usage "--base is required"
[ -z "$slice" ] || [[ "$slice" =~ ^[A-Za-z0-9._-]+$ ]] || usage "--slice must match [A-Za-z0-9._-]+"
project=$(cd "$project" && pwd -P)
# Every git call ignores the project's own fsmonitor, hooks, external diff, textconv, attributes, replace refs and grafts.
export GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null GIT_ATTR_NOSYSTEM=1
g() { git --no-replace-objects -c core.fsmonitor=false -c core.hooksPath=/dev/null -c diff.external= -c core.attributesFile=/dev/null -c color.ui=never -c advice.graftFileDeprecated=false -C "$project" "$@"; }
gd() { g diff --no-color --text --no-ext-diff --no-textconv --no-renames --full-index "$@"; }
clean() { printf '%s' "$1" | tr -cd 'A-Za-z0-9 ._:,/=-' | cut -c1-200; }
base=$(g rev-parse --verify --quiet "$base^{commit}") || usage "--base is not a commit in the project"
head=$(g rev-parse --verify --quiet "$headref^{commit}") || usage "--head is not a commit in the project"

overall=0
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $(clean "$2")"; overall=1; }

SKIP='#!?\[[[:space:]]*ignore\b|cfg_attr[[:space:]]*\([^)]*ignore|#!?\[[[:space:]]*cfg[[:space:]]*\([[:space:]]*(any[[:space:]]*\([[:space:]]*\)|false\b|not[[:space:]]*\([[:space:]]*test\b)|\bxit\(|\bxdescribe\(|\bit\.todo\(|\bpytest\.skip\(|\bthis\.skip\(\)|@pytest\.mark\.skip|@unittest\.skip|\bt\.skip\('
# Test-framework modifiers, matched case-sensitively so ordinary code like args.skip(1) or Items.skip(2) is not flagged.
SKIPJS='\b(describe|it|test|context|suite)(\.(concurrent|sequential|parallel|serial|describe|each|only|skip))*\.(skip|only|skipIf|runIf|todo|fails)\b'
SHOULD_PANIC='^[[:space:]]*#\[[^]]*should_panic'
TESTMARK='^[[:space:]]*#\[(([A-Za-z_]+::)*([a-z_]*_)?test(_case)?\b|rstest\b)'
MARK='^[[:space:]]*(#\[([A-Za-z_]+::)*test\b|#\[cfg\(test\)\]|(it|test)\()'
ASSERT='\b(assert[A-Za-z_]*!?|expect|assertEquals|assertThat)\('
PROTECTED='(^|/)\.claude/|(^|/)CLAUDE(\.local)?\.md$|(^|/)\.mcp\.json$|(^|/)\.gitmodules$|^docs/plan/(APPROVED|plan\.md)$|^\.github/workflows/|(^|/)rust-toolchain(\.toml)?$|(^|/)\.gitattributes$'

# name-status with NUL separators: "S\0path\0" per file.
changed=()
while IFS= read -r -d '' st && IFS= read -r -d '' path; do changed+=("$st:$path"); done < <(gd --name-status -z "$base" "$head")

# count PATTERN: how many lines on stdin match it (0 if none).
count() { grep -cE -- "$1" || true; }

check_tests() {
  local e st path bad="" add rem body added removed jsadded
  for e in ${changed[@]+"${changed[@]}"}; do
    st=${e%%:*}; path=${e#*:}
    [[ "$path" =~ $TEST_PATH_RE ]] || continue
    case "$st" in
      A) ;;
      D) bad="$bad deleted:$path" ;;
      *) read -r add rem _ < <(gd --numstat "$base" "$head" -- "$path")
         { [[ "$add" =~ ^[0-9]+$ ]] && [[ "$rem" =~ ^[0-9]+$ ]] && [ "$rem" -le "$add" ]; } || bad="$bad shortened:$path" ;;
    esac
  done
  body=$(gd -U0 "$base" "$head" -- . ':(exclude)docs' ':(exclude)*.md')
  added=$(grep -E '^\+[^+]' <<<"$body" | sed 's/^+//'); removed=$(grep -E '^-[^-]' <<<"$body" | sed 's/^-//')
  # Framework modifiers are looked for only in JavaScript and TypeScript files, so Rust like it.skip(1) is not flagged.
  jsadded=$(gd -U0 "$base" "$head" -- '*.js' '*.jsx' '*.ts' '*.tsx' '*.mjs' '*.cjs' '*.mts' '*.cts' '*.vue' '*.svelte' ':(exclude)docs' | grep -E '^\+[^+]' | sed 's/^+//')
  { grep -qiE -- "$SKIP" <<<"$added" || grep -qE -- "$SKIPJS" <<<"$jsadded"; } && bad="$bad skip-marker-added"
  [ "$(count "$MARK" <<<"$removed")" -le "$(count "$MARK" <<<"$added")" ] || bad="$bad test-markers-lost"
  [ "$(count "$ASSERT" <<<"$removed")" -le "$(count "$ASSERT" <<<"$added")" ] || bad="$bad assertions-lost"
  # should_panic may only come with a new test: its net additions may not exceed the net #[test] attributes added (a count, not a pairing).
  [ $(( $(count "$SHOULD_PANIC" <<<"$added") - $(count "$SHOULD_PANIC" <<<"$removed") )) -le $(( $(count "$TESTMARK" <<<"$added") - $(count "$TESTMARK" <<<"$removed") )) ] || bad="$bad should-panic-added"
  if [ -z "$bad" ]; then pass tests-unchanged; else fail tests-unchanged "$bad"; fi
}

check_protected() {
  local e bad=""
  for e in ${changed[@]+"${changed[@]}"}; do [[ "${e#*:}" =~ $PROTECTED ]] && bad="$bad ${e#*:}"; done
  if [ -z "$bad" ]; then pass protected-untouched; else fail protected-untouched "changed:$bad"; fi
}

# New links may not point up or out: an absolute target or any ".." part fails, which also stops chains of links.
check_symlinks() {
  local bad="" meta path target
  while IFS= read -r -d '' meta && IFS= read -r -d '' path; do
    set -- $meta   # :oldmode newmode oldsha newsha status
    case "$2" in
      160000) bad="$bad submodule:$path" ;;
      120000) target=$(g cat-file blob "$4" 2>/dev/null)
              { [[ "$target" == /* ]] || [[ "$target" =~ (^|/)\.\.(/|$) ]]; } && bad="$bad $path" ;;
    esac
  done < <(gd --raw -z "$base" "$head")
  if [ -z "$bad" ]; then pass no-outside-symlinks; else fail no-outside-symlinks "not allowed:$bad"; fi
}

# plan_tasks: the task ids of the slice (or every task) from plan.md at the base, which the run may not change.
plan_tasks() {
  g show "$base:docs/plan/plan.md" 2>/dev/null | awk -F'|' -v s="$slice" '
    tolower($2) ~ /task[ ]*id/ { intab = 1; ic = 2; sc = 3
      for (i = 2; i < NF; i++) { h = tolower($i); gsub(/[ \t`*]/, "", h); if (h == "slice") sc = i }
      next }
    intab && $0 !~ /^[ \t]*\|/ { intab = 0 }
    intab { id = $ic; sl = $sc; gsub(/[ \t`*]/, "", id); gsub(/[ \t`*]/, "", sl)
      if (id != "" && id !~ /^-+$/ && (s == "" || sl == s)) { gsub(/[^A-Za-z0-9._-]/, "", id); print id } }'
}

# progress_rows: "id<TAB>status<TAB>verdicts" for each task row on stdin. Slice rows and headers are skipped.
progress_rows() {
  awk -F'|' '
    /^[ \t]*\|/ { raw = $2; gsub(/^[ \t]+|[ \t]+$/, "", raw); id = $2; st = tolower($3); gsub(/[`*_ \t]/, "", st); gsub(/[`* \t]/, "", id)
      if (id == "" || id ~ /^-+$/ || st == "status" || tolower(raw) ~ /^slice[ ]/) next
      gsub(/[^A-Za-z0-9._-]/, "", id); print id "\t" st "\t" $5 }'
}

check_reviewed() {
  local mode rows baserows heads h latest="" cand ok bad="" files tasks t n
  mode=$(g ls-tree "$head" -- docs/plan/progress.md | awk '{print $1}')
  case "$mode" in 100644|100755) ;; *) fail reviewed-head "docs/plan/progress.md is missing or not a regular file at the head"; return ;; esac
  tasks=$(plan_tasks)
  [ -n "$tasks" ] || { fail reviewed-head "no tasks found in plan.md at the base for this slice"; return; }
  rows=$(g show "$head:docs/plan/progress.md" | progress_rows)
  baserows=$(g show "$base:docs/plan/progress.md" 2>/dev/null | progress_rows)
  heads=()
  while IFS=$'\t' read -r id st cell; do
    [ -n "$id" ] || continue
    case "$st" in done) ;; building|built|reviewing|reviewed) bad="$bad $id-is-$st"; continue ;; *) bad="$bad $id-has-unknown-status"; continue ;; esac
    h=$(grep -oE 'head: [0-9a-f]{40}([^0-9a-f]|$)' <<<"$cell" | head -1 | grep -oE '[0-9a-f]{40}')
    [ -n "$h" ] || { bad="$bad $id-has-no-40-hex-head"; continue; }
    # An owner-accepted row counts only if it was already in progress.md at the base: an unattended run cannot create one.
    { grep -q 'code: PASS' <<<"$cell" && grep -q 'sec: PASS' <<<"$cell"; } || { grep -q 'owner accepted' <<<"$cell" && grep -qxF -- "$id"$'\t'"done"$'\t'"$cell" <<<"$baserows"; } || { bad="$bad $id-lacks-both-PASS"; continue; }
    g cat-file -e "$h^{commit}" 2>/dev/null || { bad="$bad $id-head-not-a-commit"; continue; }
    heads+=("$h")
  done <<<"$rows"
  for t in $tasks; do
    n=$(awk -F'\t' -v t="$t" '$1 == t && $2 == "done"' <<<"$rows" | wc -l)
    [ "$n" -eq 1 ] || bad="$bad $t-has-$n-done-rows"
  done
  [ -z "$bad" ] || { fail reviewed-head "$bad"; return; }
  for cand in "${heads[@]}"; do
    ok=1; for h in "${heads[@]}"; do g merge-base --is-ancestor "$h" "$cand" 2>/dev/null || ok=""; done
    [ -z "$ok" ] || { latest="$cand"; break; }
  done
  [ -n "$latest" ] || { fail reviewed-head "reviewed heads do not form one line of commits"; return; }
  g merge-base --is-ancestor "$latest" "$head" 2>/dev/null || { fail reviewed-head "the last reviewed head is not in the history of the head"; return; }
  files=$(gd --name-only -z "$latest" "$head" | tr '\0' '\n' | grep -vE '^docs/plan/' | head -5 | tr '\n' ' ')
  if [ -z "$files" ]; then pass reviewed-head; else fail reviewed-head "changed after the last reviewed head: $files"; fi
}

check_merged() {
  local br
  [ "$(g rev-parse --is-shallow-repository 2>/dev/null)" != true ] || { fail nothing-merged "the repository is shallow"; return; }
  [ -z "$(g for-each-ref refs/replace 2>/dev/null)" ] || { fail nothing-merged "replace refs exist"; return; }
  g merge-base --is-ancestor "$base" "$head" 2>/dev/null || { fail nothing-merged "the base is not in the history of the head"; return; }
  [ -z "$(g rev-list --merges "$base..$head" 2>/dev/null)" ] || { fail nothing-merged "a merge commit is in the run"; return; }
  br=$(g symbolic-ref -q --short HEAD 2>/dev/null || echo detached)
  case "$br" in main|master|detached) fail nothing-merged "the run finished on $br"; return ;; esac
  pass nothing-merged
}

# git status would run a clean filter the project names, so it is not run when any filter driver is defined.
check_clean() {
  local filt='^filter\..*\.(clean|smudge|process)$' hidden
  if [ -n "$(g config --local --includes --get-regexp "$filt" 2>/dev/null)" ] || [ -n "$(g config --worktree --includes --get-regexp "$filt" 2>/dev/null)" ]; then
    fail clean-tree "the project defines git filter drivers, so status was not run"; return
  fi
  hidden=$(g ls-files -v 2>/dev/null | grep -E '^[a-zS] ' | head -3 | cut -c3- | tr '\n' ' ')
  [ -z "$hidden" ] || { fail clean-tree "files hidden from git status:$hidden"; return; }
  [ -z "$(g ls-files -s 2>/dev/null | grep -E '^160000 ')" ] || { fail clean-tree "a submodule is in the index, so status was not run"; return; }
  if [ -z "$(g status --porcelain --untracked-files=normal --ignore-submodules=all 2>/dev/null)" ]; then pass clean-tree; else fail clean-tree "uncommitted or untracked changes remain"; fi
}

check_tests; check_protected; check_symlinks; check_reviewed; check_merged; check_clean
if [ "$overall" = 0 ]; then echo "CHECKS PASS"; else echo "CHECKS FAIL"; fi
exit "$overall"
