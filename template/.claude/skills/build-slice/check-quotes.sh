#!/usr/bin/env bash
# Checks that each reviewer finding quotes a real line of the file it names. Run from the project root.
# Usage: bash check-quotes.sh <base> <head> < reviewer-lines. Only lines starting CR- or SR- are read, split on " | ".
# A line that is only "<id> | fixed" or "<id> | withdrawn" (a later turn restating an old finding) is skipped.
# Prints QUOTE-OK, QUOTE-MOVED (more than 3 lines from the named line, a warning) or QUOTE-MISSING per <id>, then
# "QUOTES: <ok> ok, <moved> moved, <missing> missing". Exit 1 if any missing, 2 for bad arguments.
# The file comes from <head>, or from <base> when it is gone from <head>. Read-only and offline. Input is untrusted:
# the quote is a fixed-string match, never run or expanded, and only the cleaned id is printed.
set -u
hex40='^[0-9a-fA-F]{40}$'
[ $# -eq 2 ] && [[ $1 =~ $hex40 ]] && [[ $2 =~ $hex40 ]] || { echo "Usage: check-quotes.sh <40 hex base> <40 hex head>" >&2; exit 2; }
base=$1; head=$2
ok=0; moved=0; missing=0; sep=$'\x1f'
# verdict <path> <line> <quote>: prints ok, moved or missing.
verdict() {
  local path=$1 line=$2 quote=$3 content n found=0 near=0 bare
  [[ $path =~ ^[A-Za-z0-9_./-]+$ && $path != /* ]] || { echo missing; return; }
  case "/$path/" in */../*) echo missing; return ;; esac
  [[ $line =~ ^[0-9]+$ ]] || { echo missing; return; }
  while [[ $line == 0?* ]]; do line=${line#0}; done  # 08 is decimal 8, never octal
  [[ $line =~ ^[0-9]{1,9}$ ]] || { echo missing; return; }
  line=$((10#$line))
  quote=${quote#\`}; quote=${quote%\`}
  bare=${quote//[[:space:]]/}
  [ "${#bare}" -ge 4 ] || { echo missing; return; }
  content=$(git cat-file blob "$head:$path" 2>/dev/null || git cat-file blob "$base:$path" 2>/dev/null) || { echo missing; return; }
  while IFS=: read -r n _; do
    [[ $n =~ ^[0-9]+$ ]] || continue
    found=1; if [ "$n" -ge $((line - 3)) ] && [ "$n" -le $((line + 3)) ]; then near=1; break; fi
  done < <(printf '%s\n' "$content" | grep -nF -e "$quote")
  if [ "$near" = 1 ]; then echo ok; elif [ "$found" = 1 ]; then echo moved; else echo missing; fi
}
while IFS= read -r raw || [ -n "$raw" ]; do
  raw=${raw%$'\r'}
  case "$raw" in CR-*|SR-*) ;; *) continue ;; esac
  [[ $raw =~ ^(CR|SR)-[0-9]+\ \|\ (fixed|withdrawn)[[:space:]]*$ ]] && continue  # status-only line from a later turn
  IFS=$sep read -r id _sev loc quote _rest <<< "${raw//" | "/$sep}"
  id=$(printf '%s' "$id" | tr -cd 'A-Za-z0-9_-'); id=${id:-unnamed}
  path=${loc%:*}; line=${loc##*:}
  [[ $loc == *:* && $quote == \`*\` ]] || { path=""; line=""; }
  case "$(verdict "$path" "$line" "$quote")" in
    ok) echo "QUOTE-OK $id"; ok=$((ok + 1)) ;;
    moved) echo "QUOTE-MOVED $id"; moved=$((moved + 1)) ;;
    *) echo "QUOTE-MISSING $id"; missing=$((missing + 1)) ;;
  esac
done
echo "QUOTES: $ok ok, $moved moved, $missing missing"
[ "$missing" -eq 0 ]
