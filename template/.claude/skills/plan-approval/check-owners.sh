#!/usr/bin/env bash
# Every AC id defined in plan.md must be in a task row or a "Deferred acceptance criteria" line with a real reason.
# Prints "UNOWNED: AC-x, AC-y" or "UNOWNED: none" (exit 1 if any). "UNOWNED: no AC ids found" and Cannot-read exit 2.
# Read-only and offline. Fenced code is skipped. Run from the project root, or pass the plan path as $1.
set -u
plan="${1:-docs/plan/plan.md}"
[ -f "$plan" ] && [ -r "$plan" ] || { echo "Cannot read $plan" >&2; exit 2; }

# The plan goes in on stdin (a name like x=y is never an awk assignment). Ids must match ^AC-[0-9]+$.
result=$(awk '
  function heading(s) { s = tolower(s); sub(/[ \t]+$/, "", s); return s }
  function ok(id) { return id ~ /^AC-[0-9]+$/ }
  { sub(/\r$/, "") }
  /^[ \t]*(```|~~~)/ { fence = !fence; next }
  fence { next }
  /^## / {
    h = heading($0); sec = ""
    if (h == "## ux and acceptance criteria") sec = "ux"
    else if (h == "## slices and tasks") sec = "tasks"
    else if (h == "## deferred acceptance criteria") sec = "deferred"
    next
  }
  sec == "ux" && match($0, /^[ \t]*(([-*+]|[0-9]+[.)]|###)[ \t]+|\|[ \t]*)?(\*\*)?AC-[0-9]+/) {
    id = substr($0, RSTART, RLENGTH); sub(/^.*AC-/, "AC-", id)
    if (ok(id) && !(id in def)) { def[id] = 1; order[++n] = id }
  }
  sec == "tasks" && /^[ \t]*\|/ {
    nc = split($0, c, "|")
    if (tolower(c[2]) ~ /task id/) { acol = 4; for (i = 2; i < nc; i++) if (tolower(c[i]) ~ /^[ \t]*ac ids[ \t]*$/) acol = i; next }
    if (c[2] ~ /\(example\)/ || c[2] ~ /^[ \t]*:?-+:?[ \t]*$/) next
    cell = c[acol ? acol : 4]
    while (match(cell, /AC-[0-9]+/)) {
      id = substr(cell, RSTART, RLENGTH); cell = substr(cell, RSTART + RLENGTH)
      if (ok(id)) owned[id] = 1
    }
  }
  sec == "deferred" && match($0, /^[ \t]*[-*+][ \t]+AC-[0-9]+[ \t]*:/) {
    line = $0; sub(/^[ \t]*[-*+][ \t]+/, "", line)
    id = line; sub(/[ \t]*:.*$/, "", id)
    reason = line; sub(/^[^:]*:[ \t]*/, "", reason); sub(/[ \t]+$/, "", reason)
    lr = tolower(reason); sub(/[.!]+$/, "", lr)
    if (ok(id) && reason ~ /[A-Za-z]/ && lr != "tbd" && lr != "todo" && lr != "n/a" && lr != "na") owned[id] = 1
  }
  END {
    if (n == 0) { print "NONE"; exit }
    for (i = 1; i <= n; i++) if (!(order[i] in owned)) miss = miss (miss == "" ? "" : ", ") order[i]
    print (miss == "" ? "UNOWNED: none" : "UNOWNED: " miss)
  }
' < "$plan") || { echo "Cannot read $plan" >&2; exit 2; }

case "$result" in
  NONE) echo "UNOWNED: no AC ids found"; exit 2 ;;
  "UNOWNED: none") echo "$result" ;;
  *) echo "$result"; exit 1 ;;
esac
