#!/usr/bin/env bash
# Checks that every acceptance criterion in docs/plan/plan.md has an owner before the plan is approved.
# Defined: a line in "## UX and acceptance criteria" that starts with an id (AC-1 and so on), after an optional list marker.
# Owned: the id is in the "AC ids" cell of a task row in "## Slices and tasks", or in "## Deferred" as "- AC-n: reason"
#   with a written reason. An id only mentioned in prose is not owned.
# Prints "UNOWNED: AC-x, AC-y" or "UNOWNED: none". Exits 1 when any are unowned, 2 when plan.md cannot be read.
# Read-only and offline: it only reads the plan. Run from the project root (or pass the plan path as $1).
set -u
plan="${1:-docs/plan/plan.md}"
[ -f "$plan" ] && [ -r "$plan" ] || { echo "Cannot read $plan" >&2; exit 2; }

# One awk pass prints "D <id>" for each definition and "O <id>" for each owned id.
facts=$(awk '
  { sub(/\r$/, "") }
  /^## / { sec = $0; next }
  sec == "## UX and acceptance criteria" && match($0, /^[ \t]*([-*][ \t]+|\|[ \t]*)?(\*\*)?AC-[0-9]+/) {
    id = substr($0, RSTART, RLENGTH); sub(/^.*AC-/, "AC-", id); print "D " id
  }
  sec == "## Slices and tasks" && /^[ \t]*\|/ {
    n = split($0, c, "|"); cell = c[4]
    while (match(cell, /AC-[0-9]+/)) { print "O " substr(cell, RSTART, RLENGTH); cell = substr(cell, RSTART + RLENGTH) }
  }
  sec == "## Deferred" && match($0, /^[ \t]*[-*][ \t]+AC-[0-9]+[ \t]*:[ \t]*[^ \t]/) {
    line = $0; sub(/^[ \t]*[-*][ \t]+/, "", line); id = line; sub(/[ \t]*:.*$/, "", id); print "O " id
  }
' "$plan") || { echo "Cannot read $plan" >&2; exit 2; }

declare -A owned=()
declare -a defined=()
while read -r kind id; do
  [[ "$id" =~ ^AC-[0-9]+$ ]] || continue
  case "$kind" in
    O) owned["$id"]=1 ;;
    D) defined+=("$id") ;;
  esac
done <<< "$facts"

declare -A seen=()
missing=""
for id in "${defined[@]+"${defined[@]}"}"; do
  [ -z "${seen[$id]+x}" ] || continue
  seen["$id"]=1
  [ -n "${owned[$id]+x}" ] || missing="${missing:+$missing, }$id"
done

if [ -n "$missing" ]; then echo "UNOWNED: $missing"; exit 1; fi
echo "UNOWNED: none"
