#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BK="$ROOT/capabilities/benchmark/bookkeeping.sh"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>&1; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/out"; return 1; }; }
said() { grep -qF -- "$1" "$W/out" || { echo "output lacks: $1"; cat "$W/out"; return 1; }; }
lacks() { ! grep -qiF -- "$1" "$W/out" || { echo "output has: $1"; return 1; }; }

W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
printf 'commit=\ntask=leap\ntask=bob\ntask=rna\ntask=sublist\n' > "$W/m4.txt"
printf 'commit=\ntask=one\ntask=two\n' > "$W/m2.txt"
bk() { bash "$BK" "$@"; }
M="--manifest $W/m4.txt"

check "plan with defaults: ceiling A\$10, rate 1.51, 4 tasks" rc_is 0 bk plan $M
check "plan prints the ceiling and the rate" said "ceiling_aud=10"
check "plan prints the US dollar total" said "total_usd=6.6225"
check "plan prints the 70 percent spend target, rounded down" said "spend_target_usd=4.6357"
check "plan prints the per-run budget for 8 runs, rounded down" said "per_run_budget_usd=0.5794"
check "plan prints 8 runs" said "runs=8"
check "plan with a smaller ceiling and rate" rc_is 0 bk plan --manifest "$W/m2.txt" --ceiling-aud 5 --rate 2
check "  ...gives the expected figures" bash -c 'grep -qx "total_usd=2.5" "$1" && grep -qx "spend_target_usd=1.75" "$1" && grep -qx "per_run_budget_usd=0.4375" "$1"' _ "$W/out"
check "plan refuses a ceiling above A\$10" rc_is 2 bk plan $M --ceiling-aud 10.01
check "plan refuses a zero ceiling" rc_is 2 bk plan $M --ceiling-aud 0
check "plan refuses a ceiling that is not a number" rc_is 2 bk plan $M --ceiling-aud abc
check "plan refuses a zero rate" rc_is 2 bk plan $M --rate 0
check "plan refuses a rate that is not a number" rc_is 2 bk plan $M --rate 1.5x
check "plan refuses a manifest with no tasks" rc_is 2 bk plan --manifest "$W/none.txt"
check "an unknown subcommand is refused" rc_is 2 bk nonsense

D="$W/run1"
check "shuffle writes the run order and the key" rc_is 0 bk shuffle $M --seed 7 --dir "$D"
check "order.txt has 8 runs named r01 to r08" bash -c 'cut -d" " -f1 "$1/order.txt" | paste -sd, - | grep -qx "r01,r02,r03,r04,r05,r06,r07,r08"' _ "$D"
check "order.txt names a task per run and no arm" bash -c '! grep -qE " (A|B)$" "$1/order.txt" && [ "$(wc -l < "$1/order.txt" | tr -d " ")" = 8 ]' _ "$D"
check "key.txt gives each task both arms" bash -c 'for t in leap bob rna sublist; do for a in A B; do n=$(awk -v t="$t" -v a="$a" "NR==FNR{task[\$1]=\$2;next} task[\$1]==t && \$2==a" "$1/order.txt" "$1/key.txt" | wc -l); [ "$n" = 1 ] || exit 1; done; done' _ "$D"
check "key.txt is mode 600" test "$(stat -c %a "$D/key.txt" 2>/dev/null || stat -f %Lp "$D/key.txt")" = 600
check "the same seed gives the same order and key" bash -c 'bash "$1" shuffle --manifest "$2" --seed 7 --dir "$3" >/dev/null && cmp -s "$3/order.txt" "$4/order.txt" && cmp -s "$3/key.txt" "$4/key.txt"' _ "$BK" "$W/m4.txt" "$W/run1b" "$D"
check "a different seed gives a different order or key" bash -c 'bash "$1" shuffle --manifest "$2" --seed 8 --dir "$3" >/dev/null && ! { cmp -s "$3/order.txt" "$4/order.txt" && cmp -s "$3/key.txt" "$4/key.txt"; }' _ "$BK" "$W/m4.txt" "$W/run1c" "$D"
check "shuffle refuses to overwrite an existing order" rc_is 2 bk shuffle $M --seed 7 --dir "$D"
check "shuffle refuses a seed that is not a number" rc_is 2 bk shuffle $M --seed x --dir "$W/run1d"
check "shuffle needs a seed" rc_is 2 bk shuffle $M --dir "$W/run1e"

T1=$(awk 'NR==1{print $2}' "$D/order.txt")
rec() { bk record --dir "$D" "$@"; }
check "record appends a line for a run" rc_is 0 rec --run r01 --cost 0.41 --turns 12 --wall 300 --outcome DONE --graded pass --rules "plan-gate,judge" --gate pre-satisfied
check "  ...with the task taken from order.txt" bash -c 'jq -e --arg t "$2" ".run == \"r01\" and .task == \$t and .cost_usd == 0.41 and .turns == 12 and .wall_secs == 300 and .outcome == \"DONE\" and .graded == \"pass\" and .rules_fired == [\"plan-gate\",\"judge\"] and .gate == \"pre-satisfied\"" "$1/results.jsonl" >/dev/null' _ "$D" "$T1"
check "results.jsonl never holds the arm" bash -c '! grep -qiE "\"arm\"" "$1/results.jsonl"' _ "$D"
check "record refuses a second line for the same run" rc_is 2 rec --run r01 --cost 1 --turns 1 --wall 1 --outcome DONE --graded pass
check "record refuses a run id that is not in order.txt" rc_is 2 rec --run r99 --cost 1 --turns 1 --wall 1 --outcome DONE --graded pass
check "record refuses a cost that is not a number or unknown" rc_is 2 rec --run r02 --cost lots --turns 1 --wall 1 --outcome DONE --graded pass
check "record refuses a wall time that is not whole seconds" rc_is 2 rec --run r02 --cost 1 --turns 1 --wall 1.5 --outcome DONE --graded pass
check "record accepts unknown for cost and turns" rc_is 0 rec --run r02 --cost unknown --turns unknown --wall 10 --outcome REFUSED --graded "not graded"
check "  ...and an empty rules list for arm A style runs" bash -c 'jq -e "select(.run == \"r02\") | .rules_fired == [] and .cost_usd == \"unknown\" and .gate == \"n/a\"" "$1/results.jsonl" >/dev/null' _ "$D"
printf '{"result":"x","total_cost_usd":0.25,"num_turns":9,"is_error":false}\n' > "$W/c.json"
check "record can read cost and turns from claude's JSON, as run.sh does" rc_is 0 rec --run r03 --claude-json "$W/c.json" --wall 5 --outcome DONE --graded fail
check "  ...taking total_cost_usd and num_turns" bash -c 'jq -e "select(.run == \"r03\") | .cost_usd == 0.25 and .turns == 9" "$1/results.jsonl" >/dev/null' _ "$D"
printf '{"result":"x"}\n' > "$W/c2.json"; printf 'not json' > "$W/c3.json"
check "missing fields in claude's JSON give unknown" rc_is 0 rec --run r04 --claude-json "$W/c2.json" --wall 5 --outcome NO-STOP-LINE --graded fail
check "  ...for both cost and turns" bash -c 'jq -e "select(.run == \"r04\") | .cost_usd == \"unknown\" and .turns == \"unknown\"" "$1/results.jsonl" >/dev/null' _ "$D"
check "unreadable claude JSON gives unknown, never an invented figure" rc_is 0 rec --run r05 --claude-json "$W/c3.json" --wall 5 --outcome CLAUDE-ERROR --graded "not graded"
check "  ...for both cost and turns" bash -c 'jq -e "select(.run == \"r05\") | .cost_usd == \"unknown\" and .turns == \"unknown\"" "$1/results.jsonl" >/dev/null' _ "$D"

check "record keeps the runner exit code as a number, and n/a by default" bash -c 'jq -e "select(.run == \"r01\") | .runner_exit == \"n/a\"" "$1/results.jsonl" >/dev/null' _ "$D"
check "record stores --runner-exit as a number" rc_is 0 rec --run r06 --cost 0.1 --turns 1 --wall 1 --outcome STOP --graded fail --runner-exit 3
check "  ...in the results line" bash -c 'jq -e "select(.run == \"r06\") | .runner_exit == 3" "$1/results.jsonl" >/dev/null' _ "$D"
check "report leaves the runner exit code out" bash -c 'bash "$1" report --dir "$2" | grep -qiE "exit|runner"; [ $? = 1 ]' _ "$BK" "$D"
B2="--ceiling-aud 10 --rate 1.51"
fresh() { rm -rf "$D"; bk shuffle $M --seed 7 --dir "$D" >/dev/null; }
budget() { bk check-budget $M $B2 --dir "$D"; }
fresh
check "check-budget passes with nothing recorded" rc_is 0 budget
for i in 01 02 03 04 05 06 07; do rec --run r$i --cost 0.5 --turns 1 --wall 1 --outcome DONE --graded pass >/dev/null; done
check "check-budget passes at 3.5 spent, since 3.5 + 0.5794 is under 4.6357" rc_is 0 budget
rec --run r08 --cost 1.1 --turns 1 --wall 1 --outcome DONE --graded pass >/dev/null
check "check-budget refuses once spend plus the next run budget would pass the target" rc_is 2 budget
check "  ...naming the spend target" said "spend target"
fresh; rec --run r01 --cost 4.1 --turns 1 --wall 1 --outcome DONE --graded pass >/dev/null
check "check-budget refuses at 4.1 spent, since 4.1 + 0.5794 passes 4.6357" rc_is 2 budget
fresh; rec --run r01 --cost 3.9 --turns 1 --wall 1 --outcome DONE --graded pass >/dev/null
check "check-budget passes at 3.9 spent, since 3.9 + 0.5794 is under 4.6357" rc_is 0 budget
fresh; rec --run r01 --cost 10.5 --turns 1 --wall 1 --outcome DONE --graded pass >/dev/null
check "check-budget refuses always when spend passed the A\$ ceiling" rc_is 2 budget
check "  ...naming the ceiling" said "ceiling"
fresh; for i in 01 02 03 04 05 06; do rec --run r$i --cost unknown --turns unknown --wall 1 --outcome CLAUDE-ERROR --graded "not graded" >/dev/null; done
rec --run r07 --cost 0.6 --turns 1 --wall 1 --outcome DONE --graded pass >/dev/null
check "an unknown cost counts as the full per-run budget, so six unknowns and 0.6 stop the next run" rc_is 2 budget
check "check-budget refuses with no order file" rc_is 2 bk check-budget $M $B2 --dir "$W/nodir"

fresh; rec --run r01 --cost 0.4 --turns 10 --wall 100 --outcome DONE --graded pass --rules judge --gate pre-satisfied >/dev/null
rec --run r02 --cost 0.2 --turns 5 --wall 50 --outcome STOP --graded fail >/dev/null
rm -f "$D/key.txt.bak"; cp "$D/key.txt" "$W/key.saved"; rm "$D/key.txt"
check "report works with the key file gone: it never reads the key" rc_is 0 bk report --dir "$D"
check "report lists the runs" said "r01"
check "report shows no arm, gate or rules column" bash -c '! grep -qiE "arm|gate|rules|pre-satisfied" "$1"' _ "$W/out"
check "report carries the pilot label" said "pilot, not proof"
check "unblind refuses without the key file" rc_is 2 bk unblind --dir "$D" --model test-model
cp "$W/key.saved" "$D/key.txt"
check "unblind prints per-arm totals" rc_is 0 bk unblind --dir "$D" --model test-model
check "unblind names the runs per arm, the model and the pilot label" bash -c 'grep -q "^arm A: runs=" "$1" && grep -q "^arm B: runs=" "$1" && grep -q "model: test-model" "$1" && grep -q "pilot, not proof" "$1" && grep -q "4 tasks, 1 run per arm" "$1"' _ "$W/out"
check "unblind states gate pre-satisfied when a run recorded it" said "gate pre-satisfied"
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
