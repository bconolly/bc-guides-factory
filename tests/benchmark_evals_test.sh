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
claim_syms() { local rest=${1#*defines }; printf '%s\n' "$rest" | grep -o '`[A-Za-z_][A-Za-z0-9_]*`' | tr -d '`'; }
claims_in_src() {
  local src=$1 line=$2 sym n=0
  while IFS= read -r sym; do
    n=$((n+1))
    grep -qE "^[[:space:]]*(${sym}=|${sym}[[:space:]]*\(\)|function[[:space:]]+${sym}[[:space:](])" <<<"$src" || { echo "$sym is not defined in the source"; return 1; }
  done < <(claim_syms "$line")
  [ "$n" -gt 0 ] || { echo "no symbol named after defines"; return 1; }
}
present_ok() {
  local dir="$ROOT/capabilities/benchmark/replay/$1" base file src line n=0
  base=$(sed -n 's/^BASE=//p' "$dir/task.env")
  [[ "$base" =~ ^[0-9a-f]{40}$ ]] || { echo "BASE is not 40 hex"; return 1; }
  while IFS= read -r line; do
    n=$((n+1))
    file=$(printf '%s' "$line" | sed -n 's/^`\([^`]*\)`.*/\1/p')
    src=$(git -C "$ROOT" show --end-of-options "$base:$file") || { echo "$file is not at $base"; return 1; }
    claims_in_src "$src" "$line" || return 1
  done < <(grep -o '`[^`]*` (already present) defines [^;]*' "$dir/architecture.md")
  if [ "$n" -eq 0 ] && grep -qF '(already present)' "$dir/architecture.md"; then echo "already present, but no claim parsed"; return 1; fi
}
for d in "$ROOT"/capabilities/benchmark/replay/ET-*/; do
  [ -f "$d/task.env" ] && check "$(basename "$d") fixture claims only what its task base holds" present_ok "$(basename "$d")"
done
fake_src=$'SPEND_NUM_RE=1\nshow() { :; }'
line='`f.sh` (already present) defines `SPEND_NUM_RE` and a function `show`'
check "self: real symbols pass" claims_in_src "$fake_src" "$line"
check "self: a bogus first symbol fails" bash -c "$(declare -f claim_syms claims_in_src); ! claims_in_src \"\$1\" '\`f.sh\` (already present) defines \`BOGUS\` and \`show\`' >/dev/null" _ "$fake_src"
check "self: a bogus only symbol fails" bash -c "$(declare -f claim_syms claims_in_src); ! claims_in_src \"\$1\" '\`f.sh\` (already present) defines \`BOGUS\`' >/dev/null" _ "$fake_src"
check "self: a prefix of a symbol fails" bash -c "$(declare -f claim_syms claims_in_src); ! claims_in_src \"\$1\" '\`f.sh\` (already present) defines \`SPEND_NUM\`' >/dev/null" _ "$fake_src"
check "self: a claim with no symbol fails" bash -c "$(declare -f claim_syms claims_in_src); ! claims_in_src \"\$1\" '\`f.sh\` (already present) defines nothing' >/dev/null" _ "$fake_src"
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
