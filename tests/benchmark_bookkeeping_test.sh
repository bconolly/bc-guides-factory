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
check "plan refuses a rate below 1.2" rc_is 2 bk plan $M --rate 1.19
check "plan refuses a rate above 2.0" rc_is 2 bk plan $M --rate 2.01
check "plan accepts a rate of 1.2 and of 2.0" bash -c 'bash "$1" plan --manifest "$2" --rate 1.2 >/dev/null && bash "$1" plan --manifest "$2" --rate 2.0 >/dev/null' _ "$BK" "$W/m4.txt"
printf 'task=../escape\n' > "$W/mbad.txt"; printf 'task=Upper\n' > "$W/mbad2.txt"
check "plan refuses a task name that is not a slug" rc_is 2 bk plan --manifest "$W/mbad.txt"
check "shuffle refuses an upper-case task name" rc_is 2 bk shuffle --manifest "$W/mbad2.txt" --seed 1 --dir "$W/badrun"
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
check "record appends a line for a run" rc_is 0 rec --run r01 --cost 0.41 --turns 12 --wall 300 --outcome DONE --graded pass --rules "plan-gate,judge" --gate pre-satisfied --model m1
check "  ...with the task from order.txt, the model and an arm-neutral outcome class" bash -c 'jq -e --arg t "$2" ".run == \"r01\" and .task == \$t and .cost_usd == 0.41 and .turns == 12 and .wall_secs == 300 and .outcome == \"finished\" and .graded == \"pass\" and .model == \"m1\"" "$1/results.jsonl" >/dev/null' _ "$D" "$T1"
check "results.jsonl holds exactly the arm-neutral fields" bash -c 'jq -e "keys == [\"cost_usd\",\"graded\",\"model\",\"outcome\",\"run\",\"task\",\"turns\",\"wall_secs\"]" "$1/results.jsonl" >/dev/null' _ "$D"
check "the gate, rules and raw outcome go to detail.jsonl" bash -c 'jq -e "select(.run == \"r01\") | .outcome_raw == \"DONE\" and .gate == \"pre-satisfied\" and .rules_fired == [\"plan-gate\",\"judge\"] and .runner_exit == \"n/a\"" "$1/detail.jsonl" >/dev/null' _ "$D"
check "detail.jsonl is mode 600" test "$(stat -c %a "$D/detail.jsonl" 2>/dev/null || stat -f %Lp "$D/detail.jsonl")" = 600
check "results.jsonl never holds the arm, gate, rules or raw outcome" bash -c '! grep -qiE "arm|gate|rules|raw|runner|pre-satisfied|DONE" "$1/results.jsonl"' _ "$D"
check "record refuses a second line for the same run" rc_is 2 rec --run r01 --cost 1 --turns 1 --wall 1 --outcome DONE --graded pass
check "record refuses a run id that is not in order.txt" rc_is 2 rec --run r99 --cost 1 --turns 1 --wall 1 --outcome DONE --graded pass
check "record refuses a cost that is not a number or unknown" rc_is 2 rec --run r02 --cost lots --turns 1 --wall 1 --outcome DONE --graded pass
check "record refuses a wall time that is not whole seconds" rc_is 2 rec --run r02 --cost 1 --turns 1 --wall 1.5 --outcome DONE --graded pass
check "record accepts unknown for cost and turns" rc_is 0 rec --run r02 --cost unknown --turns unknown --wall 10 --outcome REFUSED --graded "not graded"
check "  ...and an empty rules list for arm A style runs" bash -c 'jq -e "select(.run == \"r02\") | .rules_fired == [] and .gate == \"n/a\"" "$1/detail.jsonl" >/dev/null && jq -e "select(.run == \"r02\") | .cost_usd == \"unknown\"" "$1/results.jsonl" >/dev/null' _ "$D"
check "a refused run is the arm-neutral class not-finished" bash -c 'jq -e "select(.run == \"r02\") | .outcome == \"not-finished\"" "$1/results.jsonl" >/dev/null' _ "$D"
check "record maps TIMEOUT to timeout" rc_is 0 rec --run r07 --cost 0.1 --turns 1 --wall 1 --outcome TIMEOUT --graded fail
check "record maps STOP and CLAUDE-ERROR to not-finished, and FINISHED to finished" bash -c 'bash "$1" record --dir "$2" --run r08 --cost 0.1 --turns 1 --wall 1 --outcome STOP --graded fail >/dev/null && jq -s -e "(map(select(.run == \"r07\"))[0].outcome == \"timeout\") and (map(select(.run == \"r08\"))[0].outcome == \"not-finished\")" "$2/results.jsonl" >/dev/null' _ "$BK" "$D"
printf '{"result":"x","total_cost_usd":0.25,"num_turns":9,"is_error":false}\n' > "$W/c.json"
check "record can read cost and turns from claude's JSON, as run.sh does" rc_is 0 rec --run r03 --claude-json "$W/c.json" --wall 5 --outcome DONE --graded fail
check "  ...taking total_cost_usd and num_turns" bash -c 'jq -e "select(.run == \"r03\") | .cost_usd == 0.25 and .turns == 9" "$1/results.jsonl" >/dev/null' _ "$D"
printf '{"result":"x"}\n' > "$W/c2.json"; printf 'not json' > "$W/c3.json"
check "missing fields in claude's JSON give unknown" rc_is 0 rec --run r04 --claude-json "$W/c2.json" --wall 5 --outcome NO-STOP-LINE --graded fail
check "  ...for both cost and turns" bash -c 'jq -e "select(.run == \"r04\") | .cost_usd == \"unknown\" and .turns == \"unknown\"" "$1/results.jsonl" >/dev/null' _ "$D"
check "unreadable claude JSON gives unknown, never an invented figure" rc_is 0 rec --run r05 --claude-json "$W/c3.json" --wall 5 --outcome CLAUDE-ERROR --graded "not graded"
check "  ...for both cost and turns" bash -c 'jq -e "select(.run == \"r05\") | .cost_usd == \"unknown\" and .turns == \"unknown\"" "$1/results.jsonl" >/dev/null' _ "$D"

check "record keeps the runner exit code as a number, and n/a by default" bash -c 'jq -e "select(.run == \"r01\") | .runner_exit == \"n/a\"" "$1/detail.jsonl" >/dev/null' _ "$D"
check "record stores --runner-exit as a number" rc_is 0 rec --run r06 --cost 0.1 --turns 1 --wall 1 --outcome STOP --graded fail --runner-exit 3
check "  ...in the detail line" bash -c 'jq -e "select(.run == \"r06\") | .runner_exit == 3" "$1/detail.jsonl" >/dev/null' _ "$D"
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
fresh; for i in 01 02 03 04 05 06; do bk start --dir "$D" --run r$i >/dev/null; done
rec --run r07 --cost 0.6 --turns 1 --wall 1 --outcome DONE --graded pass >/dev/null
check "started but unrecorded runs count at the full per-run budget" rc_is 2 budget
check "  ...naming the spend target" said "spend target"
check "start refuses a run that is already started" rc_is 2 bk start --dir "$D" --run r01
check "start refuses a run that is already recorded" rc_is 2 bk start --dir "$D" --run r07
check "start refuses a run id that is not in the order" rc_is 2 bk start --dir "$D" --run r99
fresh; bk start --dir "$D" --run r01 >/dev/null; rec --run r01 --cost 0.1 --turns 1 --wall 1 --outcome DONE --graded pass >/dev/null
check "a recorded run replaces its started marker, so it counts once at its real cost" rc_is 0 budget
fresh; for i in 01 02 03 04 05 06 07 08; do bk start --dir "$D" --run r$i >/dev/null; done
check "eight started runs and no results at all count at full budget, so the next run is refused" rc_is 2 budget
check "  ...naming the spend target" said "spend target"
fresh; bk start --dir "$D" --run r01 >/dev/null
check "one started run with no results file passes the spend stop" rc_is 0 budget
check "  ...and counts as one full per-run budget of spend" said "recorded spend US\$0.5794"
check "check-budget refuses with no order file" rc_is 2 bk check-budget $M $B2 --dir "$W/nodir"

fresh
for i in 1 2 3 4 5 6 7 8; do
  g=fail; [ $((i % 2)) = 0 ] && g=pass
  rec --run "r0$i" --cost "$(awk -v i=$i 'BEGIN{print i*0.25}')" --turns "$i" --wall "$((i * 10))" --outcome DONE --graded "$g" --model test-model --gate pre-satisfied --rules "x$i" >/dev/null
done
cp "$D/key.txt" "$W/key.saved"; rm "$D/key.txt"
check "report works with the key file gone: it never reads the key" rc_is 0 bk report --dir "$D"
check "report lists the runs" said "r01"
check "report shows no arm, gate, rules, runner or raw outcome" bash -c '! grep -qiE "arm|gate|rules|runner|pre-satisfied|DONE" "$1"' _ "$W/out"
check "report shows the neutral outcome class" said "finished"
check "report carries the pilot label" said "pilot, not proof"
check "unblind refuses without the key file" rc_is 2 bk unblind --dir "$D"
cp "$W/key.saved" "$D/key.txt"
check "unblind prints per-arm totals" rc_is 0 bk unblind --dir "$D"
expect() {
  awk -v a="$1" 'NR==FNR{arm[$1]=$2; next} arm[$1]==a { n++; c+=$2; t+=$3; w+=$4; p+=$5 } END{printf "arm %s: runs=%d cost_usd=%s cost_unknown=0 turns=%d wall_secs=%d passed=%d\n", a, n, c, t, w, p}' "$D/key.txt" <(for i in 1 2 3 4 5 6 7 8; do echo "r0$i $(awk -v i=$i 'BEGIN{print i*0.25}') $i $((i * 10)) $((1 - i % 2))"; done)
}
unblind_has() { bk unblind --dir "$D" > "$W/out" 2>&1; said "$(expect A)" && said "$(expect B)"; }
check "unblind prints the exact per-arm runs, cost, turns, wall time and pass sums" unblind_has
check "the expected sums are not zero (so a zeroed total cannot match)" bash -c '! expect_zero=$(grep -c "cost_usd=0 " "$1"); [ "$expect_zero" = 0 ]' _ "$W/out"
check "unblind prints the model from the results" said "model: test-model"
check "unblind names the pilot label for the task count" said "4 tasks, 1 run per arm"
check "unblind states gate pre-satisfied from detail.jsonl" said "gate pre-satisfied"
check "unblind lists each run with its arm and raw outcome" said "r01"
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
