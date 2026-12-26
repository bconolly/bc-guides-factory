#!/usr/bin/env bash
set -u -o pipefail
export LC_ALL=C

refuse() { printf 'REFUSED: %s\n' "$1"; exit 2; }
unbuilt() { printf 'FAILED: %s is not built yet. Nothing was changed\n' "$1"; exit 4; }

quiet_git() { git --no-optional-locks -c core.hooksPath=/dev/null -c core.fsmonitor=false "$@"; }
check_links() {
  bash "$1/../plan-approval/check-links.sh" "$2" >/dev/null 2>&1 ||
    refuse 'the link check of docs/plan did not pass. Run it from the project root, and allow no link under docs/plan'
}

merge_main() {
  local here=${0%/*} vars var gitdir top branch id name changed
  local needed=(item_resolve item_named item_branch_of item_branch_valid item_id_valid item_first_link item_no_link_below)

  { [ $# = 0 ] || { [ $# = 1 ] && [ "$1" = --back-out ]; }; } || refuse 'the only argument this script takes is --back-out'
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
    *) refuse 'git cannot read its settings' ;;
  esac

  unbuilt 'the fetch and merge step'
}

merge_main "$@"
