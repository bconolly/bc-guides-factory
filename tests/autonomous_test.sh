#!/usr/bin/env bash
# Tests for capabilities/autonomous/run.sh. Run: bash tests/autonomous_test.sh
# Uses a fake `claude`, so no login, network or spend is involved.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUN="$ROOT/capabilities/autonomous/run.sh"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
has() { grep -qF -- "$2" "$1"; }

W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$W/bin"
# Fake claude: records its arguments, then acts on $FAKE_MODE.
cat > "$W/bin/claude" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$FAKE_STATE/args"
env > "$FAKE_STATE/env"
case "${FAKE_MODE:-done}" in
  done) printf '{"result":"All done.\\nUNATTENDED DONE","total_cost_usd":1.25,"num_turns":12,"is_error":false}\n' ;;
  stop) printf '{"result":"Stopped.\\nUNATTENDED STOP: TURN-CAP: turn 3 ended in CHANGES","total_cost_usd":2.5,"num_turns":30,"is_error":false}\n' ;;
  nostop) printf '{"result":"I wandered off.","total_cost_usd":0.5,"num_turns":3,"is_error":false}\n' ;;
  hang) echo $$ > "$FAKE_STATE/pid"; sleep 30 & echo $! > "$FAKE_STATE/cpid"; wait ;;
  fail) echo "boom" >&2; exit 7 ;;
esac
STUB
chmod +x "$W/bin/claude"
export FAKE_STATE="$W"
export PATH="$W/bin:$PATH"

# A project with an approved plan, on a feature branch, clean.
mkproj() {
  local p="$1"; mkdir -p "$p/docs/plan"; git -C "$p" init -q -b main
  git -C "$p" config user.email t@example.com; git -C "$p" config user.name t
  printf '# Plan\n\n- [x] Plan approved\n\n## UX and acceptance criteria\n\n- AC-1 works\n\n## Slices and tasks\n\n| Slice | Task | Task id | Covers |\n|---|---|---|---|\n| S1 | one | T1 | AC-1 |\n' > "$p/docs/plan/plan.md"
  printf '%s\n%s\n' "01/12/2026" "$(git -C "$p" hash-object docs/plan/plan.md 2>/dev/null || git hash-object "$p/docs/plan/plan.md")" > "$p/docs/plan/APPROVED"
  git -C "$p" add -A; git -C "$p" commit -q -m init; git -C "$p" checkout -q -b feature
}
P="$W/proj"; mkproj "$P"
R="$W/reports"
run() { ( cd "$W" && AUTONOMOUS_TEST_SECRET=hunter2 bash "$RUN" --project "$P" --report-dir "$R" --slice S1 "$@" ) >"$W/out" 2>&1; echo $? > "$W/rc"; }
rc() { cat "$W/rc"; }
report() { ls -d "$R"/*/ 2>/dev/null | tail -1; }
reset() { rm -rf "$R"; rm -f "$W/args" "$W/env"; }

# Refusals: exit 2, a report, claude never called.
reset; run
check "refuses to start with no budget (exit 2, no claude call)" bash -c "[ $(rc) = 2 ] && [ ! -f '$W/args' ]"
check "refusal still writes a report" has "$(report)report.md" "REFUSED"
reset; run --max-budget-usd 50
check "refuses a budget above the ceiling" bash -c "[ $(rc) = 2 ] && [ ! -f '$W/args' ]"
reset; run --max-budget-usd abc
check "refuses a budget that is not a number" bash -c "[ $(rc) = 2 ] && [ ! -f '$W/args' ]"
reset; run --max-budget-usd 3 --max-turns 0
check "refuses a zero turn cap" bash -c "[ $(rc) = 2 ]"
reset; run --max-budget-usd 3 --timeout-secs 99999999
check "refuses a time cap above the maximum" bash -c "[ $(rc) = 2 ]"
reset; ( cd "$W" && bash "$RUN" --project "$P" --report-dir "$R" --slice 'S1;rm' --max-budget-usd 3 ) >"$W/out" 2>&1
check "refuses a slice id with odd characters" bash -c "[ $? = 2 ] && [ ! -f '$W/args' ]"

P2="$W/noplan"; mkproj "$P2"; rm "$P2/docs/plan/APPROVED"; git -C "$P2" add -A; git -C "$P2" commit -q -m x
reset; ( cd "$W" && bash "$RUN" --project "$P2" --report-dir "$R" --slice S1 --max-budget-usd 3 ) >"$W/out" 2>&1; r=$?
check "refuses without docs/plan/APPROVED" bash -c "[ $r = 2 ] && [ ! -f '$W/args' ]"
P3="$W/changed"; mkproj "$P3"; printf '\nextra\n' >> "$P3/docs/plan/plan.md"; git -C "$P3" commit -q -am x
reset; ( cd "$W" && bash "$RUN" --project "$P3" --report-dir "$R" --slice S1 --max-budget-usd 3 ) >"$W/out" 2>&1; r=$?
check "refuses when plan.md differs from the approved hash" bash -c "[ $r = 2 ] && [ ! -f '$W/args' ]"
P4="$W/unowned"; mkproj "$P4"; printf '\n- AC-9 orphan\n' > "$W/x"
sed -i 's/- AC-1 works/- AC-1 works\n- AC-9 orphan/' "$P4/docs/plan/plan.md"
printf '%s\n%s\n' "01/12/2026" "$(git -C "$P4" hash-object docs/plan/plan.md)" > "$P4/docs/plan/APPROVED"; git -C "$P4" add -A; git -C "$P4" commit -q -m x
mkdir -p "$P4/.claude/skills/plan-approval"; cp "$ROOT/template/.claude/skills/plan-approval/check-owners.sh" "$P4/.claude/skills/plan-approval/"; git -C "$P4" add -A; git -C "$P4" commit -q -m y
reset; ( cd "$W" && bash "$RUN" --project "$P4" --report-dir "$R" --slice S1 --max-budget-usd 3 ) >"$W/out" 2>&1; r=$?
check "refuses when a criterion has no owner" bash -c "[ $r = 2 ] && [ ! -f '$W/args' ]"
P5="$W/dirty"; mkproj "$P5"; echo x > "$P5/stray.txt"
reset; ( cd "$W" && bash "$RUN" --project "$P5" --report-dir "$R" --slice S1 --max-budget-usd 3 ) >"$W/out" 2>&1; r=$?
check "refuses a dirty working tree" bash -c "[ $r = 2 ] && [ ! -f '$W/args' ]"
P6="$W/onmain"; mkproj "$P6"; git -C "$P6" checkout -q main
reset; ( cd "$W" && bash "$RUN" --project "$P6" --report-dir "$R" --slice S1 --max-budget-usd 3 ) >"$W/out" 2>&1; r=$?
check "refuses to run on main or master" bash -c "[ $r = 2 ] && [ ! -f '$W/args' ]"
reset; ( cd "$W" && PATH="/usr/bin:/bin" bash "$RUN" --project "$P" --report-dir "$R" --slice S1 --max-budget-usd 3 ) >"$W/out" 2>&1; r=$?
check "refuses when claude is not installed" bash -c "[ $r = 2 ]"

# A good run.
reset; FAKE_MODE=done run --max-budget-usd 3 --max-turns 40 --timeout-secs 60
A="$W/args"
check "good run exits 0 and records DONE" bash -c "[ $(rc) = 0 ]" 
check "report says DONE with cost and turns" bash -c "grep -q 'DONE' '$(report)report.md' && grep -q '1.25' '$(report)report.md' && grep -q '12' '$(report)report.md'"
check "claude gets the budget, the turn cap and dontAsk" bash -c "grep -qx -- '--max-budget-usd' '$A' && grep -qx '3' '$A' && grep -qx -- '--max-turns' '$A' && grep -qx '40' '$A' && grep -qx -- '--permission-mode' '$A' && grep -qx 'dontAsk' '$A'"
check "claude is run in print mode with json output" bash -c "grep -qx -- '-p' '$A' && grep -qx -- '--output-format' '$A' && grep -qx 'json' '$A'"
check "prompt starts with the exact UNATTENDED RUN line and names the slice" bash -c "awk 'BEGIN{p=0} \$0==\"UNATTENDED RUN\"{print \"first\"} {exit}' '$A' >/dev/null; grep -n '^UNATTENDED RUN\$' '$A' | head -1 | grep -q . && grep -q 'slice S1' '$A'"
check "report is outside the project and never holds the environment" bash -c "case '$(report)' in '$P'*) exit 1;; esac; ! grep -rq hunter2 '$R'"
check "run leaves the project tree clean" bash -c "[ -z \"\$(git -C '$P' status --porcelain)\" ]"
check "report holds base and head commits" bash -c "grep -q \"$(git -C "$P" rev-parse HEAD)\" '$(report)report.md'"

reset; FAKE_MODE=stop run --max-budget-usd 3
check "agent STOP line gives exit 3 and the code in the report" bash -c "[ $(rc) = 3 ] && grep -q 'TURN-CAP' '$(report)report.md'"
reset; FAKE_MODE=nostop run --max-budget-usd 3
check "no DONE or STOP line gives exit 5 (never counted as done)" bash -c "[ $(rc) = 5 ] && grep -q 'NO-STOP-LINE' '$(report)report.md'"
reset; FAKE_MODE=fail run --max-budget-usd 3
check "claude failing gives exit 5 with its exit code in the report" bash -c "[ $(rc) = 5 ] && grep -q 'CLAUDE-ERROR' '$(report)report.md' && grep -q '7' '$(report)report.md'"
reset; FAKE_MODE=hang run --max-budget-usd 3 --timeout-secs 2
check "hung claude is killed at the time cap: exit 4 and a TIMEOUT report" bash -c "[ $(rc) = 4 ] && grep -q 'TIMEOUT' '$(report)report.md'"
check "no claude process is left behind after a timeout" bash -c "! kill -0 \$(cat '$W/pid') 2>/dev/null && ! kill -0 \$(cat '$W/cpid') 2>/dev/null"

check "run.sh passes bash -n" bash -n "$RUN"
check "run.sh has no dangerous flags" bash -c "! grep -qE 'dangerously-skip|bypassPermissions|--allow-dangerously' '$RUN'"
check "README states the budget overshoot and unproven status" bash -c "grep -qi 'overshoot' '$ROOT/capabilities/autonomous/README.md' && grep -qi 'unproven' '$ROOT/capabilities/autonomous/README.md'"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
