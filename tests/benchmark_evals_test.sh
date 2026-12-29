#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BM="$ROOT/capabilities/benchmark"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
check "benchmark has no run command: replay.sh is called directly" jq -e '.commands == {}' "$BM/capability.json"
check "the READMEs and capability.json name no removed benchmark tool" bash -c '! grep -inE "pilot|bookkeeping|prepare\.sh|check-hidden|RUN-GUIDE|architecture-template|tasks\.txt|hill.?climb|mine-tasks|split\.sh" "$1/README.md" "$1/capabilities/README.md" "$1/capabilities/benchmark/README.md" "$1/capabilities/benchmark/capability.json"' _ "$ROOT"
check "the benchmark README says how to call replay.sh" grep -qF 'bash capabilities/benchmark/replay.sh --qualify --task ET-' "$BM/README.md"
template_is_bare() { [ "$(grep -c . "$1")" = 4 ] && [ "$(grep -c '^|' "$1")" = 2 ] && sed -n '1p' "$1" | grep -q '^# ' && grep -q 'replay\.sh' "$1"; }
check "the plan template is a title, a line naming replay.sh and the task table header" template_is_bare "$BM/plan-template.md"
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
