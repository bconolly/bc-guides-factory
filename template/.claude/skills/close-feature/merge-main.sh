#!/usr/bin/env bash
set -u -o pipefail
export LC_ALL=C

refuse() { printf 'REFUSED: %s\n' "$1"; exit 2; }
unbuilt() { printf 'FAILED: %s is not built yet. Nothing was changed\n' "$1"; exit 4; }

quiet_git() { git --no-optional-locks -c core.hooksPath=/dev/null -c core.fsmonitor=false "$@"; }

merge_main() {
  local here=${0%/*} vars var gitdir ref branch mode id name changed
  local needed=(item_resolve item_named item_branch_of item_branch_valid item_id_valid item_first_link item_no_link_below)

  { [ $# = 0 ] || { [ $# = 1 ] && [ "$1" = --back-out ]; }; } || refuse 'the only argument this script takes is --back-out'
  [ . -ef "$here/../../.." ] || refuse 'run it from the project root'
  vars=$(git rev-parse --local-env-vars 2>/dev/null) || refuse 'git cannot be run'
  for var in $vars; do
    case $var in GIT_CONFIG_COUNT|GIT_CONFIG_PARAMETERS) ;; *) unset "$var" ;; esac
  done
  unset -f "${needed[@]}"
  . "$here/../../hooks/item-dir.sh" 2>/dev/null && declare -F "${needed[@]}" >/dev/null || refuse 'cannot load hooks/item-dir.sh'
  [ $# = 0 ] || unbuilt 'backing out'

  gitdir=$(quiet_git rev-parse --absolute-git-dir 2>/dev/null) || refuse 'this folder is not in a git repository'
  ref=$(quiet_git symbolic-ref -q HEAD 2>/dev/null)
  case $? in 0) ;; 1) refuse 'no branch is checked out' ;; *) refuse 'git cannot read the branch of this folder' ;; esac
  [[ $ref == refs/heads/* ]] || refuse 'no branch is checked out'
  branch=${ref#refs/heads/}
  case $branch in main|master) refuse "this branch is main or master. Run it on the item's own branch" ;; esac

  for mode in --root --archive; do
    bash "$here/../plan-approval/check-links.sh" "$mode" >/dev/null 2>&1 ||
      refuse 'a link is in the way under docs/plan, or the link check could not run'
  done

  item_resolve .
  case $item_state in
    item) id=$item_id ;;
    none) item_named docs/plan/archive; id=$item_named_id ;;
    *) refuse 'there is no docs/plan/items folder, so this branch has no item' ;;
  esac
  [ -n "$id" ] || refuse 'this branch has no single item, live or archived'

  for name in MERGE_HEAD rebase-merge rebase-apply CHERRY_PICK_HEAD REVERT_HEAD sequencer; do
    [ ! -e "$gitdir/$name" ] || refuse 'a merge, rebase, cherry-pick, revert or patch is already open. Finish or abort it first'
  done
  changed=$(quiet_git status --porcelain --untracked-files=all --ignore-submodules=none -- \
    ':/' ':(exclude,glob)docs/plan/.progress-seen*' 2>/dev/null) || refuse 'git cannot tell whether there are uncommitted files'
  [ -z "$changed" ] || refuse 'there are uncommitted or untracked files. Commit or move them first'
  quiet_git config --get "branch.$branch.mergeOptions" >/dev/null 2>&1
  case $? in
    1) ;;
    0) refuse 'this branch has a mergeOptions setting, which can change how the merge is done. Remove it first' ;;
    *) refuse 'git cannot read its settings' ;;
  esac

  unbuilt 'the fetch and merge step'
}

merge_main "$@"
