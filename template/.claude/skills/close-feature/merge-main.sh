#!/usr/bin/env bash
set -u -o pipefail
export LC_ALL=C

NO_SETTINGS='git cannot read its settings'
NO_FETCH='main could not be fetched'
NO_COMPARE='git cannot compare this branch with main'

refuse() { printf 'REFUSED: %s\n' "$1"; exit 2; }
refuse_terminal() { printf 'REFUSED: %s\nOWNER TERMINAL: this step needs the owner'"'"'s own terminal\n' "$1"; exit 2; }
unbuilt() { printf 'FAILED: %s is not built yet. Nothing was changed\n' "$1"; exit 4; }

quiet_git() { git --no-optional-locks -c core.hooksPath=/dev/null -c core.fsmonitor=false "$@"; }
merge_git() {
  quiet_git -c rerere.enabled=false -c rerere.autoUpdate=false -c merge.autoStash=false -c pull.twohead=ort -c submodule.recurse=false "$@"
}
check_links() {
  bash "$1/../plan-approval/check-links.sh" "$2" >/dev/null 2>&1 ||
    refuse 'the link check of docs/plan did not pass. Run it from the project root, and allow no link under docs/plan'
}

fetch_main() {
  local shallow args=(-q --no-tags --no-recurse-submodules --no-prune --no-write-fetch-head --refmap=)
  local specs=(+refs/heads/main:refs/remotes/origin/main)
  export GIT_TERMINAL_PROMPT=0
  if [ -z "${GIT_SSH_COMMAND-}${GIT_SSH-}" ]; then
    quiet_git config --get core.sshCommand >/dev/null 2>&1
    case $? in 0) ;; 1) export GIT_SSH_COMMAND='ssh -o BatchMode=yes' ;; *) refuse "$NO_SETTINGS" ;; esac
  fi
  shallow=$(quiet_git rev-parse --is-shallow-repository 2>/dev/null) || refuse 'git cannot tell how much history is here'
  if [ "$shallow" != false ]; then
    args+=(--unshallow)
    specs+=('+refs/heads/*:refs/remotes/origin/*')
  fi
  quiet_git -c gc.auto=0 -c maintenance.auto=false fetch "${args[@]}" origin "${specs[@]}" </dev/null >/dev/null 2>&1 ||
    refuse_terminal "$NO_FETCH"
  shallow=$(quiet_git rev-parse --is-shallow-repository 2>/dev/null) && [ "$shallow" = false ] ||
    refuse_terminal 'the history is still partial, so main cannot be merged safely'
  main_id=$(quiet_git rev-parse -q --verify 'refs/remotes/origin/main^{commit}' 2>/dev/null) ||
    refuse_terminal "$NO_FETCH"
}

untracked_at() {
  local out
  out=$(quiet_git -C "$top" ls-files -o -- ":(literal)$1" 2>/dev/null) || refuse 'git cannot list the ignored files'
  [ -n "$out" ]
}
overwrites() {
  local rest=$1 at=$top
  while :; do
    at+=/${rest%%/*}
    [ -e "$at" ] || [ -L "$at" ] || return 1
    [[ $rest == */* && -d $at && ! -L $at ]] || break
    rest=${rest#*/}
  done
  untracked_at "${at#"${top%/}"/}"
}
writable() {
  local at=$top/$1
  [ ! -f "$at" ] || [ -L "$at" ] || [ -w "$at" ] || return 1
  while at=${at%/*}; [ ! -d "$at" ]; do :; done
  [ -w "$at" ]
}

check_paths() {
  local tree status path seen='' ignored='' locked='' unknown='git cannot work out what main changes' marker
  tree=$(merge_git merge-tree --write-tree --no-messages HEAD "$main_id" 2>/dev/null)
  case $? in 0|1) tree=${tree%%$'\n'*} ;; *) refuse "$unknown" ;; esac
  marker=$(quiet_git rev-parse --show-prefix 2>/dev/null)docs/plan/APPROVED || refuse "$unknown"
  writable "$marker" || locked=1
  while IFS= read -r -d '' status && IFS= read -r -d '' path; do
    [ "$status" != end ] || { seen=1; break; }
    [ "$status" != A ] || ! overwrites "$path" || ignored=1
    writable "$path" || locked=1
  done < <(quiet_git diff-tree -r -z --no-renames --name-status HEAD "$tree" 2>/dev/null && printf 'end\0\0')
  [ -n "$seen" ] || refuse "$unknown"
  [ -z "$ignored" ] || refuse 'main adds a file where an ignored file is here. Git would overwrite it. Move it first'
  [ -z "$locked" ] || refuse_terminal 'a file or folder that main changes cannot be written'
}

marker_gone() { [ ! -e docs/plan/APPROVED ] && [ ! -L docs/plan/APPROVED ]; }
half_done() {
  local open='No merge is open' marker='is not there'
  [ ! -e "$gitdir/MERGE_HEAD" ] || open='A merge is open'
  marker_gone || marker='is still there'
  printf 'FAILED: git did not finish the merge. %s. docs/plan/APPROVED %s\n' "$open" "$marker"
  exit 4
}
unmerged_count() {
  local n
  n=$(quiet_git diff --name-only --diff-filter=U -z 2>/dev/null | tr -cd '\0' | wc -c) || return 1
  echo $((n))
}

open_merge() {
  local head=$1 merged count left
  merge_git merge --no-ff --no-commit --no-log --no-squash --no-autostash \
    -m "Merge origin/main $main_id into $branch" "$main_id" >/dev/null 2>&1
  merged=$?
  [ "$merged" -le 1 ] && [ "$(cat "$gitdir/MERGE_HEAD" 2>/dev/null)" = "$main_id" ] || half_done
  count=$(unmerged_count) || half_done
  [ "$merged" = 0 ] || [ "$count" -gt 0 ] || half_done
  quiet_git rm -q -f --ignore-unmatch -- docs/plan/APPROVED >/dev/null 2>&1 || half_done
  left=$(quiet_git ls-files -- docs/plan/APPROVED 2>/dev/null) && [ -z "$left" ] && marker_gone || half_done
  count=$(unmerged_count) || half_done
  printf 'MERGE: main %s is open in this branch, not committed. Conflicts: %s\n' "$main_id" "$count"
  printf 'MERGE: this branch was at %s before it\n' "$head"
  printf 'MERGE: docs/plan/APPROVED is removed, so code edits stay refused until the owner approves\n'
  exit $((count > 0))
}

merge_main() {
  local here=${0%/*} vars var gitdir top branch id name changed head main_id
  local needed=(item_resolve item_named item_branch_of item_branch_valid item_id_valid item_first_link item_no_link_below)

  { [ $# = 0 ] || { [ $# = 1 ] && [ "$1" = --back-out ]; }; } || refuse 'the only argument this script takes is --back-out'
  unset GIT_NAMESPACE GIT_CURL_VERBOSE "${!GIT_TRACE@}"
  export GIT_TRACE2=0 GIT_TRACE2_EVENT=0 GIT_TRACE2_PERF=0
  vars=$(git rev-parse --local-env-vars 2>/dev/null) || refuse 'git cannot be run'
  for var in $vars GIT_{LITERAL,GLOB,NOGLOB,ICASE}_PATHSPECS; do
    case $var in GIT_CONFIG_COUNT|GIT_CONFIG_PARAMETERS) ;; *) unset "$var" ;; esac
  done
  local unloaded='cannot load hooks/item-dir.sh'
  unset -f "${needed[@]}"
  unset item_named_count
  . "$here/../../hooks/item-dir.sh" 2>/dev/null && declare -F "${needed[@]}" >/dev/null || refuse "$unloaded"
  check_links "$here" --root
  [ $# = 0 ] || unbuilt 'backing out'

  gitdir=$(quiet_git rev-parse --absolute-git-dir 2>/dev/null) || refuse 'this folder is not in a git repository'
  top=$(quiet_git rev-parse --show-toplevel 2>/dev/null) && [[ $(pwd -P)/ == "${top%/}"/* ]] ||
    refuse 'git reads another folder than this project. Check the core.worktree setting'
  item_branch_of .
  branch=$item_branch
  [ -n "$branch" ] || refuse 'no branch is checked out, or git cannot read it'
  case $branch in main|master) refuse "this branch is main or master. Run it on the item's own branch" ;; esac

  check_links "$here" --archive

  item_resolve .
  [ -n "${item_named_count+set}" ] || refuse "$unloaded"
  [ -z "$item_link" ] || refuse "a link is in the way of this branch's item under docs/plan/items"
  [ "$item_named_count" -lt 2 ] || refuse 'more than one live item names this branch'
  case $item_state in
    item) id=$item_id ;;
    none) item_named docs/plan/archive; id=$item_named_id ;;
    *) refuse 'there is no docs/plan/items folder, so this branch has no item' ;;
  esac
  [ -n "$id" ] || refuse 'this branch has no single item, live or archived'

  local open='a merge, rebase, cherry-pick, revert or patch is already open. Finish or abort it first'
  for name in MERGE_HEAD rebase-merge rebase-apply sequencer; do
    [ ! -e "$gitdir/$name" ] || refuse "$open"
  done
  for name in CHERRY_PICK_HEAD REVERT_HEAD; do
    quiet_git rev-parse -q --verify "$name" >/dev/null 2>&1
    case $? in 1) ;; 0) refuse "$open" ;; *) refuse 'git cannot tell whether a merge or a pick is open' ;; esac
  done
  changed=$(quiet_git status --porcelain --untracked-files=all --ignore-submodules=none -- \
    ':/' ':(exclude,glob)docs/plan/.progress-seen*' 2>/dev/null) || refuse 'git cannot tell whether there are uncommitted files'
  [ -z "$changed" ] || refuse 'there are uncommitted or untracked files. Commit or move them first'
  quiet_git config --get "branch.$branch.mergeOptions" >/dev/null 2>&1
  case $? in
    1) ;;
    0) refuse 'this branch has a mergeOptions setting, which can change how the merge is done. Remove it first' ;;
    *) refuse "$NO_SETTINGS" ;;
  esac

  fetch_main
  head=$(quiet_git rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null) || refuse 'this branch has no commit'
  quiet_git merge-base --is-ancestor "$main_id" "$head" 2>/dev/null
  case $? in
    0) printf 'MERGE: this branch already holds main %s\n' "$main_id"; exit 3 ;;
    1) ;;
    *) refuse "$NO_COMPARE" ;;
  esac
  quiet_git merge-base "$head" "$main_id" >/dev/null 2>&1
  case $? in 0) ;; 1) refuse 'this branch and main share no history' ;; *) refuse "$NO_COMPARE" ;; esac
  check_paths
  open_merge "$head"
}

merge_main "$@"
