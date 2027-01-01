#!/usr/bin/env bash
set -u -o pipefail
export LC_ALL=C

NO_SETTINGS='git cannot read its settings'
NO_FETCH='main could not be fetched'
NO_COMPARE='git cannot compare this branch with main'
NO_TRIAL='git cannot work out what main changes'
NO_STATUS='git cannot tell whether there are uncommitted files'
OPEN='a merge, rebase, cherry-pick, revert or patch is already open. Finish or abort it first'
NO_LINKS='the link check of docs/plan did not pass. Run it from the project root, and allow no link under docs/plan'
HARNESS=(.claude/hooks/item-dir.sh .claude/skills/plan-approval/check-links.sh .claude/skills/close-feature/merge-main.sh)
NO_ROOT='the project-root check did not pass. Run it from the project root, on a named branch, with git'"'"'s settings free of conflicts. If '"${HARNESS[0]} or ${HARNESS[1]}"' is in conflict or missing, run git checkout HEAD -- on it first'
UNDONE='git did not finish backing out'

refuse() { printf 'REFUSED: %s\n' "$1"; exit 2; }
refuse_terminal() { printf 'REFUSED: %s\nOWNER TERMINAL: this step needs the owner'"'"'s own terminal\n' "$1"; exit 2; }

hooks_off=()
export MERGE_MAIN_OFF=false
quiet_git() {
  git --no-optional-locks --no-replace-objects -c core.hooksPath=/dev/null -c core.fsmonitor=false ${hooks_off[@]+"${hooks_off[@]}"} "$@"
}
mute_config_hooks() {
  local key seen=''
  while IFS= read -r -d '' key; do
    [ "$key" != / ] || { seen=1; break; }
    hooks_off+=("--config-env=${key%.event}.enabled=MERGE_MAIN_OFF")
  done < <(quiet_git config -z --name-only --get-regexp '^hook\..*\.event$' 2>/dev/null; [ $? -gt 1 ] || printf '/\0')
  [ -n "$seen" ]
}
merge_git() {
  quiet_git -c rerere.enabled=false -c rerere.autoUpdate=false -c merge.autoStash=false -c pull.twohead=ort -c submodule.recurse=false "$@"
}
check_links() {
  bash "$1/../plan-approval/check-links.sh" "$2" >/dev/null 2>&1 ||
    refuse "${3-$NO_LINKS}"
}

fetch_origin() {
  quiet_git -c gc.auto=0 -c maintenance.auto=false fetch "$@" </dev/null >/dev/null 2>&1 || refuse_terminal "$NO_FETCH"
}
fetch_main() {
  local shallow args=(-q --no-tags --no-recurse-submodules --no-prune --no-write-fetch-head --refmap=)
  local spec=+refs/heads/main:refs/remotes/origin/main
  export GIT_TERMINAL_PROMPT=0
  if [ -z "${GIT_SSH_COMMAND-}${GIT_SSH-}" ]; then
    quiet_git config --get core.sshCommand >/dev/null 2>&1
    case $? in 0) ;; 1) export GIT_SSH_COMMAND='ssh -o BatchMode=yes' ;; *) refuse "$NO_SETTINGS" ;; esac
  fi
  quiet_git config --get remote.origin.url >/dev/null 2>&1
  case $? in 0) ;; 1) refuse_terminal "$NO_FETCH" ;; *) refuse "$NO_SETTINGS" ;; esac
  shallow=$(quiet_git rev-parse --is-shallow-repository 2>/dev/null) || refuse 'git cannot tell how much history is here'
  [ "$shallow" = false ] || fetch_origin "${args[@]}" --unshallow origin "$spec" '+refs/heads/*:refs/remotes/origin/*' '^refs/heads/HEAD'
  fetch_origin "${args[@]}" origin "$spec"
  shallow=$(quiet_git rev-parse --is-shallow-repository 2>/dev/null) && [ "$shallow" = false ] ||
    refuse_terminal 'the history is still partial, so main cannot be merged safely'
  main_id=$(quiet_git rev-parse -q --verify 'refs/remotes/origin/main^{commit}' 2>/dev/null) ||
    refuse_terminal "$NO_FETCH"
}

listed() {
  local name at=$top/$2 found=1 seen=''
  while IFS= read -r -d '' name; do
    [ "$name" != / ] || { seen=1; break; }
    [ "$1" = -c ] || name=${name:0:${#2}}
    { [ "$name" = "$2" ] || { [ ! -L "$at" ] && [ "$top/$name" -ef "$at" ]; }; } && found=0
  done < <(quiet_git -C "$top" ls-files -z "$1" -- ":(icase,literal)$2" 2>/dev/null && printf '/\0')
  [ -n "$seen" ] || refuse 'git cannot list the ignored files'
  return "$found"
}
in_the_way() {
  local repos
  [[ -d $top/$1 && ! -L $top/$1 ]] || { ! listed -c "$1"; return; }
  repos=$(find "$top/$1" -name .git -print 2>/dev/null) || refuse 'git cannot list the ignored files'
  [ -n "$repos" ] || listed -o "$1"
}
overwrites() {
  local rest=$1 at=$top
  while :; do
    at+=/${rest%%/*}
    [ -e "$at" ] || [ -L "$at" ] || return 1
    [[ $rest == */* && -d $at && ! -L $at ]] || break
    rest=${rest#*/}
  done
  in_the_way "${at#"${top%/}"/}"
}
writable() {
  local at=$top/$1
  [ ! -f "$at" ] || [ -L "$at" ] || [ -w "$at" ] || return 1
  while at=${at%/*}; [ ! -d "$at" ]; do :; done
  [ -w "$at" ]
}

check_flags() {
  local entry name seen=''
  while IFS= read -r -d '' entry; do
    [ "$entry" != / ] || { seen=1; break; }
    name=${entry:2}
    case ${entry:0:1} in [a-z]) ;; S) [ -e "$top/$name" ] || [ -L "$top/$name" ] || continue ;; *) continue ;; esac
    quiet_git -C "$top" diff-tree -r --quiet HEAD "$1" -- ":(literal)$name" >/dev/null 2>&1
    case $? in
      0) ;;
      1) refuse 'a file that main changes is marked assume-unchanged or skip-worktree here, so local edits to it cannot be seen. Clear the mark first' ;;
      *) refuse "$NO_TRIAL" ;;
    esac
  done < <(quiet_git -C "$top" ls-files -v -z 2>/dev/null && printf '/\0')
  [ -n "$seen" ] || refuse "$NO_TRIAL"
}

check_paths() {
  local tree status path seen='' ignored='' locked='' marker
  marker=$(quiet_git rev-parse --show-prefix 2>/dev/null)docs/plan/APPROVED || refuse "$NO_TRIAL"
  [[ ! -e $top/$marker && ! -L $top/$marker ]] || listed -c "$marker" ||
    refuse 'docs/plan/APPROVED is here but git does not track it. Move it first'
  tree=$(merge_git merge-tree --write-tree --no-messages HEAD "$main_id" 2>/dev/null)
  case $? in
    0) ;;
    1) [[ $tree == *$'\n'* ]] ||
      refuse_terminal 'main and this branch clash in a way that leaves no file to resolve, such as a split folder rename' ;;
    *) refuse "$NO_TRIAL" ;;
  esac
  tree=${tree%%$'\n'*}
  check_flags "$tree"
  writable "$marker" || locked=1
  while IFS= read -r -d '' status && IFS= read -r -d '' path; do
    [ "$status" != end ] || { seen=1; break; }
    [ "$status" != A ] || ! overwrites "$path" || ignored=1
    writable "$path" || locked=1
  done < <(quiet_git diff-tree -r -z --no-renames --name-status HEAD "$tree" 2>/dev/null && printf 'end\0\0')
  [ -n "$seen" ] || refuse "$NO_TRIAL"
  [ -z "$ignored" ] || refuse 'main adds a file where an ignored file is here. Git would overwrite it. Move it first'
  [ -z "$locked" ] || refuse_terminal 'a file or folder that main changes cannot be written'
}

marker_gone() { [[ ! -e docs/plan/APPROVED && ! -L docs/plan/APPROVED ]]; }
drop_marker() { quiet_git rm -q -f --ignore-unmatch -- docs/plan/APPROVED >/dev/null 2>&1; }
delete_marker() { item_first_link . docs docs/plan || rm -f -- docs/plan/APPROVED 2>/dev/null; }
failed() {
  local open='No merge is open' marker='is not there'
  [ ! -e "$gitdir/MERGE_HEAD" ] || open='A merge is open'
  marker_gone || marker='is still there'
  printf 'FAILED: %s. %s. docs/plan/APPROVED %s\n' "$1" "$open" "$marker"
  exit 4
}
half_done() {
  [ ! -e "$gitdir/MERGE_HEAD" ] || if mute_config_hooks; then drop_marker; else delete_marker; fi
  failed 'git did not finish the merge'
}
harness_broken() {
  local file left found=''
  for file in "${HARNESS[@]}"; do
    left=$(quiet_git ls-files -u -- "$file" 2>/dev/null) || return 1
    [[ -z $left && -f $file ]] || found+=" $file"
  done
  printf '%s' "$found"
}
unmerged_count() {
  local n
  n=$(quiet_git diff --no-relative --name-only --diff-filter=U -z 2>/dev/null | tr -cd '\0' | wc -c) || return 1
  echo $((n))
}

find_repo() {
  gitdir=$(quiet_git rev-parse --absolute-git-dir 2>/dev/null) || refuse 'this folder is not in a git repository'
  top=$(quiet_git rev-parse --show-toplevel 2>/dev/null) && [[ $(pwd -P)/ == "${top%/}"/* ]] ||
    refuse 'git reads another folder than this project. Check the core.worktree setting'
  mute_config_hooks || refuse "$NO_SETTINGS"
}
no_ref() {
  quiet_git rev-parse -q --verify "$1" >/dev/null 2>&1
  case $? in 1) ;; 0) refuse "$2" ;; *) refuse 'git cannot tell whether a merge or a pick is open' ;; esac
}
no_other_op() {
  local name
  for name in rebase-merge rebase-apply sequencer; do
    [ ! -e "$gitdir/$name" ] || refuse "$OPEN"
  done
  for name in CHERRY_PICK_HEAD REVERT_HEAD; do
    no_ref "$name" "$OPEN"
  done
}
changes() {
  quiet_git status --porcelain --ignore-submodules=none "$@" -- ':/' ':(exclude,glob)docs/plan/.progress-seen*' 2>/dev/null
}

lost_on_abort() {
  local path seen=''
  while IFS= read -r -d '' path; do
    [ "$path" != / ] || { seen=1; break; }
    ! overwrites "$path" || refuse 'a file that git does not track stands where backing out would put one back. Move it first'
  done < <(quiet_git diff-index --cached -z --no-renames --name-only --diff-filter=DU HEAD 2>/dev/null && printf '/\0')
  [ -n "$seen" ] || refuse 'git cannot list what backing out would restore'
}

back_out() {
  local gitdir top head merged before after left
  find_repo
  [ -e "$gitdir/MERGE_HEAD" ] || refuse 'no merge is open'
  no_other_op
  merged=$(cat "$gitdir/MERGE_HEAD" 2>/dev/null) && [[ $merged =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]] &&
    [ "$(quiet_git cat-file -t "$merged" 2>/dev/null)" = commit ] ||
    refuse 'the open merge cannot be read as a merge of one commit'
  quiet_git merge-base --is-ancestor "$merged" refs/remotes/origin/main 2>/dev/null ||
    refuse "the open merge is not of origin's main as last fetched, or git cannot tell"
  no_ref MERGE_AUTOSTASH 'the open merge holds stashed work (autostash), so this script did not make it and will not abort it'
  head=$(quiet_git rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null) || refuse 'this branch has no commit'
  lost_on_abort
  before=$(changes --untracked-files=all) || refuse "$NO_STATUS"
  if ! merge_git merge --abort >/dev/null 2>&1; then
    [ -e "$gitdir/MERGE_HEAD" ] && after=$(changes --untracked-files=all) && [ "$after" = "$before" ] &&
      failed 'git would not back out and changed nothing. Backing out deletes staged work, newly staged files too, so copy anything worth keeping first. If a file was edited after it was staged, stage it and try again'
    failed "$UNDONE"
  fi
  mute_config_hooks && left=$(quiet_git ls-files -- docs/plan/APPROVED 2>/dev/null) || failed "$UNDONE"
  [ -z "$left" ] || ! marker_gone || quiet_git checkout -q HEAD -- docs/plan/APPROVED >/dev/null 2>&1
  if marker_gone; then [ -z "$left" ]; else [ -n "$left" ]; fi || failed "$UNDONE"
  [ ! -e "$gitdir/MERGE_HEAD" ] && [ "$(quiet_git rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null)" = "$head" ] &&
    after=$(changes --untracked-files=no) || failed "$UNDONE"
  [ -z "$after" ] || failed 'the merge is backed out, but some files still differ from before it'
  printf 'BACKED OUT: this branch is at %s again, with docs/plan/APPROVED as committed on this branch\n' "$head"
  exit 0
}

open_merge() {
  local head=$1 merged count left broken
  merge_git merge --no-ff --no-commit --no-log --no-squash --no-autostash \
    -m "Merge origin/main $main_id into $branch" "$main_id" >/dev/null 2>&1
  merged=$?
  mute_config_hooks || half_done
  [ "$merged" -le 1 ] && [ "$(cat "$gitdir/MERGE_HEAD" 2>/dev/null)" = "$main_id" ] || half_done
  count=$(unmerged_count) || half_done
  [ "$merged" = 0 ] || [ "$count" -gt 0 ] || half_done
  drop_marker || half_done
  left=$(quiet_git ls-files -- docs/plan/APPROVED 2>/dev/null) && [ -z "$left" ] && marker_gone || half_done
  count=$(unmerged_count) && broken=$(harness_broken) || half_done
  printf 'MERGE: main %s is open in this branch, not committed. Conflicts: %s\n' "$main_id" "$count"
  printf 'MERGE: this branch was at %s before it\n' "$head"
  printf 'MERGE: docs/plan/APPROVED is removed. Code edits still need a live item and its own approval\n'
  [ -z "$broken" ] || printf 'MERGE: a harness script is in conflict or missing. Before backing out, run git checkout HEAD -- on:%s\n' "$broken"
  exit $((count > 0))
}

merge_main() {
  local here=${0%/*} vars var gitdir top branch id changed head main_id usage
  local needed=(item_resolve item_named item_branch_of item_branch_valid item_id_valid item_first_link item_no_link_below)

  { [ $# = 0 ] || { [ $# = 1 ] && [ "$1" = --back-out ]; }; } || refuse 'the only argument this script takes is --back-out'
  unset GIT_NAMESPACE GIT_CURL_VERBOSE "${!GIT_TRACE@}"
  export GIT_TRACE2=0 GIT_TRACE2_EVENT=0 GIT_TRACE2_PERF=0
  vars=$(git rev-parse --local-env-vars 2>/dev/null) || refuse 'git cannot be run'
  for var in $vars GIT_{LITERAL,GLOB,NOGLOB,ICASE}_PATHSPECS; do
    case $var in GIT_CONFIG_COUNT|GIT_CONFIG_PARAMETERS) ;; *) unset "$var" ;; esac
  done
  [ $# = 0 ] || { check_links "$here" --branch "$NO_ROOT"; back_out; }
  local unloaded='cannot load hooks/item-dir.sh'
  unset -f "${needed[@]}"
  unset item_named_count
  . "$here/../../hooks/item-dir.sh" 2>/dev/null && declare -F "${needed[@]}" >/dev/null || refuse "$unloaded"
  check_links "$here" --root

  find_repo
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

  [ ! -e "$gitdir/MERGE_HEAD" ] || refuse "$OPEN"
  no_other_op
  changed=$(changes --untracked-files=all) || refuse "$NO_STATUS"
  [ -z "$changed" ] || refuse 'there are uncommitted or untracked files. Commit or move them first'
  quiet_git config --get "branch.$branch.mergeOptions" >/dev/null 2>&1
  case $? in
    1) ;;
    0) refuse 'this branch has a mergeOptions setting, which can change how the merge is done. Remove it first' ;;
    *) refuse "$NO_SETTINGS" ;;
  esac

  head=$(quiet_git rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null) || refuse 'this branch has no commit'
  usage=$(quiet_git merge-tree -h 2>&1)
  [[ $usage == *--write-tree* ]] || refuse 'git 2.38 or later is needed'
  fetch_main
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
