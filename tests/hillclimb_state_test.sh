#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HC="$ROOT/capabilities/benchmark/hillclimb-state.sh"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh"
. "$ROOT/capabilities/_lib/spend.sh"
W=$(mktemp -d); W=$(cd "$W" && pwd -P); trap 'rm -rf "$W"' EXIT
H1=aaaaaaa; H2=bbbbbbb
hc() { bash "$HC" "$@" 2>"$W/err"; }
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>"$W/err"; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/err"; return 1; }; }
init() { hc init --dir "$1" --train "${2:-ET-1,ET-2}" --validation "${3:-ET-3}" --test "${4:-ET-4,ET-5}" --goal-target pass --reps 2 --harness-ref $H1 --instrument-ref $H2; }
rec() { local d="$1" r="$2" t="$3" k="$4" p="$5" c="$6"; hc record --dir "$d" --round "$r" --task "$t" --rep "$k" --pass "$p" --cost "$c" --secs 1.5 --harness-ref $H1; }
field() { hc score --dir "$1" --round "$2" "${@:4}" | awk -F': ' -v k="$3" '$1==k{print $2}'; }

D="$W/flow"
init "$D" >/dev/null
check "init creates the layout" bash -c '[ -f "$1/_state.json" ] && [ -f "$1/baseline/change.md" ] && [ -f "$1/baseline/results.jsonl" ] && [ -f "$1/baseline/summary.json" ]' _ "$D"
check "_state.json holds the sets, reps, goal and refs" jq -e '.current_round==0 and .reps==2 and .goal=={target:"pass",direction:"higher",hold:["cost_usd"]} and .train_ids==["ET-1","ET-2"] and .validation_ids==["ET-3"] and .test_ids==["ET-4","ET-5"] and .harness_ref=="aaaaaaa" and .instrument_ref=="bbbbbbb" and .best==null' "$D/_state.json"
check "init refuses a second run in the same dir" rc_is 2 init "$D"
check "init refuses overlapping sets" rc_is 2 init "$W/o1" ET-1,ET-2 ET-2 ET-4
check "init refuses a repeated id inside one set" rc_is 2 init "$W/o2" ET-1,ET-1 ET-3 ET-4
check "init refuses a bad id" rc_is 2 init "$W/o3" 'ET-1,../x'
check "init refuses a lower-case id" rc_is 2 init "$W/o4" et-1
check "init refuses a newline in an id" rc_is 2 init "$W/o5" $'ET-1\nET-2'
check "init refuses reps of zero" rc_is 2 hc init --dir "$W/o6" --train ET-1 --validation ET-2 --test ET-3 --goal-target pass --reps 0 --harness-ref $H1 --instrument-ref $H2
check "init refuses a bad ref" rc_is 2 hc init --dir "$W/o7" --train ET-1 --validation ET-2 --test ET-3 --goal-target pass --reps 1 --harness-ref 'zz' --instrument-ref $H2
check "a refused init leaves no dir behind" bash -c '[ ! -e "$1/o1" ] && [ ! -e "$1/o3" ]' _ "$W"

rec "$D" 0 ET-1 1 1 0.5; rec "$D" 0 ET-1 2 0 unknown
check "the row has the expected fields" jq -e -s 'length==2 and .[0]=={prompt_id:"ET-1",rep:1,grade:{pass:1},latency_s:1.5,cost_usd:0.5,harness_ref:"aaaaaaa"} and .[1].cost_usd=="unknown"' "$D/baseline/results.jsonl"
rec "$D" 1 ET-2 1 1 0.25
check "round 1 goes to v1 with a change.md" bash -c '[ -f "$1/v1/results.jsonl" ] && [ -f "$1/v1/change.md" ]' _ "$D"
check "record refuses a task outside the sets" rc_is 2 rec "$D" 0 ET-9 1 1 1
check "record refuses a bad pass" rc_is 2 rec "$D" 0 ET-1 1 2 1
check "record refuses a negative cost" rc_is 2 rec "$D" 0 ET-1 1 1 -1
check "record refuses a non-numeric round" rc_is 2 rec "$D" x ET-1 1 1 1
check "record refuses a non-numeric rep" rc_is 2 rec "$D" 0 ET-1 1.5 1 1
check "record refuses cost with an exponent" rc_is 2 rec "$D" 0 ET-1 1 1 1e9
check "record refuses a newline in the task" rc_is 2 rec "$D" 0 $'ET-1\n{"x":1}' 1 1 1
check "record refuses a newline in the ref" rc_is 2 hc record --dir "$D" --round 0 --task ET-1 --rep 1 --pass 1 --cost 1 --secs 1 --harness-ref $'aaaaaaa\n{}'
check "record refuses a control character in cost" rc_is 2 rec "$D" 0 ET-1 1 1 $'1\t2'
check "record refuses an unknown option" rc_is 2 hc record --dir "$D" --bogus 1
check "refused records add no row" bash -c '[ "$(wc -l < "$1/baseline/results.jsonl")" = 2 ]' _ "$D"

F="$W/fix"; init "$F" ET-1,ET-2 ET-3 ET-4,ET-5 >/dev/null
rec "$F" 0 ET-1 1 1 1; rec "$F" 0 ET-1 2 0 2; rec "$F" 0 ET-2 1 1 unknown; rec "$F" 0 ET-2 2 1 1
check "score: runs" [ "$(field "$F" 0 runs)" = 4 ]
check "score: passes" [ "$(field "$F" 0 passes)" = 3 ]
check "score: pass_rate is the mean of task means (0.5 and 1)" [ "$(field "$F" 0 pass_rate)" = 0.75 ]
check "score: unknown cost counts at the cap" [ "$(field "$F" 0 cost_usd)" = "$(awk -v c="$SPEND_RUN_CAP_USD" 'BEGIN{print 1+2+c+1}')" ]
check "score: cost_unknown_runs" [ "$(field "$F" 0 cost_unknown_runs)" = 1 ]
check "score --set train matches" [ "$(field "$F" 0 pass_rate --set train)" = 0.75 ]
check "score --set test counts tasks without rows as 0" [ "$(field "$F" 0 pass_rate --set test)" = 0 ]
check "score --set test has no runs" [ "$(field "$F" 0 runs --set test)" = 0 ]
check "score refuses an unknown set" rc_is 2 hc score --dir "$F" --round 0 --set holdout
check "score never reads summary.json" bash -c 'echo "{\"pass_rate\":9}" > "$1/baseline/summary.json"; [ "$(bash "$2" score --dir "$1" --round 0 | grep pass_rate)" = "pass_rate: 0.75" ]' _ "$F" "$HC"
check "score --write stores summary.json" bash -c 'bash "$2" score --dir "$1" --round 0 --write >/dev/null && jq -e ".pass_rate==0.75 and .runs==4" "$1/baseline/summary.json"' _ "$F" "$HC"
printf 'not json\n' >> "$F/baseline/results.jsonl"
check "score refuses an unreadable row" rc_is 2 hc score --dir "$F" --round 0
check "a missing round is refused" rc_is 2 hc score --dir "$F" --round 7

B="$W/best"; init "$B" ET-1 ET-2 ET-4,ET-5 >/dev/null
rec "$B" 0 ET-4 1 1 1; rec "$B" 0 ET-5 1 0 1
rec "$B" 1 ET-4 1 1 3; rec "$B" 1 ET-5 1 0 3
rec "$B" 2 ET-4 1 1 1; rec "$B" 2 ET-5 1 0 1
rec "$B" 3 ET-4 1 0 0.1; rec "$B" 3 ET-5 1 0 0.1
hc best --dir "$B" >/dev/null
check "best: equal scores and equal costs go to the earlier round" jq -e '.best=={round:0,test_score:0.5}' "$B/_state.json"
rec "$B" 4 ET-4 1 1 0.5; rec "$B" 4 ET-5 1 0 0.5
hc best --dir "$B" >/dev/null
check "best: a tie goes to the lower total cost" jq -e '.best.round==4' "$B/_state.json"
rec "$B" 5 ET-4 1 1 9; rec "$B" 5 ET-5 1 1 9
hc best --dir "$B" >/dev/null
check "best: a higher score beats a lower cost" jq -e '.best=={round:5,test_score:1}' "$B/_state.json"
check "best leaves the other state fields alone" jq -e '.reps==2 and .test_ids==["ET-4","ET-5"]' "$B/_state.json"
check "best refuses a flow with no results" rc_is 2 hc best --dir "$D/baseline"

S="$W/sym"; init "$S" >/dev/null; rec "$S" 0 ET-1 1 1 1
echo '{}' > "$W/elsewhere"
ln -s "$W/elsewhere" "$S/v1"; mkdir -p "$S/v2"; ln -s "$W/elsewhere" "$S/v2/results.jsonl"
check "record refuses a symlinked round dir" rc_is 2 rec "$S" 1 ET-1 1 1 1
check "record refuses a symlinked results.jsonl" rc_is 2 rec "$S" 2 ET-1 1 1 1
check "score refuses a symlinked results.jsonl" rc_is 2 hc score --dir "$S" --round 2
mv "$S/_state.json" "$S/real.json"; ln -s "$S/real.json" "$S/_state.json"
check "record refuses a symlinked _state.json" rc_is 2 rec "$S" 0 ET-1 2 1 1
check "best refuses a symlinked _state.json" rc_is 2 hc best --dir "$S"
ln -s "$S" "$W/linkdir"
check "score refuses a symlinked --dir" rc_is 2 hc score --dir "$W/linkdir" --round 0
check "init refuses a symlinked --dir" rc_is 2 init "$W/linkdir"
check "a symlink target is never written" [ "$(cat "$W/elsewhere")" = '{}' ]

N="$W/jail"; mkdir -p "$N"; before=$(find "$W" -mindepth 1 -not -path "$N/*" -newer "$HC" | sort | md5sum)
init "$N/flow" >/dev/null; rec "$N/flow" 0 ET-1 1 1 1; rec "$N/flow" 2 ET-4 1 1 1; hc score --dir "$N/flow" --round 0 --write >/dev/null; hc best --dir "$N/flow" >/dev/null
check "nothing is written outside --dir" bash -c '[ -z "$(find "$1" -mindepth 1 -maxdepth 1 -not -name flow)" ] && ! find "$1/flow" -name "*.??????" -type f | grep -q .' _ "$N"
check "the script makes no network or model call" bash -c '! grep -Eq "curl|wget|claude |ssh|git (fetch|pull|push|clone)" "$1"' _ "$HC"

seed_rng 20261217
cases=40; order_bad=0; cost_bad=0
P="$W/prop"
gen_rows() {
  local n=$((RANDOM % 12 + 1)) i c
  for ((i=0; i<n; i++)); do
    case $((RANDOM % 3)) in 0) c=unknown ;; *) c="$((RANDOM % 4)).$((RANDOM % 100))" ;; esac
    printf 'ET-%d %d %d %s\n' $((RANDOM % 5 + 1)) $((RANDOM % 3 + 1)) $((RANDOM % 2)) "$c"
  done
}
load() { local t k p c; init "$1" ET-1,ET-2 ET-3 ET-4,ET-5 >/dev/null; while read -r t k p c; do rec "$1" 0 "$t" "$k" "$p" "$c" || return 1; done; }
for ((i=0; i<cases; i++)); do
  rm -rf "$P"; rows=$(gen_rows)
  load "$P" <<<"$rows"
  a=$(hc score --dir "$P" --round 0)
  shuf=$(awk 'BEGIN{srand('"$RANDOM"')}{print rand() "\t" $0}' <<<"$rows" | sort | cut -f2-)
  rm -rf "$P"; load "$P" <<<"$shuf"
  [ "$(hc score --dir "$P" --round 0)" = "$a" ] || order_bad=$((order_bad+1))
  known=$(awk '$4!="unknown"' <<<"$rows" | head -1)
  if [ -n "$known" ]; then
    swapped=$(awk -v t="$known" 'BEGIN{split(t,f," ")} !d && $1==f[1] && $2==f[2] && $3==f[3] && $4==f[4] {$4="unknown"; d=1} {print}' <<<"$rows")
    rm -rf "$P"; load "$P" <<<"$swapped"
    awk -v a="$(awk -F': ' '$1=="cost_usd"{print $2}' <<<"$a")" -v b="$(field "$P" 0 cost_usd)" 'BEGIN{exit !(b >= a)}' || cost_bad=$((cost_bad+1))
  fi
done
check "property ($cases cases): the headline score is the same for any row order" [ "$order_bad" = 0 ]
check "property ($cases cases): replacing a known cost with unknown never lowers the total cost" [ "$cost_bad" = 0 ]

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
