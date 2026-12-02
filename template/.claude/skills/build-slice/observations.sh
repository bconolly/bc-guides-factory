#!/usr/bin/env bash
set -u
want=""; append=""; evals=""; project=""; progress=""
while [ $# -gt 0 ]; do
  case "$1" in
    --slice) [ $# -ge 2 ] || { echo "--slice needs an id" >&2; exit 2; }; want="$2"; shift 2 ;;
    --append) [ $# -ge 2 ] || { echo "--append needs numbers such as 1,2" >&2; exit 2; }; append="$2"; shift 2 ;;
    --evals) [ $# -ge 2 ] || { echo "--evals needs a path" >&2; exit 2; }; evals="$2"; shift 2 ;;
    --project) [ $# -ge 2 ] || { echo "--project needs a name" >&2; exit 2; }; project="$2"; shift 2 ;;
    --*) echo "Unknown option $1" >&2; exit 2 ;;
    *) progress="$1"; shift ;;
  esac
done
case "$want" in *[!A-Za-z0-9._-]*) echo "Bad slice id" >&2; exit 2 ;; esac
if [ -n "$append" ]; then
  [ -n "$want" ] || { echo "--append needs --slice" >&2; exit 2; }
  case "$append" in *[!1-4,]*|,*|*,|*,,*) echo "--append takes numbers 1 to 4 such as 1,2" >&2; exit 2 ;; esac
fi
progress="${progress:-docs/plan/progress.md}"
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
printf '%s\n' "$lines" | awk -F'|' '{ v = $4; for (i = 5; i <= NF; i++) v = v "|" $i; printf "OBSERVATION %s #%s | %s | %s\n", $1, $2, $3, v }'
if [ -z "$append" ]; then
  echo "CANDIDATES ONLY: nothing was written. Confirm each with the owner, then add the confirmed ones with --append <numbers> --slice <id>."
  exit 0
fi
evals="${evals:-$(dirname -- "$progress")/../evals.md}"
[ -f "$evals" ] && [ ! -L "$evals" ] && [ -w "$evals" ] || { echo "Cannot write $evals (missing, a symlink or read-only)" >&2; exit 2; }
if [ -z "$project" ]; then top=$(git rev-parse --show-toplevel 2>/dev/null) || top="$PWD"; project=$(basename -- "$top"); fi
project=$(printf '%s' "$project" | tr -cd 'A-Za-z0-9._ -'); [ -n "$project" ] || project=project
cols=$(awk -F'|' '/^\| Date \| Project \|/ { print NF - 2; exit }' "$evals")
case "$cols" in 6|8) ;; *) echo "No results table with 6 or 8 columns in $evals" >&2; exit 2 ;; esac
today=$(date +%d/%m/%Y)
rows=""; added=0
for n in $(printf '%s' "$append" | tr ',' ' '); do
  line=$(printf '%s\n' "$lines" | awk -F'|' -v s="$want" -v n="$n" '$1 == s && $2 == n { v = $4; for (i = 5; i <= NF; i++) v = v "|" $i; printf "%s|%s", $3, v; exit }')
  if [ -z "$line" ]; then echo "SKIPPED #$n: no candidate for slice $want"; continue; fi
  name=${line%%|*}; value=${line#*|}
  if grep -qF -- "| $today | $project | $want | $name |" "$evals"; then echo "ALREADY RECORDED #$n: $name"; continue; fi
  row="| $today | $project | $want | $name | observed | $value. Computed by observations.sh from progress.md, confirmed by the owner. |"
  [ "$cols" = 8 ] && row="$row not recorded | not yet |"
  rows="$rows$row"$'\n'; added=$((added + 1)); echo "APPENDING #$n: $name"
done
if [ "$added" -gt 0 ]; then
  tmp=$(mktemp "$evals.XXXXXX") || { echo "Cannot create a temporary file beside $evals" >&2; exit 2; }
  NEWROWS="$rows" awk '
    function flush() { if (!done) { printf "%s", ENVIRON["NEWROWS"]; done = 1 } }
    /^\| Date \| Project \|/ { intable = 1 }
    intable && $0 !~ /^\|/ { flush(); intable = 0 }
    { print }
    END { if (intable) flush() }' "$evals" > "$tmp" && cat "$tmp" > "$evals"
  rc=$?; rm -f "$tmp"; [ "$rc" -eq 0 ] || { echo "Could not write $evals" >&2; exit 2; }
fi
echo "APPENDED $added row(s) to $evals"
