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
source "$(dirname "$0")/../../template/.github/scripts/check.sh"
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
[ -z "$argerr" ] || usage "$argerr"
[ -d "$project" ] || usage "--project must be a directory"
[ -n "$base" ] || usage "--base is required"
[ -z "$slice" ] || [[ "$slice" =~ ^[A-Za-z0-9._-]+$ ]] || usage "--slice must match [A-Za-z0-9._-]+"
init_checks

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

run_pr_checks; check_reviewed; check_merged; check_clean
if [ "$overall" = 0 ]; then echo "CHECKS PASS"; else echo "CHECKS FAIL"; fi
exit "$overall"
