#!/usr/bin/env bash
set -u
want=""
if [ "${1:-}" = "--slice" ]; then
  want="${2:-}"; shift 2 2>/dev/null || { echo "--slice needs an id" >&2; exit 2; }
  case "$want" in ""|*[!A-Za-z0-9._-]*) echo "Bad slice id" >&2; exit 2 ;; esac
fi
progress="${1:-docs/plan/progress.md}"
[ -f "$progress" ] && [ -r "$progress" ] || { echo "Cannot read $progress" >&2; exit 2; }
plan="$(dirname -- "$progress")/plan.md"; [ -f "$plan" ] && [ -r "$plan" ] || plan=/dev/null
lines=$(awk -F'|' -v plan_file="$plan" -v want="$want" '
  function find_closed(c,   off, pos, len, rest) {
    off = 0; pos = 0; len = 0; rest = c
    while (match(rest, /(^|,[ ]*)closed: /)) {
      pos = off + RSTART; len = RLENGTH
      off += RSTART + RLENGTH - 1; rest = substr(rest, RSTART + RLENGTH)
    }
    RSTART = pos; RLENGTH = len
    return pos > 0
  }
  function strip(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
  function trim(s) { gsub(/[`*_ \t\r]/, "", s); return tolower(s) }
  function after(line, n,   i) { for (i = 0; i < n; i++) sub(/^[^|]*\|/, "", line); return line }
  function pct(n, d) { return d > 0 ? sprintf("%.1f%%", 100 * n / d) : "n/a" }
  BEGIN {
    tok = "(code|sec)-[0-9]+@[1-9][0-9]*[fdaw]"
    while ((getline l < plan_file) > 0) {
      if (l ~ /^## /) sec = (tolower(l) ~ /^## slices and tasks/)
      if (sec && l ~ /^[ \t]*\|/) {
        split(l, c, "|"); t = strip(c[2]); s = strip(c[3])
        if (t ~ /^[A-Za-z0-9._-]+$/ && s ~ /^[A-Za-z0-9._-]+$/ && tolower(t) != "task") slice_of[t] = s
      }
    }
  }
  /^[ \t]*\|/ {
    first = $2
    if (trim($3) != "done") next
    turn = trim($4); if (turn !~ /^[0-9]+$/ || length(turn) > 3) next
    id = strip(first); gsub(/[^A-Za-z0-9._-]/, "", id)
    s = (id in slice_of) ? slice_of[id] : (id ~ /-fix[0-9]+$/ ? id : "unknown")
    sub(/-fix[0-9]+$/, "", s)
    if (want != "" && s != want) next
    seen[s] = 1; tasks[s]++
    if (turn + 0 >= 3) late[s]++
    cell = after($0, 4)
    gsub(/msg: "[^"]*"/, "msg:", cell)
    if (!find_closed(cell)) { nocl[s]++; next }
    t = substr(cell, RSTART + RLENGTH)
    sub(/, msg:.*$/, "", t); sub(/[ \t\r|]*$/, "", t)
    if (t !~ ("^(none|" tok "(, " tok ")*)$")) { nocl[s]++; next }
    if (t == "none") next
    n = split(t, p, ", ")
    for (i = 1; i <= n; i++) {
      o = substr(p[i], length(p[i])); tn = substr(p[i], index(p[i], "@") + 1); tn = substr(tn, 1, length(tn) - 1) + 0
      cnt[s, o]++; total[s]++
      if (tn >= 2 && tn <= 4) bt[s, o, tn]++
    }
  }
  END {
    for (s in seen) {
      printf "%s|1|Findings are routed by severity|sent back and fixed (f) %d, deferred (d) %d, owner-accepted (a) %d, withdrawn (w) %d; done tasks that closed at review turn 3 or 4: %d of %d. Severity is not in the record, so deferred high-severity findings are not checked here\n", s, cnt[s,"f"], cnt[s,"d"], cnt[s,"a"], cnt[s,"w"], late[s], tasks[s]
      printf "%s|2|False alarm rate is known|closed w: %d of %d findings (%s)\n", s, cnt[s,"w"], total[s], pct(cnt[s,"w"], total[s])
      printf "%s|3|Closing turn field is checked|f closures at turns 2, 3, 4: %d, %d, %d; a closures at turns 2, 3, 4: %d, %d, %d\n", s, bt[s,"f",2], bt[s,"f",3], bt[s,"f",4], bt[s,"a",2], bt[s,"a",3], bt[s,"a",4]
      if (nocl[s] > 0) printf "%s|4|Closing turn is recorded|%d done task(s) have no well-formed closed: cell and are left out of the counts above\n", s, nocl[s]
    }
  }' "$progress" | LC_ALL=C sort -t'|' -k1,1 -k2,2n)
if [ -z "$lines" ]; then echo "NO DONE ROWS TO OBSERVE"; exit 0; fi
printf '%s\n' "$lines" | awk -F'|' '{ v = $4; for (i = 5; i <= NF; i++) v = v "|" $i; printf "OBSERVATION %s | %s | %s\n", $1, $3, v }'
echo "CANDIDATES ONLY: nothing was written. Confirm each with the owner before it goes in docs/evals.md."
