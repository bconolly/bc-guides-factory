#!/usr/bin/env bash
# Counts reviewer findings later withdrawn (w), from the closed: cells in progress.md. Run from the project root.
# Usage: bash finding-stats.sh [path]   (default docs/plan/progress.md). Looks only at done rows with a closed: cell,
# read as hooks/progress-check.sh does (none, or tokens like code-1@2f). A malformed cell is skipped.
# Prints "FINDINGS: <total>, CLOSED w: <n>, SHARE w: <pct>%" (one decimal, n/a if none) and "SLICES WITH DONE ROWS: <k>".
# A task's slice comes from the tasks table of plan.md beside progress.md, or from <slice id>-fix<n>. Read-only, offline.
set -u
progress="${1:-docs/plan/progress.md}"
[ -f "$progress" ] && [ -r "$progress" ] || { echo "Cannot read $progress" >&2; exit 2; }
. "$(dirname -- "${BASH_SOURCE[0]}")/plan-slices.sh" || exit 2
plan="$(dirname -- "$progress")/plan.md"; [ -f "$plan" ] && [ -r "$plan" ] || plan=/dev/null
awk -F'|' -v plan_file="$plan" "$PLAN_SLICES_AWK"'
  function find_closed(c,   off, pos, len, rest) {
    off = 0; pos = 0; len = 0; rest = c
    while (match(rest, /(^|,[ ]*)closed: /)) {
      pos = off + RSTART; len = RLENGTH
      off += RSTART + RLENGTH - 1; rest = substr(rest, RSTART + RLENGTH)
    }
    RSTART = pos; RLENGTH = len
    return pos > 0
  }
  function trim(s) { gsub(/[`*_ \t\r]/, "", s); return tolower(s) }
  function after(line, n,   i) { for (i = 0; i < n; i++) sub(/^[^|]*\|/, "", line); return line }
  BEGIN {
    tok = "(code|sec)-[0-9]+@[1-9][0-9]*[fdaw]"
    read_slices(plan_file)
  }
  /^[ \t]*\|/ {
    first = $2
    if (trim($3) != "done") next
    cell = after($0, 4)
    gsub(/msg: "[^"]*"/, "msg:", cell)
    if (!find_closed(cell)) next
    t = substr(cell, RSTART + RLENGTH)
    sub(/, msg:.*$/, "", t); sub(/[ \t\r|]*$/, "", t)
    if (t !~ ("^(none|" tok "(, " tok ")*)$")) next
    id = strip(first)
    s = (id in slice_of) ? slice_of[id] : (id ~ /-fix[0-9]+$/ ? id : "")
    sub(/-fix[0-9]+$/, "", s)
    if (s != "") seen[s] = 1
    if (t == "none") next
    n = split(t, p, ", ")
    for (i = 1; i <= n; i++) { total++; if (p[i] ~ /w$/) w++ }
  }
  END {
    for (s in seen) k++
    share = total > 0 ? sprintf("%.1f%%", 100 * w / total) : "n/a"
    printf "FINDINGS: %d, CLOSED w: %d, SHARE w: %s\nSLICES WITH DONE ROWS: %d\n", total, w, share, k
  }' "$progress"
