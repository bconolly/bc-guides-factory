#!/usr/bin/env bash
export LC_ALL=C
refuse() { printf 'check-links: %s\n' "$1" >&2; exit 1; }
needed=(item_id_valid item_first_link item_branch_of item_branch_valid item_no_link_below item_shared_hash)
unset -f "${needed[@]}"
helper="$(dirname "$0")/../../hooks/item-dir.sh"
exec 3>&2; trap "refuse 'cannot load hooks/item-dir.sh' 2>&3; exit 1" EXIT
[ -r "$helper" ] && . "$helper" 2>/dev/null && declare -F "${needed[@]}" >/dev/null || exit 1
trap - EXIT; exec 3>&-
[ . -ef "$(dirname "$0")/../../.." ] || refuse 'run it from the project root'
usage='expected an item id, --item <id>, --root, --archive, --branch or --shared-hash'
case $#:${1-} in
  2:--item) mode=$1 id=$2 ;;
  1:--root|1:--archive|1:--branch|1:--shared-hash) mode=$1 ;;
  1:|1:[!-]*) mode=--item id=$1 ;;
  *) refuse "$usage" ;;
esac
below=''
case $mode in
  --root) paths=(docs/plan/{APPROVED,plan.md,intent.md,architecture.md,security.md}) ;;
  --archive) paths=(docs/plan/{plan.md,progress.md,archive}); below=docs/plan/archive ;;
  --branch)
    item_branch_of .
    item_branch_valid "$item_branch" || refuse 'not on a named branch with a plain name'
    printf '%s\n' "$item_branch"; exit 0 ;;
  --shared-hash) paths=() ;;
  --item)
    item_id_valid "$id" || refuse 'not an item id'
    below="docs/plan/items/$id"
    paths=(docs/plan/items "$below" "$below"/{plan.md,security.md,APPROVED,progress.md,deferred.md,intent.md,ux.md,architecture.md}) ;;
esac
! item_first_link . docs docs/plan "${paths[@]}" || refuse "a link is in the way at $item_link"
if [ "$mode" = --shared-hash ]; then
  h=$(item_shared_hash .) && [ -n "$h" ] || refuse 'cannot hash the shared files'
  printf '%s\n' "$h"; exit 0
fi
if [ -n "$below" ] && [ -e "$below" ]; then
  item_no_link_below "$below"
  case $? in 0) ;; 1) refuse "a link is in the way at $item_link" ;; *) refuse "cannot list $below" ;; esac
fi
exit 0
