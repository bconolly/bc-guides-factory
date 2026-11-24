#!/usr/bin/env bash
# Stop hook, runs beside review-check.sh. Checks the STRUCTURE of docs/plan/progress.md only.
# Rows look like: | <id> | <state> | <turn> | <cell> |  (header, separator and other lines are skipped).
# Task rows: state is building, built, reviewed or done. Turn is 0 to 3, or 4 with an owner quote (msg: ").
#   The cell holds base: <40 hex>. A done row has code: PASS and sec: PASS, or owner accepted plus msg: ".
# Slice rows (first cell starts with "slice "): judged-fail, or accepted* with msg: ". A judged-fail row needs
#   a LATER <slice>-fix<n> task row or a later accepted row for the same slice.
# Monotonic checks use the sidecar docs/plan/.progress-seen (lines: <id> <state> <turn>), written only after a
#   clean check: a seen task must still exist, its turn must not drop, and a done row must stay done.
#   There is deliberately NO check that each step is one legal transition. Stop only fires at the end of a
#   turn, so a whole task can go building to done inside one turn and still be legal.
# This cannot prove the owner said anything, and it does not see edits made through Bash.
# Needs no jq. Ids are reduced to [A-Za-z0-9._-] before they go into the JSON. Nothing else from the file is printed.

root="${CLAUDE_PROJECT_DIR:-}"
progress="$root/docs/plan/progress.md"
[ -n "$root" ] && [ -f "$progress" ] || exit 0

seen="$root/docs/plan/.progress-seen"
seenin=""; tmp=""
if [ ! -L "$seen" ]; then
  [ -f "$seen" ] && seenin="$seen"
  tmp=$(mktemp "$root/docs/plan/.progress-seen.XXXXXX" 2>/dev/null) || tmp=""
fi

problems=$(awk -F'|' -v seenin="$seenin" -v out="$tmp" '
  function clean(s) { gsub(/[^A-Za-z0-9._-]/, "", s); return s == "" ? "unnamed" : s }
  function trim(s) { gsub(/[`*_ \t\r]/, "", s); return tolower(s) }
  function add(m) { probs = probs (probs == "" ? "" : "; ") m }
  function after(line, n,   i) { for (i = 0; i < n; i++) sub(/^[^|]*\|/, "", line); return line }
  function has_base(cell,   hex, nxt) {
    if (!match(cell, /base: [0-9a-fA-F]+/)) return 0
    hex = substr(cell, RSTART + 6, RLENGTH - 6)
    nxt = substr(cell, RSTART + RLENGTH, 1)
    return length(hex) == 40 && nxt !~ /[A-Za-z0-9_]/
  }
  BEGIN {
    if (seenin != "") while ((getline l < seenin) > 0) {
      if (split(l, a, " ") == 3) { sst[a[1]] = a[2]; stn[a[1]] = a[3] + 0; havesc = 1 }
    }
  }
  /^[ \t]*\|/ {
    first = $2; st = trim($3)
    if (st ~ /^[-:]*$/ || st == "state" || st == "status") next
    id = clean(first)
    if (first ~ /^[ \t]*slice /) {
      sid = first; sub(/^[ \t]*slice[ \t]+/, "", sid); sub(/[ \t].*$/, "", sid); sid = clean(sid)
      st = tolower($3); gsub(/^[ \t`*]+/, "", st)
      msg = ($0 ~ /msg: "/)
      if (st ~ /^accepted/) {
        if (!msg) add("slice " sid " acceptance needs an owner quote")
        delete pend[sid]
      } else if (st ~ /^judged-fail/) pend[sid] = 1
      else add("slice " sid " has an unknown state")
      next
    }
    turn = trim($4); cell = after($0, 4); msg = (cell ~ /msg: "/)
    for (p in pend) if (id ~ ("^" p "-fix[0-9]+$")) delete pend[p]
    if (st !~ /^(building|built|reviewed|done)$/) add(id " has an unknown state")
    if (turn !~ /^[0-9]+$/ || length(turn) > 3) add(id " turn is not 0 to 4")
    else if (turn + 0 > 4 || (turn + 0 == 4 && !msg)) add(id " turn " turn " needs an owner quote or is too high")
    if (!has_base(cell)) add(id " needs base: and 40 hex characters")
    if (st == "done" && !((cell ~ /code: PASS/ && cell ~ /sec: PASS/) || (cell ~ /owner accepted/ && msg)))
      add(id " done needs PASS from both reviewers or owner accepted with a quote")
    cs[id] = st; ct[id] = turn
    if (turn ~ /^[0-9]+$/ && length(turn) <= 3) { cur[id] = 1; lines[++nl] = id " " st " " turn }
  }
  END {
    for (p in pend) add("slice " p " judged-fail has no later fix task or acceptance")
    if (havesc) for (i in sst) {
      if (!(i in cs)) add(i " was removed since the last check")
      else {
        if (ct[i] ~ /^[0-9]+$/ && ct[i] + 0 < stn[i]) add(i " turn went down")
        if (sst[i] == "done" && cs[i] != "done") add(i " left done")
      }
    }
    if (probs == "") { if (out != "") for (i = 1; i <= nl; i++) print lines[i] > out }
    print substr(probs, 1, 300)
  }' "$progress")

if [ -z "$problems" ]; then
  [ -n "$tmp" ] && mv -f -- "$tmp" "$seen"
  exit 0
fi
[ -n "$tmp" ] && rm -f -- "$tmp"
printf '{"decision":"block","reason":"docs/plan/progress.md structure problems: %s. Fix the rows. Never invent an owner quote."}\n' "$problems"
exit 0
