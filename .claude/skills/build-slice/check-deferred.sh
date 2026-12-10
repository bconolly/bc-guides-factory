#!/usr/bin/env bash
set -u
deferred="${1:-docs/plan/deferred.md}"
progress="${2:-docs/plan/progress.md}"
for f in "$deferred" "$progress"; do
  [ -f "$f" ] && [ -r "$f" ] || { echo "Cannot read $f" >&2; exit 2; }
done
bad=$(awk -F'|' '
  function strip(s) { sub(/\r$/, "", s); gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
  FILENAME == ARGV[1] { if (NF >= 3 && strip($3) == "done") done_ids[strip($2)] = 1; next }
  !/^[ \t]*\|/ || /^[ \t]*\|[ \t:-]+\|[ \t|:-]*$/ || strip($2) == "id" { next }
  {
    id = strip($2); label = id; ok = 0
    if (NF == 7 && id ~ /^[A-Za-z0-9._-]+-(code|sec|flaky)-[0-9]+$/) {
      st = strip($6)
      if (st == "open") ok = 1
      else if (st ~ /^planned in [A-Za-z0-9._-]+$/) ok = 1
      else if (st ~ /^dropped by owner,? msg: "[^"]+"$/) ok = 1
      else if (st ~ /^fixed in [A-Za-z0-9._-]+$/ && id !~ /-flaky-[0-9]+$/) {
        t = st; sub(/^fixed in /, "", t); if ((t in done_ids) && t != strip($3)) ok = 1
      }
    } else if (id !~ /^[A-Za-z0-9._-]+$/) label = "(row " FNR ")"
    if (!ok) list = list (list == "" ? "" : ", ") label
  }
  END { print list }
' "$progress" "$deferred")
if [ -n "$bad" ]; then echo "DEFERRED BAD: $bad"; exit 1; fi
echo "DEFERRED: ok"
