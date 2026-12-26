#!/usr/bin/env bash
set -u
cannot() { echo "$1" >&2; exit 2; }
deferred="${1:-docs/plan/deferred.md}"
shift $(($# > 0))
if [ $# -eq 0 ]; then
  unset -f item_first_link
  helper="$(dirname "$0")/../../hooks/item-dir.sh"
  [ -r "$helper" ] && . "$helper" 2>/dev/null && declare -F item_first_link >/dev/null || cannot 'Cannot load hooks/item-dir.sh'
  shopt -s nullglob dotglob
  for f in docs/plan/progress.md docs/plan/{items,archive}/*/progress.md; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    ! item_first_link . docs docs/plan "${f%/*/*}" "${f%/*}" "$f" || cannot "A link is in the way at $item_link"
    set -- "$@" "$f"
  done
  [ $# -gt 0 ] || cannot 'No progress record under docs/plan'
fi
files=()
for f in "$@" "$deferred"; do
  [ -f "$f" ] && [ -r "$f" ] || cannot "Cannot read $f"
  [[ $f == /* ]] || f=./$f
  files+=("$f")
done
bad=$(awk -F'|' '
  function strip(s) { sub(/\r$/, "", s); gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
  side != "deferred" {
    if (NF >= 3) { key = strip($2) SUBSEP FILENAME; named[key] = 1; if (strip($3) == "done") closed[key] = 1 }
    next
  }
  !judged {
    for (key in named) { split(key, part, SUBSEP); if (key in closed) done_ids[part[1]] = 1; else open_ids[part[1]] = 1 }
    judged = 1
  }
  !/^[ \t]*\|/ || /^[ \t]*\|[ \t:-]+\|[ \t|:-]*$/ || strip($2) == "id" { next }
  {
    id = strip($2); label = id; ok = 0
    if (NF == 7 && id ~ /^[A-Za-z0-9._-]+-(code|sec|flaky)-[0-9]+$/) {
      st = strip($6)
      if (st == "open") ok = 1
      else if (st ~ /^planned in [A-Za-z0-9._-]+$/) ok = 1
      else if (st ~ /^dropped by owner,? msg: "[^"]+"$/) ok = 1
      else if (st ~ /^fixed in [A-Za-z0-9._-]+$/ && id !~ /-flaky-[0-9]+$/) {
        t = st; sub(/^fixed in /, "", t); if ((t in done_ids) && !(t in open_ids) && t != strip($3)) ok = 1
      }
    } else if (id !~ /^[A-Za-z0-9._-]+$/) label = "(row " FNR ")"
    if (!ok) list = list (list == "" ? "" : ", ") label
  }
  END { print list }
' "${files[@]:0:$#}" side=deferred "${files[$#]}") || cannot 'awk failed'
if [ -n "$bad" ]; then echo "DEFERRED BAD: $bad"; exit 1; fi
echo "DEFERRED: ok"
