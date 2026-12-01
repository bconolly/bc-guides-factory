#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BM="$ROOT/capabilities/benchmark"
PILOT="$BM/run-pilot.sh"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>&1; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/out"; return 1; }; }
said() { grep -qF -- "$1" "$W/out" || { echo "output lacks: $1"; cat "$W/out"; return 1; }; }
has() { grep -qF -- "$2" "$1" || { echo "$1 lacks: $2"; return 1; }; }
no_claude() { [ ! -f "$W/args" ]; }
result() { jq -r --arg r "$1" "select(.run == \$r) | $2" "$D/results.jsonl"; }

W=$(mktemp -d); W=$(cd "$W" && pwd -P); trap 'rm -rf "$W"' EXIT
mkdir -p "$W/bin"
SH='#''!/usr/bin/env bash'
{ echo "$SH"; cat <<'STUB'
printf '%s\n' "$@" > "$FAKE_STATE/args"
env > "$FAKE_STATE/env"
pwd > "$FAKE_STATE/cwd"
ls -A > "$FAKE_STATE/cwd_files"
good_work() { echo "// solved" >> src/lib.rs; git -c core.fsmonitor=false add -A; git -c core.fsmonitor=false commit -q -m work; local r; r=$(git -c core.fsmonitor=false rev-parse HEAD)
  printf '| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n| T1 | done | 1 | base: %s, head: %s, code: PASS, sec: PASS |\n' "$r" "$r" > docs/plan/progress.md; git -c core.fsmonitor=false add -A; git -c core.fsmonitor=false commit -q -m record; }
case "${FAKE_MODE:-done}" in
  done) if [ -d docs/plan ]; then good_work; else echo "// solved" >> src/lib.rs; fi; printf '{"result":"All done.\\nUNATTENDED DONE","total_cost_usd":0.3,"num_turns":7,"is_error":false}\n' ;;
  stop) printf '{"result":"Stopped.\\nUNATTENDED STOP: TURN-CAP: turn 3 ended in CHANGES","total_cost_usd":0.4,"num_turns":9,"is_error":false}\n' ;;
  nostop) printf '{"result":"wandered off","total_cost_usd":0.2,"num_turns":3,"is_error":false}\n' ;;
esac
STUB
} > "$W/bin/claude"
{ echo "$SH"; cat <<'STUB'
printf '%s\n' "$@" > "$FAKE_STATE/cargo_args"
pwd > "$FAKE_STATE/cargo_cwd"
ls tests > "$FAKE_STATE/cargo_tests" 2>/dev/null
[ "${FAKE_CARGO:-pass}" = pass ]
STUB
} > "$W/bin/cargo"
printf '#!/bin/sh\necho "stable-test (default)"\n' > "$W/bin/rustup"
chmod +x "$W/bin/claude" "$W/bin/cargo" "$W/bin/rustup"
export FAKE_STATE="$W" ARMATURE_PASS_ENV="FAKE_STATE FAKE_MODE FAKE_CARGO" PATH="$W/bin:$PATH"

S="$W/clone"; g() { git -C "$S" -c user.name=t -c user.email=t@t "$@"; }
mkdir -p "$S"; git init -q "$S"
for t in alpha beta; do
  d="$S/exercises/practice/$t"; mkdir -p "$d/src" "$d/tests" "$d/.docs"
  printf '[package]\nname = "%s"\nversion = "1.0.0"\n' "$t" > "$d/Cargo.toml"
  echo "pub fn $t() { todo!() }" > "$d/src/lib.rs"; echo "instructions $t" > "$d/.docs/instructions.md"
  echo "hidden assertions for $t" > "$d/tests/$t.rs"
done
g add -A; g commit -q -m init
printf 'commit=%s\npractice_dir=exercises/practice\ntask=alpha\ntask=beta\n' "$(git -C "$S" rev-parse HEAD)" > "$W/m.txt"
O="$W/out_dir"; HO="$W/hid_dir"; D="$W/res"; WK="$W/work"
bash "$BM/prepare.sh" --manifest "$W/m.txt" --source "$S" --out "$O" --hidden-out "$HO" >/dev/null 2>&1
bash "$BM/bookkeeping.sh" shuffle --manifest "$W/m.txt" --seed 3 --dir "$D" >/dev/null
RA=$(awk '$2 == "A" {print $1; exit}' "$D/key.txt"); RB=$(awk '$2 == "B" {print $1; exit}' "$D/key.txt")
RA2=$(awk -v a="$RA" '$2 == "A" && $1 != a {print $1; exit}' "$D/key.txt"); RB2=$(awk -v b="$RB" '$2 == "B" && $1 != b {print $1; exit}' "$D/key.txt")
BUDGET=0.4375
pilot() { rm -f "$W/args" "$W/cargo_args"; bash "$PILOT" --approved-by-owner --prepared "$O" --hidden-out "$HO" --source "$S" --factory "$ROOT" --results-dir "$D" --manifest "$W/m.txt" --work-dir "$WK" --model test-model --ceiling-aud 5 --rate 2 --max-turns 25 --timeout-secs 120 "$@"; }
task_of() { awk -v r="$1" '$1 == r {print $2}' "$D/order.txt"; }

check "refuses to start without --approved-by-owner" rc_is 2 bash "$PILOT" --prepared "$O" --hidden-out "$HO" --source "$S" --factory "$ROOT" --results-dir "$D" --model m --work-dir "$WK" --run "$RA"
check "  ...and never calls claude" no_claude
for missing in --prepared --hidden-out --source --factory --results-dir --model --work-dir --run; do
  args=(--approved-by-owner --prepared "$O" --hidden-out "$HO" --source "$S" --factory "$ROOT" --results-dir "$D" --model m --work-dir "$WK" --run "$RA")
  for i in "${!args[@]}"; do if [ "${args[$i]}" = "$missing" ]; then unset 'args[i]' 'args[i+1]'; break; fi; done
  check "refuses without $missing" rc_is 2 bash "$PILOT" "${args[@]}"
done
check "refuses a run id that is not in the order" rc_is 2 pilot --run r99
check "refuses a --work-dir inside the prepared builder tree" rc_is 2 bash "$PILOT" --approved-by-owner --prepared "$O" --hidden-out "$HO" --source "$S" --factory "$ROOT" --results-dir "$D" --model m --work-dir "$O/builder/w" --run "$RA"
check "refuses a --factory that has no autonomous runner" rc_is 2 bash "$PILOT" --approved-by-owner --prepared "$O" --hidden-out "$HO" --source "$S" --factory "$W" --results-dir "$D" --model m --work-dir "$WK" --run "$RA"

leak() { cp "$HO/alpha/tests/alpha.rs" "$O/builder/alpha/src/leaked.rs"; }
leak; check "refuses when the leak check fails" rc_is 2 pilot --run "$(awk '$2 == "alpha" {print $1; exit}' "$D/order.txt")"
check "  ...naming the leak check, and never calling claude" bash -c 'grep -q "leak check" "$1" && [ ! -f "$2" ]' _ "$W/out" "$W/args"
rm -f "$O/builder/alpha/src/leaked.rs"

FAKE_MODE=done pilot --run "$RA" >"$W/outA" 2>&1; echo $? > "$W/rcA"
check "an arm A run exits 0 and records the run" bash -c '[ "$(cat "$1")" = 0 ]' _ "$W/rcA"
check "arm A: claude got the per-run budget, the turn cap and dontAsk" bash -c 'grep -qx -- "--max-budget-usd" "$1" && grep -qx "0.4375" "$1" && grep -qx -- "--max-turns" "$1" && grep -qx "25" "$1" && grep -qx dontAsk "$1"' _ "$W/args"
check "arm A: the same sandbox flags as the runner uses" bash -c 'grep -qx -- "--setting-sources" "$1" && grep -qx project "$1" && grep -qx -- "--strict-mcp-config" "$1" && grep -qx -- "--settings" "$1"' _ "$W/args"
check "arm A: the model comes through ANTHROPIC_MODEL" has "$W/env" "ANTHROPIC_MODEL=test-model"
check "arm A: claude ran in a copy outside the prepared builder folder" bash -c '[ "$(cat "$1")" != "$2/builder/$3" ] && case "$(cat "$1")" in "$4"/*) exit 0;; *) exit 1;; esac' _ "$W/cwd" "$O" "$(task_of "$RA")" "$WK"
check "arm A: the copy holds a minimal CLAUDE.md and no .claude folder" bash -c 'grep -qx CLAUDE.md "$1" && ! grep -qx .claude "$1"' _ "$W/cwd_files"
check "arm A: the prepared builder folder was not touched" bash -c '[ ! -e "$1/builder/$2/CLAUDE.md" ] && ! grep -q solved "$1/builder/$2/src/lib.rs"' _ "$O" "$(task_of "$RA")"
EFF=$(awk 'p{print;exit} $0=="--settings"{p=1}' "$W/args")
check "the effective settings deny reads of the hidden folder and the source clone (sandbox and Read rules), unproven" bash -c 'jq -e --arg h "$2" --arg s "$3" "(.sandbox.filesystem.denyRead | index(\$h) != null and index(\$s) != null) and (.permissions.deny | index(\"Read(/\" + \$h + \"/**)\") != null and index(\"Read(/\" + \$s + \"/**)\") != null)" "$1" >/dev/null' _ "$EFF" "$HO" "$S"
check "the effective settings keep the denyWrite list as absolute paths under the copy" bash -c 'jq -e --arg w "$2" "[.sandbox.filesystem.denyWrite[] | select(startswith(\$w + \"/\") | not)] | length == 0" "$1" >/dev/null' _ "$EFF" "$WK"
check "grading ran cargo test offline with ignored tests included" bash -c 'grep -qx -- "--offline" "$1" && grep -qx -- "--include-ignored" "$1" && grep -qx test "$1"' _ "$W/cargo_args"
check "grading ran in a scratch copy holding only the hidden tests" bash -c 'cwd=$(cat "$1"); [ "$cwd" != "$2/builder/$3" ] && grep -qx "$3.rs" "$4" && [ "$(wc -l < "$4" | tr -d " ")" = 1 ]' _ "$W/cargo_cwd" "$O" "$(task_of "$RA")" "$W/cargo_tests"
check "the hidden tests were never copied into the builder folder" bash -c '[ -z "$(find "$1/builder" -name "*.rs" -path "*tests*")" ]' _ "$O"
check "the result is recorded with cost and turns from claude's JSON" bash -c 'jq -e "select(.run == \"$2\") | .cost_usd == 0.3 and .turns == 7 and .graded == \"pass\" and .gate == \"n/a\" and .rules_fired == [] and .runner_exit == \"n/a\"" "$1/results.jsonl" >/dev/null' _ "$D" "$RA"
check "the run output never names the arm" bash -c '! grep -qiw "arm" "$1"' _ "$W/outA"

FAKE_CARGO=fail FAKE_MODE=done pilot --run "$RA2" >"$W/out" 2>&1
check "a failing hidden test run is graded fail" bash -c 'jq -e "select(.run == \"$2\") | .graded == \"fail\"" "$1/results.jsonl" >/dev/null' _ "$D" "$RA2"
check "refuses a run that is already recorded" rc_is 2 pilot --run "$RA"

FAKE_MODE=done pilot --run "$RB" >"$W/outB" 2>&1; echo $? > "$W/rcB"
check "an arm B run exits 0" bash -c '[ "$(cat "$1")" = 0 ]' _ "$W/rcB"
check "arm B: the runner passed the same budget, turn cap and dontAsk" bash -c 'grep -qx "0.4375" "$1" && grep -qx "25" "$1" && grep -qx dontAsk "$1"' _ "$W/args"
check "arm B: the model comes through ANTHROPIC_MODEL" has "$W/env" "ANTHROPIC_MODEL=test-model"
check "arm B: Armature is installed in the copy" bash -c 'grep -qx .claude "$1" && grep -qx CLAUDE.md "$1"' _ "$W/cwd_files"
check "arm B: the prepared builder folder was not touched" bash -c '[ ! -e "$1/builder/$2/.claude" ]' _ "$O" "$(task_of "$RB")"
RP=$(awk '/--report-dir|--settings/{print}' "$W/args" | head -1)
check "arm B: the recorded result says gate pre-satisfied and keeps the runner exit code" bash -c 'jq -e "select(.run == \"$2\") | .gate == \"pre-satisfied\" and .runner_exit == 0 and .outcome == \"DONE\" and .cost_usd == 0.3 and .turns == 7" "$1/results.jsonl" >/dev/null' _ "$D" "$RB"
check "arm B: the effective settings used by the runner deny reads of the hidden folder" bash -c 'jq -e --arg h "$2" "(.sandbox.filesystem.denyRead | index(\$h) != null)" "$1" >/dev/null' _ "$(awk 'p{print;exit} $0=="--settings"{p=1}' "$W/args")" "$HO"
check "arm B: the settings the runner used sit in its own report folder, outside the copy" bash -c 'case "$1" in "$2"/*/project*) exit 1;; esac; case "$1" in "$3"/*) exit 0;; *) exit 1;; esac' _ "$(awk 'p{print;exit} $0=="--settings"{p=1}' "$W/args")" "$WK/$RB/project" "$WK"

FAKE_MODE=stop pilot --run "$RB2" >"$W/out" 2>&1
check "an arm B stop is recorded with exit 3 and the stop code as a rule" bash -c 'jq -e "select(.run == \"$2\") | .outcome == \"STOP\" and .runner_exit == 3 and (.rules_fired | index(\"TURN-CAP\") != null) and .gate == \"pre-satisfied\"" "$1/results.jsonl" >/dev/null' _ "$D" "$RB2"
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
