#!/usr/bin/env bash
export LC_ALL=C
refuse() { printf 'check-links: %s\n' "$1" >&2; exit 1; }
unset -f item_id_valid item_first_link
helper="$(dirname "$0")/../../hooks/item-dir.sh"
[ -r "$helper" ] && . "$helper" 2>/dev/null && declare -F item_id_valid item_first_link >/dev/null || refuse 'cannot load hooks/item-dir.sh'
usage='expected one argument: an item id, --root or --archive'
[ "$#" -eq 1 ] || refuse "$usage"
case $1 in
  --root) paths=(docs/plan/{APPROVED,plan.md,intent.md,architecture.md,security.md}) ;;
  --archive) paths=(docs/plan/{plan.md,progress.md,archive}) ;;
  -*) refuse "$usage" ;;
  *)
    item_id_valid "$1" || refuse 'not an item id'
    paths=(docs/plan/items "docs/plan/items/$1" "docs/plan/items/$1"/{plan.md,security.md,APPROVED}) ;;
esac
! item_first_link . docs docs/plan "${paths[@]}" || refuse "a link is in the way at $item_link"
if [ "$1" = --archive ] && [ -e docs/plan/archive ]; then
  links=$(find docs/plan/archive -type l) && [ -z "$links" ] || refuse 'a link is in the way under docs/plan/archive'
fi
exit 0
