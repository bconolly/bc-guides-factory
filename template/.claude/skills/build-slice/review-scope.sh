#!/usr/bin/env bash
set -u
export LC_ALL=C GIT_OPTIONAL_LOCKS=0 GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null GIT_ATTR_NOSYSTEM=1
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
trap 'echo task; exit 2' EXIT
die() { echo "review-scope: $1" >&2; exit 2; }

plain() { git -c advice.graftFileDeprecated=false -C "$project" "$@"; }
same_as_base() {
  local now was
  now=$(plain hash-object --no-filters -- "$1") && was=$(plain rev-parse --verify --quiet "$base:$1") && [ "$now" = "$was" ]
}

found() { trap - EXIT; printf 'task: %s\n' "$(clean "$1")"; exit 0; }
is_protected() { changed=("M:$1"); overall=0; check_protected >/dev/null; [ "$overall" != 0 ]; }
check_path() { ! is_protected "$1" || found "$1"; }
linked() {
  local at=$1 link
  [ "${#links[@]}" -gt 0 ] || return 1
  while :; do
    for link in "${links[@]}"; do ! { [ "$project/$at" -ef "$project/$link" ] && alias_protected "$link" "${1:${#at}}"; } || return 0; done
    [[ $at == */* ]] || return 1
    at=${at%/*}
  done
}
sandbox_placeholder() { [ -c "$project/$1" ] && [ ! -L "$project/$1" ]; }

tracked() {
  local entry path tag status=''
  while IFS= read -r -d '' entry; do
    case $entry in
      /*) status=${entry#/} ;;
      *)
        path=${entry#*$'\t'} tag=${entry:0:1}
        case ${entry:2:6} in
          120000 | 160000) [ "$tag" = H ] || found "$path" ;;
          *) [ "$tag" = H ] || check_path "$path" ;;
        esac
        if [ "${entry:2:6}" = 120000 ] && protected_link "$path"; then
          [ -e "$project/$path" ] || found "$path"
          links+=("$path")
        fi ;;
    esac
  done < <(g ls-files -z -v --stage; printf '/%s\0' "$?")
  [ "$status" = 0 ] || die 'git ls-files failed'
}

diffed() {
  local meta path status=''
  while IFS= read -r -d '' meta; do
    case $meta in
      :*)
        IFS= read -r -d '' path || die 'cut off diff'
        case $meta in :1[26]0000\ * | :??????\ 1[26]0000\ *) found "$path" ;; esac
        check_path "$path"
        ! linked "$path" || found "$path" ;;
      =*) status=${meta#=} ;;
    esac
  done < <(g -c core.fileMode=true -c core.trustctime=true -c core.checkStat=default diff-index --raw -z --no-renames --ignore-submodules=none "$@" "$base" --; printf '=%s\0' "$?")
  [ "$status" = 0 ] || die 'git diff-index failed'
}

untracked() {
  local path status=''
  while IFS= read -r -d '' path; do
    case $path in
      /*) status=${path#/} ;;
      *)
        ! sandbox_placeholder "$path" || continue
        if [[ $path == */ ]] || [ -L "$project/$path" ] || is_protected "$path" || linked "$path"; then candidates+=("$path"); fi ;;
    esac
  done < <(g ls-files -z --others; printf '/%s\0' "$?")
  [ "$status" = 0 ] || die 'git ls-files failed'
}

hidden_by_base() {
  local source line rule path last='' count=0 status=''
  [ "${#candidates[@]}" -gt 0 ] || return 0
  while IFS= read -r -d '' source; do
    case $source in =*) status=${source#=}; continue ;; esac
    IFS= read -r -d '' line && IFS= read -r -d '' rule && IFS= read -r -d '' path || die 'cut off ignore list'
    count=$((count + 1))
    [[ ($source == .gitignore || $source == */.gitignore) && $rule != '!'* ]] || found "$path"
    [ "$source" = "$last" ] || same_as_base "$source" || found "$path"
    last=$source
  done < <(printf '%s\0' "${candidates[@]}" | g check-ignore -z -v -n --no-index --stdin; printf '=%s\0' "$?")
  [ "$status" = 0 ] && [ "$count" = "${#candidates[@]}" ] || die 'git check-ignore failed'
}

trusted() {
  local f
  for f in "$1/check-patterns.sh" "$1/check.sh"; do
    [ -f "$project/$f" ] && [ -r "$project/$f" ] || die "cannot read $f"
    same_as_base "$f" || { trap - EXIT; echo "task: $f"; exit 0; }
  done
}

main() {
  [ $# -eq 1 ] && [[ $1 =~ ^[0-9a-fA-F]{40}$ ]] || die 'expected the 40 hex base commit'
  base=$1
  git config --get core.worktree >/dev/null
  [ $? = 1 ] || die 'core.worktree is set, or the Git config cannot be read'
  project=$(git rev-parse --show-toplevel) && [ -n "$project" ] || die 'not in a Git work tree'
  prefix=$(git rev-parse --show-prefix) || die 'cannot tell which folder this is'
  kind=$(plain cat-file -t "$base") && [ "$kind" = commit ] || die 'the base is not a commit'
  plain merge-base --is-ancestor "$base" HEAD || die 'the base is not behind HEAD'

  dir=.github/scripts
  [ -e "$project/$dir/check-patterns.sh" ] || [ -L "$project/$dir/check-patterns.sh" ] || dir=template/.github/scripts
  trusted "$dir"
  if [ "$dir" = .github/scripts ] && grep -qxF -- 'exec bash "$(dirname "$0")/../../template/.github/scripts/check.sh" "$@"' "$project/$dir/check.sh"; then
    dir=template/.github/scripts
    trusted "$dir"
  fi
  unset PROTECTED
  [ "$(. "$project/$dir/check.sh" >/dev/null 2>&1; echo loaded)" = loaded ] || die 'cannot load check.sh'
  . "$project/$dir/check.sh" || die 'cannot load check.sh'
  declare -F g clean check_protected protected_link follow_links alias_protected >/dev/null || die 'check.sh lacks a function this needs'
  [ -n "${PROTECTED:-}" ] || die 'PROTECTED is empty'
  [[ x =~ $PROTECTED ]]
  [ $? -le 1 ] || die 'PROTECTED is not a valid pattern'

  head=HEAD
  follow_links
  [ -z "$links_cut" ] || die 'cannot follow the links'
  links=() candidates=()
  tracked
  diffed
  diffed --cached
  untracked
  hidden_by_base
  trap - EXIT
  echo slice
}

main "$@" </dev/null
