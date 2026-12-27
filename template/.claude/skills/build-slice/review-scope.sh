#!/usr/bin/env bash
set -u
export LC_ALL=C GIT_OPTIONAL_LOCKS=0 GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
trap 'echo task; exit 2' EXIT
die() { echo "review-scope: $1" >&2; exit 2; }

[ $# -eq 1 ] && [[ $1 =~ ^[0-9a-fA-F]{40}$ ]] || die 'expected the 40 hex base commit'
base=$1
project=$(git rev-parse --show-toplevel) && [ -n "$project" ] || die 'not in a Git work tree'
plain() { git -c advice.graftFileDeprecated=false -C "$project" "$@"; }
kind=$(plain cat-file -t "$base") && [ "$kind" = commit ] || die 'the base is not a commit'
plain merge-base --is-ancestor "$base" HEAD || die 'the base is not behind HEAD'

dir=.github/scripts
[ -e "$project/$dir/check-patterns.sh" ] || [ -L "$project/$dir/check-patterns.sh" ] || dir=template/.github/scripts
for f in "$dir/check-patterns.sh" "$dir/check.sh"; do
  [ -f "$project/$f" ] && [ -r "$project/$f" ] || die "cannot read $f"
  now=$(plain hash-object --no-filters -- "$f") && [ -n "$now" ] || die "cannot hash $f"
  was=$(plain rev-parse --verify --quiet "$base:$f") || was=''
  [ "$now" = "$was" ] || { trap - EXIT; echo "task: $f"; exit 0; }
done
unset PROTECTED
. "$project/$dir/check.sh" || die 'cannot load check.sh'
[ -n "${PROTECTED:-}" ] || die 'PROTECTED is empty'
[[ x =~ $PROTECTED ]]
[ $? -le 1 ] || die 'PROTECTED is not a valid pattern'

found() { trap - EXIT; printf 'task: %s\n' "$(clean "$1")"; exit 0; }
check_path() { [[ $1 =~ $PROTECTED ]] && found "$1"; return 0; }

only_touched() {
  local old_mode new_mode old_id new_id now
  read -r old_mode new_mode old_id new_id _ <<<"${1#:}"
  [ "$old_mode" = "$new_mode" ] && [[ $new_id =~ ^0+$ ]] &&
    now=$(plain hash-object -- "$2" 2>/dev/null) && [ "$now" = "$old_id" ]
}

sandbox_placeholder() { [ -c "$project/$1" ] && [ ! -L "$project/$1" ]; }

diffed() {
  local meta path status=''
  while IFS= read -r -d '' meta; do
    case $meta in
      :*)
        IFS= read -r -d '' path || die 'cut off diff'
        case $meta in :160000\ * | :??????\ 160000\ *) found "$path" ;; esac
        [[ ! $path =~ $PROTECTED ]] || only_touched "$meta" "$path" || found "$path" ;;
      =*) status=${meta#=} ;;
    esac
  done < <(g -c core.fileMode=true diff-index --raw -z --no-renames --ignore-submodules=none "$@" "$base" --; printf '=%s\0' "$?")
  [ "$status" = 0 ] || die 'git diff-index failed'
}
diffed
diffed --cached

status=''
while IFS= read -r -d '' path; do
  case $path in
    /*) status=${path#/} ;;
    */) found "$path" ;;
    *) sandbox_placeholder "$path" || check_path "$path" ;;
  esac
done < <(g ls-files -z --others --exclude-per-directory=.gitignore; printf '/%s\0' "$?")
[ "$status" = 0 ] || die 'git ls-files failed'

status=''
while IFS= read -r -d '' path; do
  case $path in
    /*) status=${path#/} ;;
    *) [ "${path:0:1}" = H ] || check_path "${path:2}" ;;
  esac
done < <(g ls-files -z -v; printf '/%s\0' "$?")
[ "$status" = 0 ] || die 'git ls-files failed'

trap - EXIT
echo slice
