#!/usr/bin/env bash
export LC_ALL=C
refuse() { printf 'check-links: %s\n' "$1" >&2; exit 1; }
usage='expected one argument: an item id, --root or --archive'
[ "$#" -eq 1 ] || refuse "$usage"
case $1 in
  --root) paths=(docs/plan/{APPROVED,plan.md,intent.md,architecture.md,security.md}) ;;
  --archive) paths=(docs/plan/{plan.md,progress.md,archive}) ;;
  -*) refuse "$usage" ;;
  *)
    [[ $1 =~ ^[A-Za-z0-9._-]+$ && $1 != . && $1 != .. ]] || refuse 'not an item id'
    paths=(docs/plan/items "docs/plan/items/$1" "docs/plan/items/$1"/{plan.md,security.md,APPROVED}) ;;
esac
for p in docs docs/plan "${paths[@]}"; do [ ! -L "$p" ] || refuse "a link is in the way at $p"; done
if [ "$1" = --archive ] && [ -e docs/plan/archive ]; then
  links=$(find docs/plan/archive -type l) && [ -z "$links" ] || refuse 'a link is in the way under docs/plan/archive'
fi
exit 0
