#!/usr/bin/env bash
# Stop hook, runs beside review-check.sh. Checks the STRUCTURE of docs/plan/progress.md only.
# Rows look like: | <id> | <state> | <turn> | <cell> |  (header, separator and other lines are skipped).
# Task rows: state is building, built, reviewing, reviewed or done. Turn is 0 to 3, or 4 with an owner quote (msg: ").
#   The cell holds base: <40 hex>. A done row has code: PASS and sec: PASS, or owner accepted plus msg: ".
# Slice rows (first cell starts with "slice "): judged-fail, or any accepted* (the accepted walking skeleton form is strict), with msg: ". A judged-fail row needs
#   a LATER <slice>-fix<n> task row or a later accepted row for the same slice.
# Monotonic checks use the sidecar docs/plan/.progress-seen (first line: # <key>, then <id> <state> <turn>),
#   written after a clean check, never past a found link. The key is item/<id> for an item (two branches can
#   reach one), else the branch or nogit. A different key skips these checks and rewrites the sidecar. Lines that are not exactly <safe id> <task state> <turn> are dropped. A check: a seen task must still exist, its turn must not drop, and a done row must stay done.
#   There is deliberately NO check that each step is one legal transition. Stop only fires at the end of a
#   turn, so a whole task can go building to done inside one turn and still be legal.
# A done row with closed: (at the start of the cell or after a comma, the last one; free text like "CR-6 closed: ..." is ignored) needs none or ids like code-1@2f (f fixed, d deferred, a owner-accepted at the row's turn, w withdrawn), no turn above the row's.
# The owner accepted check takes any msg: " quote in the cell. This cannot prove the owner said anything.
# plan-gate.sh protects the sidecar from Write and Edit. Bash can still change it, and this hook does not see
# edits made through Bash.
# Needs no jq. Ids are reduced to [A-Za-z0-9._-] before they go into the JSON. Nothing else from the file is printed.

root="${CLAUDE_PROJECT_DIR:-}"
[ -n "$root" ] || exit 0
helper="$(dirname "$0")/item-dir.sh"
[ -r "$helper" ] && . "$helper"
if declare -F item_resolve >/dev/null; then item_resolve "$root"
elif [ -e "$root/docs/plan/items" ] || [ -L "$root/docs/plan/items" ]; then
  printf '{"decision":"block","reason":"The hook helper item-dir.sh is missing or broken, so the item record cannot be found. Tell the owner and stop."}\n'; exit 0
else item_branch=$(git -C "$root" symbolic-ref --short -q HEAD 2>/dev/null); plan_dir="$root/docs/plan"; plan_rel=docs/plan; seen_name=.progress-seen
  item_pass() { exit 0; }; item_record() { progress="$plan_dir/progress.md"; [ -f "$progress" ] || exit 0; }
  item_state=legacy; fi
item_record

seen="$root/docs/plan/$seen_name"
seenin=""; tmp=""
key=$(printf '%s' "$item_branch" | tr -cd 'A-Za-z0-9._/-')
[ -n "$key" ] || key=nogit
[ "$item_state" != item ] || key="item/$item_id"
if [ ! -L "$seen" ]; then
  [ -f "$seen" ] && seenin="$seen"
  [ -n "${item_link:-}" ] || tmp=$(mktemp "$root/docs/plan/$seen_name.XXXXXX" 2>/dev/null) || tmp=""
fi

problems=$(SIDE="docs/plan/$seen_name" SEENIN="$seenin" OUT="$tmp" KEY="$key" awk -F'|' -- '
  function clean(s) { gsub(/[^A-Za-z0-9._-]/, "", s); return s == "" ? "unnamed" : s }
  function trim(s) { gsub(/[`*_ \t\r]/, "", s); return tolower(s) }
  function hint() { if (hinted++) return ""; return " (if the owner changed the record on purpose, ask them and then delete " side "; never recreate rows or verdicts)" }
  function add(m) { probs = probs (probs == "" ? "" : "; ") m }
  function after(line, n,   i) { for (i = 0; i < n; i++) sub(/^[^|]*\|/, "", line); return line }
  function has_base(cell,   run, hex, nxt) {
    if (!match(cell, /(^|[ ,])base: [0-9a-fA-F]+/)) return 0
    nxt = substr(cell, RSTART + RLENGTH, 1)
    run = substr(cell, RSTART, RLENGTH); sub(/^.*base: /, "", run); hex = run
    return length(hex) == 40 && nxt !~ /[A-Za-z0-9_]/
  }
  function find_closed(c,   off, pos, len, rest) {
    off = 0; pos = 0; len = 0; rest = c
    while (match(rest, /(^|,[ ]*)closed: /)) {
      pos = off + RSTART; len = RLENGTH
      off += RSTART + RLENGTH - 1; rest = substr(rest, RSTART + RLENGTH)
    }
    RSTART = pos; RLENGTH = len
    return pos > 0
  }
  function add_closed(id, t, turn,   n, i, p, tok) {
    sub(/, msg:.*$/, "", t); sub(/[ \t\r|]*$/, "", t)
    tok = "(code|sec)-[0-9]+@[1-9][0-9]*[fdaw]"
    if (t !~ ("^(none|" tok "(, " tok ")*)$")) { add(id " closed: must be none or ids like code-1@2f, last in the cell before any owner quote"); return }
    n = split(t, p, ", ")
    for (i = 1; i <= n; i++) if (p[i] != "none" && (substr(p[i], index(p[i], "@") + 1) + 0 > turn + 0 || (p[i] ~ /a$/ && substr(p[i], index(p[i], "@") + 1) + 0 != turn + 0))) { add(id " closed: turn is above the row turn, or an a is not at it"); return }
  }
  BEGIN {
    side = ENVIRON["SIDE"]; seenin = ENVIRON["SEENIN"]; out = ENVIRON["OUT"]; key = ENVIRON["KEY"]
    if (seenin != "" && (getline l < seenin) > 0 && l == "# " key) while ((getline l < seenin) > 0) {
      if (split(l, a, " ") == 3 && a[1] ~ /^[A-Za-z0-9._-]+$/ && a[2] ~ /^(building|built|reviewing|reviewed|done)$/ && a[3] ~ /^[0-9]+$/ && length(a[3]) <= 3) {
        sst[a[1]] = a[2]; stn[a[1]] = a[3] + 0; havesc = 1
      }
    }
  }
  /^[ \t]*\|/ {
    first = $2; st = trim($3)
    if (st ~ /^[-:]+$/ || st == "state" || st == "status") next
    id = clean(first)
    if (first ~ /^[ \t]*slice /) {
      sid = first; sub(/^[ \t]*slice[ \t]+/, "", sid); sub(/[ \t].*$/, "", sid); sid = clean(sid)
      st = tolower($3); gsub(/^[ \t`*]+/, "", st)
      msg = ($0 ~ /msg: "/)
      w = st; gsub(/[-_*` \t]+/, " ", w); sub(/^ +/, "", w)
      if (st ~ /^accepted/) {
        if (!msg) add("slice " sid " acceptance needs an owner quote")
        if (w ~ /^accepted walking/) { if (w !~ /^accepted walking skeleton( |$)/) add("slice " sid " has an unknown state") }
        else delete pend[sid]   # the walking skeleton form does not clear judged-fail
      } else if (st ~ /^judged-fail/) pend[sid] = 1
      else add("slice " sid " has an unknown state")
      next
    }
    turn = trim($4); cell = after($0, 4); msg = (cell ~ /msg: "/)
    for (p in pend) if (index(id, p "-fix") == 1 && substr(id, length(p) + 5) ~ /^[0-9]+$/) delete pend[p]
    if (id in cs) add(id " appears twice")
    if (st !~ /^(building|built|reviewing|reviewed|done)$/) add(id " has an unknown state")
    if (turn !~ /^[0-9]+$/ || length(turn) > 3) add(id " turn is not 0 to 4")
    else if (turn + 0 > 4 || (turn + 0 == 4 && !msg)) add(id " turn " turn " needs an owner quote or is too high")
    if (!has_base(cell)) add(id " needs base: and 40 hex characters")
    if (st == "done" && !((cell ~ /code: PASS/ && cell ~ /sec: PASS/) || (cell ~ /owner accepted/ && msg)))
      add(id " done needs PASS from both reviewers or owner accepted with a quote")
    c = cell; gsub(/msg: "[^"]*"/, "msg:", c)
    if (st == "done" && find_closed(c)) add_closed(id, substr(c, RSTART + RLENGTH), turn)
    cs[id] = st; ct[id] = turn
    if (turn ~ /^[0-9]+$/ && length(turn) <= 3) { cur[id] = 1; lines[++nl] = id " " st " " turn }
  }
  END {
    for (p in pend) add("slice " p " judged-fail has no later fix task or acceptance")
    if (havesc) for (i in sst) {
      if (!(i in cs)) add(i " was removed since the last check" hint())
      else {
        if (ct[i] ~ /^[0-9]+$/ && ct[i] + 0 < stn[i]) add(i " turn went down" hint())
        if (sst[i] == "done" && cs[i] != "done") add(i " left done" hint())
      }
    }
    if (probs == "") { if (out != "") print "# " key > out; if (out != "") for (i = 1; i <= nl; i++) print lines[i] > out }
    print substr(probs, 1, 280)
  }' "$progress")
awk_rc=$?
if [ "$awk_rc" -ne 0 ]; then
  [ -n "$tmp" ] && rm -f -- "$tmp"
  printf '{"decision":"block","reason":"progress-check could not read %s/progress.md. Tell the owner and stop. Do not edit the record to get past this."}\n' "$plan_rel"
  exit 0
fi

if [ -z "$problems" ]; then
  [ -n "$tmp" ] && mv -f -- "$tmp" "$seen"
  item_pass
fi
[ -n "$tmp" ] && rm -f -- "$tmp"
printf '{"decision":"block","reason":"%s/progress.md structure problems: %s. Fix the rows. If a quote is missing, stop and ask the owner. Never invent one."}\n' "$plan_rel" "$problems"
exit 0
