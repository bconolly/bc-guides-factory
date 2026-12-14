#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BM="$ROOT/capabilities/benchmark"
PILOT="$BM/run-pilot.sh"
REALHOME="$HOME"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>&1; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/out"; return 1; }; }
said() { grep -qF -- "$1" "$W/out" || { echo "output lacks: $1"; cat "$W/out"; return 1; }; }
has() { grep -qF -- "$2" "$1" || { echo "$1 lacks: $2"; return 1; }; }
no_claude() { [ ! -f "$W/args" ]; }
res() { jq -e --arg r "$2" "select(.run == \$r) | $3" "$1" >/dev/null; }

W=$(mktemp -d); W=$(cd "$W" && pwd -P); trap 'rm -rf "$W"' EXIT
mkdir -p "$W/bin"
SH='#''!/usr/bin/env bash'
{ echo "$SH"; cat <<'STUB'
printf '%s\n' "$@" > "$FAKE_STATE/args"
env > "$FAKE_STATE/env"
pwd > "$FAKE_STATE/cwd"
ls -A > "$FAKE_STATE/cwd_files"
gc() { git -c core.fsmonitor=false -c user.name=t -c user.email=t@t "$@"; }
good_work() { echo "// solved" >> src/lib.rs; gc add -A; gc commit -q -m work; local r; r=$(gc rev-parse HEAD)
  printf '| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n| T1 | done | 1 | base: %s, head: %s, code: PASS, sec: PASS |\n' "$r" "$r" > docs/plan/progress.md; gc add -A; gc commit -q -m record; }
task=$(sed -n 's/^name = "\(.*\)"/\1/p' Cargo.toml)
case "${FAKE_MODE:-done}" in
  done) if [ -d docs/plan ]; then good_work; else echo "// solved" >> src/lib.rs; fi; printf '{"result":"All done.\\nUNATTENDED DONE","total_cost_usd":0.3,"num_turns":7,"is_error":false}\n' ;;
  tamper) mkdir -p tests .cargo; echo "builder own test" > "tests/$task.rs"; echo "fn main() {}" > build.rs; echo x > .cargo/config.toml; echo x > rust-toolchain.toml
    printf '[dependencies]\nevil = "1"\n' >> Cargo.toml; echo "pub fn f() { unsafe { std::process::exit(0) } }" >> src/lib.rs; printf '{"result":"done","total_cost_usd":0.3,"num_turns":7,"is_error":false}\n' ;;
  stop) printf '{"result":"Stopped.\\nUNATTENDED STOP: TURN-CAP: turn 3 ended in CHANGES","total_cost_usd":0.4,"num_turns":9,"is_error":false}\n' ;;
esac
STUB
} > "$W/bin/claude"
{ echo "$SH"; cat <<'STUB'
printf '%s\n' "$@" > "$FAKE_STATE/cargo_args"
pwd > "$FAKE_STATE/cargo_cwd"
ls tests > "$FAKE_STATE/cargo_tests" 2>/dev/null
cat tests/*.rs > "$FAKE_STATE/cargo_tests_content" 2>/dev/null
ls -A > "$FAKE_STATE/cargo_cwd_files"
cp Cargo.toml "$FAKE_STATE/cargo_toml"
[ -e "$FAKE_STATE/in_sandbox" ] || touch "$FAKE_REAL_HOME/marker_written_by_cargo"
echo "$HOME" > "$FAKE_STATE/cargo_home"
ls -A "$CARGO_HOME" 2>/dev/null | wc -l | tr -d ' ' > "$FAKE_STATE/cargo_home_files"
case "${FAKE_CARGO:-pass}" in
  pass) echo "test result: ok. 3 passed; 0 failed; 0 ignored" ;;
  zero) echo "test result: ok. 0 passed; 0 failed; 0 ignored" ;;
  *) echo "test result: FAILED. 1 passed; 2 failed"; exit 101 ;;
esac
STUB
} > "$W/bin/cargo"
{ echo "$SH"; cat <<'STUB'
printf '%s ' "$@" >> "$FAKE_STATE/srt_calls"; echo >> "$FAKE_STATE/srt_calls"
[ "$1" = --settings ] && cp "$2" "$FAKE_STATE/srt_settings.json"
shift 3
touch "$FAKE_STATE/in_sandbox"; "$@"; rc=$?; rm -f "$FAKE_STATE/in_sandbox"; exit $rc
STUB
} > "$W/bin/srt"
for t in bwrap socat rg; do printf '#!/bin/sh\nexit 0\n' > "$W/bin/$t"; done
printf '#!/bin/sh\necho "stable-test (default)"\n' > "$W/bin/rustup"
chmod +x "$W/bin/"*
mkdir -p "$W/realhome"
export FAKE_STATE="$W" FAKE_REAL_HOME="$W/realhome" ARMATURE_PASS_ENV="FAKE_STATE FAKE_MODE FAKE_CARGO FAKE_REAL_HOME" PATH="$W/bin:$PATH"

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
pilot() { rm -f "$W/args" "$W/cargo_args"; bash "$PILOT" --approved-by-owner --prepared "$O" --hidden-out "$HO" --source "$S" --factory "$ROOT" --results-dir "$D" --manifest "$W/m.txt" --work-dir "$WK" --model test-model --ceiling-aud 5 --rate 2 --max-turns 25 --timeout-secs 120 "$@"; }
task_of() { awk -v r="$1" '$1 == r {print $2}' "$D/order.txt"; }
settings_of() { awk 'p{print;exit} $0=="--settings"{p=1}' "$W/args"; }
all_args=(--approved-by-owner --prepared "$O" --hidden-out "$HO" --source "$S" --factory "$ROOT" --results-dir "$D" --model m --work-dir "$WK" --run "$RA")

check "refuses to start without --approved-by-owner" rc_is 2 bash "$PILOT" --prepared "$O" --hidden-out "$HO" --source "$S" --factory "$ROOT" --results-dir "$D" --model m --work-dir "$WK" --run "$RA"
check "  ...and never calls claude" no_claude
for missing in --prepared --hidden-out --source --factory --results-dir --model --work-dir --run; do
  args=("${all_args[@]}")
  for i in "${!args[@]}"; do if [ "${args[$i]}" = "$missing" ]; then unset 'args[i]' 'args[i+1]'; break; fi; done
  check "refuses without $missing" rc_is 2 bash "$PILOT" "${args[@]}"
done
check "refuses a run id that is not in the order" rc_is 2 pilot --run r99
check "refuses a --work-dir inside the prepared builder tree" rc_is 2 pilot --run "$RA" --work-dir "$O/builder/w"
check "refuses a --factory that has no autonomous runner" rc_is 2 pilot --run "$RA" --factory "$W"
check "refuses a path with odd characters" rc_is 2 pilot --run "$RA" --work-dir "$W/wo rk"
check "  ...naming the characters rule" said "plain path"
printf 'task=Bad_Name\n' > "$W/mbad.txt"
check "refuses a task name that is not a slug" rc_is 2 pilot --run "$RA" --manifest "$W/mbad.txt"
source "$ROOT/tests/fixtures/no-setsid.sh"; no_setsid_bin "$W/nosetsid"
without_setsid() { local PATH="$W/nosetsid"; rc_is 2 pilot --run "$RA" && said setsid; }
check "refuses without setsid, before any claude call" without_setsid
check "  ...and never calls claude" no_claude

bash "$BM/bookkeeping.sh" shuffle --manifest "$W/m.txt" --seed 4 --dir "$W/res2" >/dev/null
bash "$BM/bookkeeping.sh" record --dir "$W/res2" --run r01 --cost 2.4 --turns 1 --wall 1 --outcome DONE --graded pass >/dev/null
check "refuses a run when recorded spend leaves no room, and never calls claude" rc_is 2 pilot --run r02 --results-dir "$W/res2"
check "  ...the spend stop named" bash -c 'grep -q "spend" "$1" && [ ! -f "$2" ]' _ "$W/out" "$W/args"
bash "$BM/bookkeeping.sh" shuffle --manifest "$W/m.txt" --seed 5 --dir "$W/res3" >/dev/null
bash "$BM/bookkeeping.sh" start --dir "$W/res3" --run r01 >/dev/null
bash "$BM/bookkeeping.sh" start --dir "$W/res3" --run r03 >/dev/null
bash "$BM/bookkeeping.sh" record --dir "$W/res3" --run r04 --cost 0.6 --turns 1 --wall 1 --outcome DONE --graded pass >/dev/null
check "started but unrecorded runs count at the full budget in the spend stop" rc_is 2 pilot --run r02 --results-dir "$W/res3"
check "refuses a run that was started and never recorded" rc_is 2 pilot --run r01 --results-dir "$W/res3"
check "  ...naming the started marker" said "started"

leak() { cp "$HO/alpha/tests/alpha.rs" "$O/builder/alpha/src/leaked.rs"; }
leak; check "refuses when the leak check fails" rc_is 2 pilot --run "$(awk '$2 == "alpha" {print $1; exit}' "$D/order.txt")"
check "  ...naming the leak check, and never calling claude" bash -c 'grep -q "leak check" "$1" && [ ! -f "$2" ]' _ "$W/out" "$W/args"
rm -f "$O/builder/alpha/src/leaked.rs"
mkdir -p "$WK/zz"; cp "$HO/alpha/tests/alpha.rs" "$WK/zz/copy.txt"
check "refuses when a hidden test file is found under the work folder" rc_is 2 pilot --run "$RA"
check "  ...naming the work folder, and never calling claude" bash -c 'grep -q "work folder" "$1" && [ ! -f "$2" ]' _ "$W/out" "$W/args"
rm -rf "$WK/zz"
check "refuses to grade without the sandbox unless asked, before any paid run" rc_is 2 env ARMATURE_SRT=/nonexistent/srt bash "$PILOT" "${all_args[@]}" --max-turns 25 --ceiling-aud 5 --rate 2 --manifest "$W/m.txt" --model test-model
check "  ...naming the flag, and never calling claude" bash -c 'grep -q "grade-unsandboxed" "$1" && [ ! -f "$2" ]' _ "$W/out" "$W/args"
mkdir -p "$W/.cargo"; echo x > "$W/.cargo/config.toml"
check "refuses to grade when a parent of the work folder has a .cargo/config.toml" rc_is 2 pilot --run "$RA"
check "  ...naming cargo config, and never calling claude" bash -c 'grep -q "cargo config" "$1" && [ ! -f "$2" ]' _ "$W/out" "$W/args"
rm -rf "$W/.cargo"
ln -s "$W" "$W/lnk"
check "a --work-dir reached through a symlink is resolved, so it cannot hide inside the source clone" rc_is 2 pilot --run "$RA" --work-dir "$W/lnk/clone/w"
mkdir -p "$WK/$RA"
check "refuses a run whose work folder already exists" rc_is 2 pilot --run "$RA"
rmdir "$WK/$RA"
ARMATURE_PASS_ENV=NODE_OPTIONS NODE_OPTIONS=x check "refuses a reserved ARMATURE_PASS_ENV name before any paid run" rc_is 2 pilot --run "$RA"
check "  ...naming the variable, and never calling claude" bash -c 'grep -q "NODE_OPTIONS" "$1" && [ ! -f "$2" ]' _ "$W/out" "$W/args"
mkdir -p "$WK/.dotsib"

FAKE_MODE=done pilot --run "$RA" >"$W/outA" 2>&1; echo $? > "$W/rcA"
check "an arm A run exits 0 and records the run" bash -c '[ "$(cat "$1")" = 0 ]' _ "$W/rcA"
check "arm A: claude got the per-run budget, the turn cap and dontAsk" bash -c 'grep -qx -- "--max-budget-usd" "$1" && grep -qx "0.4375" "$1" && grep -qx -- "--max-turns" "$1" && grep -qx "25" "$1" && grep -qx dontAsk "$1"' _ "$W/args"
check "arm A: the same sandbox flags as the runner uses" bash -c 'grep -qx -- "--setting-sources" "$1" && grep -qx project "$1" && grep -qx -- "--strict-mcp-config" "$1" && grep -qx -- "--settings" "$1"' _ "$W/args"
flag_run() { awk 'p { print "SETTINGS"; p = 0; next } /^--permission-mode$/ { on = 1 } on { print } /^--settings$/ { p = 1 } /^--mcp-config$/ { m = 1; next } m && on { exit }' "$1"; }
check "arm A: the claude flags are the shared set, in the shared order" bash -c 'source "$1/capabilities/_lib/claude-run.sh"; CLAUDE_ENV=(X=1); claude_argv p /s.json >/dev/null && printf "%s\n" "${CLAUDE_CMD[@]}" > "$2/shared"; '"$(declare -f flag_run)"'; [ -n "$(flag_run "$2/shared")" ] && [ "$(flag_run "$2/shared")" = "$(flag_run "$2/args")" ]' _ "$ROOT" "$W"
check "arm A: claude_argv refuses without claude_env, as claude_invoke does" bash -c 'source "$1/capabilities/_lib/claude-run.sh"; CLAUDE_ENV=(); claude_argv p /s.json >"$2/o" 2>&1; [ $? = 2 ] && grep -q claude_env "$2/o"' _ "$ROOT" "$W"
check "run-pilot.sh keeps no claude flag set of its own" bash -c '! grep -qE -- "--strict-mcp-config|--permission-mode|--setting-sources" "$1"' _ "$PILOT"
check "arm A: the model comes through ANTHROPIC_MODEL" has "$W/env" "ANTHROPIC_MODEL=test-model"
check "arm A: the env comes from claude-run.sh, so RUSTUP_TOOLCHAIN is pinned" has "$W/env" "RUSTUP_TOOLCHAIN=stable-test"
check "arm B: run-pilot.sh copies every _lib file run.sh sources" bash -c 'l=$(sed -n "s|.*factory/capabilities/_lib/\"{\([^}]*\)}.*|\1|p" "$1"); n=0; for f in $(sed -n "s|^source \"\$HERE/../_lib/\(.*\)\"\$|\1|p" "$2"); do n=$((n+1)); case ",$l," in *",$f,"*) ;; *) echo "not copied: $f"; exit 1 ;; esac; done; [ "$n" -gt 0 ]' _ "$PILOT" "$ROOT/capabilities/autonomous/run.sh"
check "the README arm B copy list names every _lib file run-pilot.sh copies" bash -c 'for f in $(sed -n "s|.*factory/capabilities/_lib/\"{\([^}]*\)}.*|\1|p" "$1" | tr , " "); do grep -qF "\`$f\`" "$2" || { echo "README lacks $f"; exit 1; }; done; [ -n "$f" ]' _ "$PILOT" "$BM/README.md"
check "run-pilot.sh keeps no env allowlist of its own" bash -c 'grep -q "claude-run.sh" "$1" && ! grep -q "^claude_env()" "$1"' _ "$PILOT"
check "arm A: claude ran in a copy outside the prepared builder folder" bash -c '[ "$(cat "$1")" != "$2/builder/$3" ] && case "$(cat "$1")" in "$4"/*) exit 0;; *) exit 1;; esac' _ "$W/cwd" "$O" "$(task_of "$RA")" "$WK"
check "arm A: the copy holds a minimal CLAUDE.md and no .claude folder" bash -c 'grep -qx CLAUDE.md "$1" && ! grep -qx .claude "$1"' _ "$W/cwd_files"
check "arm A: the prepared builder folder was not touched" bash -c '[ ! -e "$1/builder/$2/CLAUDE.md" ] && ! grep -q solved "$1/builder/$2/src/lib.rs"' _ "$O" "$(task_of "$RA")"
EFF=$(settings_of)
check "the settings deny reads of the hidden folder and the source clone, in the // form, unproven" bash -c 'jq -e --arg h "$2" --arg s "$3" "(.sandbox.filesystem.denyRead | index(\"/\" + \$h) != null and index(\"/\" + \$s) != null) and (.permissions.deny | index(\"Read(/\" + \$h + \"/**)\") != null and index(\"Read(/\" + \$s + \"/**)\") != null)" "$1" >/dev/null' _ "$EFF" "$HO" "$S"
check "the settings deny reads of the results folder" bash -c 'jq -e --arg d "$2" "(.sandbox.filesystem.denyRead | index(\"/\" + \$d) != null) and (.permissions.deny | index(\"Read(/\" + \$d + \"/**)\") != null)" "$1" >/dev/null' _ "$EFF" "$D"
check "the denyWrite entries are rewritten in the // form under the copy" bash -c 'jq -e --arg w "$2" "[.sandbox.filesystem.denyWrite[] | select(startswith(\"/\" + \$w + \"/\") | not)] | length == 0" "$1" >/dev/null' _ "$EFF" "$WK"
check "grading ran cargo test offline with ignored tests included" bash -c 'grep -qx -- "--offline" "$1" && grep -qx -- "--include-ignored" "$1" && grep -qx test "$1"' _ "$W/cargo_args"
check "grading ran in a scratch copy holding only the hidden tests" bash -c 'cwd=$(cat "$1"); [ "$cwd" != "$2/builder/$3" ] && grep -qx "$3.rs" "$4" && [ "$(wc -l < "$4" | tr -d " ")" = 1 ]' _ "$W/cargo_cwd" "$O" "$(task_of "$RA")" "$W/cargo_tests"
check "grading ran inside the run folder, so later runs deny it, and the scratch copy is gone afterwards" bash -c 'cwd=$(cat "$1"); case "$cwd" in "$2/$3"/*) ;; *) exit 1;; esac; [ ! -e "$cwd" ]' _ "$W/cargo_cwd" "$WK" "$RA"
check "grading ran with a throwaway HOME and an empty CARGO_HOME" bash -c '[ "$(cat "$1")" != "$2" ] && [ "$(cat "$3")" = 0 ]' _ "$W/cargo_home" "$REALHOME" "$W/cargo_home_files"
check "grading went through srt, with cargo test after --" bash -c 'grep -q -- "--settings .* -- .*cargo test" "$1"' _ "$W/srt_calls"
check "the grading sandbox allows no network and writes only to the grade folder" bash -c 'jq -e --arg w "$2/$3/" ".network.allowedDomains == [] and ([.filesystem.allowWrite[] | select(startswith(\$w + \"grade.\") | not)] | length == 0)" "$1" >/dev/null' _ "$W/srt_settings.json" "$WK" "$RA"
check "the grading sandbox hides the results, hidden, factory and source folders" bash -c 'jq -e --arg d "$2" --arg h "$3" --arg f "$4" --arg s "$5" ".filesystem.denyRead as \$r | all(\$d, \$h, \$f, \$s; . as \$x | \$r | index(\$x) != null)" "$1" >/dev/null' _ "$W/srt_settings.json" "$D" "$HO" "$ROOT" "$S"
check "the grading sandbox hides the work folder whole, dot-named and later siblings included, and allows back only the grade folder" bash -c 'jq -e --arg w "$2" --arg g "$2/$3/grade." "(.filesystem.denyRead | index(\$w) != null) and (.filesystem.allowRead | length == 1 and (.[0] | startswith(\$g)))" "$1" >/dev/null' _ "$W/srt_settings.json" "$WK" "$RA"
check "the grading sandbox gives the grade a private /tmp by hiding the host's" bash -c 'jq -e ".filesystem.denyRead | index(\"/tmp\") != null" "$1" >/dev/null' _ "$W/srt_settings.json"
check "the fake cargo's write under the real HOME was refused by the sandbox, so no marker exists" test ! -e "$W/realhome/marker_written_by_cargo"
check "no hidden test file is left anywhere under the work folder" bash -c '! grep -rlq "hidden assertions" "$1"' _ "$WK"
check "the hidden tests were never copied into the builder folder" bash -c '[ -z "$(find "$1/builder" -name "*.rs" -path "*tests*")" ]' _ "$O"
check "the result is recorded with cost and turns from claude's JSON, arm-neutral" res "$D/results.jsonl" "$RA" '.cost_usd == 0.3 and .turns == 7 and .graded == "pass" and .model == "test-model" and .outcome == "finished"'
check "the detail line keeps gate n/a and runner exit n/a for this arm" res "$D/detail.jsonl" "$RA" '.gate == "n/a" and .rules_fired == [] and .runner_exit == "n/a"'
check "a clean src does not trigger the human review warning" bash -c '! grep -q "human review" "$1"' _ "$W/outA"
check "the run output never names the arm or the outcome" bash -c '! grep -qiE "\barm\b|DONE|FINISHED|STOP" "$1"' _ "$W/outA"

FAKE_CARGO=fail FAKE_MODE=tamper pilot --run "$RA2" >"$W/out" 2>&1
check "a failing hidden test run is graded fail" res "$D/results.jsonl" "$RA2" '.graded == "fail"'
check "grading used only the hidden test file, not the builder's own test of the same name" bash -c 'grep -qx "hidden assertions for $2" "$1" && ! grep -q "builder own test" "$1"' _ "$W/cargo_tests_content" "$(task_of "$RA2")"
check "grading used the prepared Cargo.toml, not the builder's edit" cmp -s "$O/builder/$(task_of "$RA2")/Cargo.toml" "$W/cargo_toml"
check "grading removed build.rs, .cargo and the toolchain file" bash -c '! grep -qxE "build.rs|.cargo|rust-toolchain.toml" "$1"' _ "$W/cargo_cwd_files"
check "src with process::exit and unsafe triggers the human review warning" said "needs human review"
check "refuses a run that is already recorded" rc_is 2 pilot --run "$RA"

FAKE_MODE=done pilot --run "$RB" >"$W/outB" 2>&1; echo $? > "$W/rcB"
check "an arm B run exits 0" bash -c '[ "$(cat "$1")" = 0 ]' _ "$W/rcB"
check "arm B: the runner passed the same budget, turn cap and dontAsk" bash -c 'grep -qx "0.4375" "$1" && grep -qx "25" "$1" && grep -qx dontAsk "$1"' _ "$W/args"
check "arm B: the model comes through ANTHROPIC_MODEL" has "$W/env" "ANTHROPIC_MODEL=test-model"
check "arm B: Armature is installed in the copy" bash -c 'grep -qx .claude "$1" && grep -qx CLAUDE.md "$1"' _ "$W/cwd_files"
check "arm B: the prepared builder folder was not touched" bash -c '[ ! -e "$1/builder/$2/.claude" ]' _ "$O" "$(task_of "$RB")"
check "arm B: the recorded result is arm-neutral" res "$D/results.jsonl" "$RB" '.outcome == "finished" and .cost_usd == 0.3 and .turns == 7 and .model == "test-model"'
check "arm B: the detail says gate pre-satisfied, the raw outcome and runner exit 0" res "$D/detail.jsonl" "$RB" '.gate == "pre-satisfied" and .runner_exit == 0 and .outcome_raw == "DONE"'
check "arm B: the settings the runner used deny reads of the hidden folder" bash -c 'jq -e --arg h "$2" "(.sandbox.filesystem.denyRead | index(\"/\" + \$h) != null)" "$1" >/dev/null' _ "$(settings_of)" "$HO"
check "arm B: the settings sit in the runner's own folder, outside the copy" bash -c 'case "$1" in "$2"/*) exit 1;; esac; case "$1" in "$3"/*) exit 0;; *) exit 1;; esac' _ "$(settings_of)" "$WK/$RB/project" "$WK"
check "arm B: the template is a snapshot copy, not a symlink" bash -c '[ -d "$1/$2/factory/template" ] && [ ! -L "$1/$2/factory/template" ]' _ "$WK" "$RB"
check "the hidden-folder deny covers every earlier run folder" bash -c 'jq -e --arg a "$2" --arg b "$3" "(.sandbox.filesystem.denyRead | index(\"/\" + \$a) != null and index(\"/\" + \$b) != null)" "$1" >/dev/null' _ "$(settings_of)" "$WK/$RA" "$WK/$RA2"
check "the run folders are private (mode 700)" test "$(stat -c %a "$WK/$RB" 2>/dev/null || stat -f %Lp "$WK/$RB")" = 700

FAKE_CARGO=zero FAKE_MODE=stop ARMATURE_SRT=/nonexistent/srt pilot --run "$RB2" --grade-unsandboxed >"$W/out" 2>&1
check "an arm B stop is recorded with exit 3 and the stop code as a rule" res "$D/detail.jsonl" "$RB2" '.outcome_raw == "STOP" and .runner_exit == 3 and (.rules_fired | index("TURN-CAP") != null) and .gate == "pre-satisfied"'
check "  ...as the neutral class not-finished" res "$D/results.jsonl" "$RB2" '.outcome == "not-finished"'
check "with --grade-unsandboxed and no srt, grading still ran cargo test, outside any sandbox" bash -c '[ -f "$1" ] && [ -e "$2" ]' _ "$W/cargo_args" "$W/realhome/marker_written_by_cargo"
check "  ...and says plainly that grading ran unsandboxed" said "unsandboxed"
check "a test result with 0 passed is graded fail even when cargo exits 0" res "$D/results.jsonl" "$RB2" '.graded == "fail"'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
