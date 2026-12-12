#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
EV="$ROOT/docs/evals.md"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
row() { grep -F "| Armature benchmark pilot | $1 |" "$EV"; }
row_ok() {
  local r; r=$(row "$1") || { echo "no row titled: $1"; return 1; }
  [ "$(printf '%s\n' "$r" | wc -l | tr -d ' ')" = 1 ] || { echo "more than one row: $1"; return 1; }
  case "$r" in "| 01/12/2026 | bc-guides-factory | Armature benchmark pilot | "*) ;; *) echo "bad date, project or slice"; return 1 ;; esac
  case "$r" in *"| not yet shown |"*"| not exercised | not yet |") ;; *) echo "bad result, fired or verdict"; return 1 ;; esac
  case "$r" in *"confirmed by BC 01/12/2026"*) ;; *"${2:-no alternative}"*) ;; *) echo "no confirmation wording"; return 1 ;; esac
  case "$r" in *"Unproven until a real run"*) ;; *) echo "no unproven wording"; return 1 ;; esac
}
check "row 1: benchmark result is labelled with its limits" row_ok "Benchmark result is labelled with its limits"
check "row 2: hidden tests stay out of reach" row_ok "Hidden tests stay out of reach" "Check confirmed by BC 01/12/2026; evidence text updated 01/12/2026, BC to confirm"
check "row 3: cost per task is recorded" row_ok "Cost per task is recorded" "Check confirmed by BC 01/12/2026; evidence text updated 01/12/2026, BC to confirm"
check "row 4: gate-bypass is stated" row_ok "Gate-bypass is stated" "Check confirmed by BC 01/12/2026; evidence text updated 01/12/2026, BC to confirm"
check "the four pilot rows sit in the results table, after its header" bash -c "awk '/^\| Date \| Project/{t=1} t&&/Armature benchmark pilot/{n++} END{exit n==4?0:1}' '$EV'"
check "header sentence says BC confirmed the four rows on 01/12/2026" grep -qF "BC confirmed the four Armature benchmark pilot rows on 01/12/2026" "$EV"
present_ok() {
  local arch="capabilities/benchmark/replay/$1/architecture.md" base file sym src
  base=$(sed -n 's/^BASE=//p' "capabilities/benchmark/replay/$1/task.env")
  grep -o '`[^`]*` (already present) defines [^;]*' "$arch" | while IFS= read -r line; do
    file=$(printf '%s' "$line" | sed -n 's/^`\([^`]*\)`.*/\1/p')
    src=$(git show "$base:$file") || { echo "$file is not at $base"; exit 1; }
    for sym in $(printf '%s' "$line" | grep -o '`[A-Za-z_][A-Za-z0-9_]*`' | tr -d '`' | sed 1d); do
      grep -qF "$sym" <<<"$src" || { echo "$sym is not in $file at $base"; exit 1; }
    done
  done
}
check "ET-3 fixture claims only what its task base holds" present_ok ET-3
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
