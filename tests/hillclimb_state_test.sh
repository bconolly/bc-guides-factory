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
jqe() { jq -e "$@" >/dev/null; }
field() { hc score --dir "$1" --round "$2" "${@:4}" | awk -F': ' -v k="$3" '$1==k{print $2}'; }

D="$W/flow"
init "$D" >/dev/null
check "init creates the layout" bash -c '[ -f "$1/_state.json" ] && [ -f "$1/baseline/change.md" ] && [ -f "$1/baseline/results.jsonl" ] && [ -f "$1/baseline/summary.json" ]' _ "$D"
check "_state.json holds the sets, reps, goal and refs" jqe '.current_round==0 and .reps==2 and .goal=={target:"pass",direction:"higher",hold:["cost_usd"]} and .train_ids==["ET-1","ET-2"] and .validation_ids==["ET-3"] and .test_ids==["ET-4","ET-5"] and .harness_ref=="aaaaaaa" and .instrument_ref=="bbbbbbb" and .best==null' "$D/_state.json"
check "init refuses a second run in the same dir" rc_is 2 init "$D"
check "init refuses overlapping sets" rc_is 2 init "$W/o1" ET-1,ET-2 ET-2 ET-4
check "init refuses a repeated id inside one set" rc_is 2 init "$W/o2" ET-1,ET-1 ET-3 ET-4
check "init refuses a bad id" rc_is 2 init "$W/o3" 'ET-1,../x'
check "init refuses a lower-case id" rc_is 2 init "$W/o4" et-1
check "init refuses a newline in an id" rc_is 2 init "$W/o5" $'ET-1\nET-2'
check "init refuses reps of zero" rc_is 2 hc init --dir "$W/o6" --train ET-1 --validation ET-2 --test ET-3 --goal-target pass --reps 0 --harness-ref $H1 --instrument-ref $H2
check "init refuses a bad ref" rc_is 2 hc init --dir "$W/o7" --train ET-1 --validation ET-2 --test ET-3 --goal-target pass --reps 1 --harness-ref 'zz' --instrument-ref $H2
check "a refused init leaves no dir behind" bash -c '[ ! -e "$1/o1" ] && [ ! -e "$1/o3" ]' _ "$W"

for tag in apos subst; do
  if [ "$tag" = apos ]; then Q="$W/John's runs"; else Q="$W/x'\$(touch $W/PWNED)'"; fi
  rm -f "$W/PWNED"
  check "[$tag] init exits 0 and prints no shell error" bash -c '. "$1"; init "$2" >/dev/null && [ ! -s "$3/err" ]' _ <(declare -f hc init; echo "HC=$HC W=$W H1=$H1 H2=$H2") "$Q" "$W"
  check "[$tag] record, best and score --write succeed" bash -c '. "$1"; rec "$2" 0 ET-1 1 1 0.5 && hc best --dir "$2" --round 0 >/dev/null; hc score --dir "$2" --round 0 --write >/dev/null' _ <(declare -f hc init rec; echo "HC=$HC W=$W H1=$H1 H2=$H2") "$Q"
  check "[$tag] the embedded command did not run" [ ! -e "$W/PWNED" ]
  check "[$tag] no lock is left behind" bash -c '[ -f "$1/_state.json" ] && [ ! -e "$1/_state.json.lock" ]' _ "$Q"
done


rec "$D" 0 ET-1 1 1 0.5; rec "$D" 0 ET-1 2 0 unknown
check "the row has the expected fields" jqe -s 'length==2 and .[0]=={prompt_id:"ET-1",rep:1,grade:{pass:1},latency_s:1.5,cost_usd:0.5,harness_ref:"aaaaaaa"} and .[1].cost_usd=="unknown"' "$D/baseline/results.jsonl"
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

check "record refuses rep 0" rc_is 2 rec "$D" 0 ET-1 0 1 1
check "record refuses a rep above the flow's reps" rc_is 2 rec "$D" 0 ET-1 3 1 1
check "record refuses a duplicate round, task and rep" rc_is 2 rec "$D" 0 ET-1 1 0 1
check "a refused duplicate adds no row" bash -c '[ "$(wc -l < "$1/baseline/results.jsonl")" = 2 ]' _ "$D"
check "the same task and rep is fine in another round" rc_is 0 rec "$D" 1 ET-1 1 1 1
check "record leaves no lock behind" bash -c '[ ! -e "$1/_state.json.lock" ]' _ "$D"
mkdir "$D/_state.json.lock"
check "record refuses while the flow is locked" rc_is 2 rec "$D" 1 ET-1 2 1 1
rmdir "$D/_state.json.lock"
check "record sets current_round to the highest round" jqe '.current_round==1' "$D/_state.json"
rec "$D" 3 ET-1 1 1 1; rec "$D" 2 ET-1 1 1 1
check "a lower round never lowers current_round" jqe '.current_round==3' "$D/_state.json"
mkdir -p "$D/v4/summary.json"
check "score --write refuses a directory in place of summary.json" bash -c 'mkdir -p "$1/v4"; : > "$1/v4/results.jsonl"; ! bash "$2" score --dir "$1" --round 4 --write >/dev/null 2>&1 && [ -z "$(ls -A "$1/v4/summary.json")" ]' _ "$D" "$HC"
rm -rf "$D/v4"
check "best leaves no lock behind" bash -c '[ ! -e "$1/_state.json.lock" ]' _ "$D"
rec "$D" 0 ET-4 1 1 0.5
hc best --dir "$D" >/dev/null
check "best leaves no lock behind after a run" bash -c '[ ! -e "$1/_state.json.lock" ]' _ "$D"
mkdir "$D/_state.json.lock"
check "best refuses while the flow is locked" bash -c '! bash "$2" best --dir "$1" 2>&1 | grep -q "^{" && bash "$2" best --dir "$1" 2>&1 | grep -q locked' _ "$D" "$HC"
check "score --write refuses while the flow is locked" rc_is 2 hc score --dir "$D" --round 0 --write
rmdir "$D/_state.json.lock"
check "score --write leaves no lock behind" bash -c 'bash "$2" score --dir "$1" --round 0 --write >/dev/null && [ ! -e "$1/_state.json.lock" ]' _ "$D" "$HC"
check "init leaves no lock behind" bash -c '[ ! -e "$1/_state.json.lock" ]' _ "$D"

F="$W/fix"; init "$F" ET-1,ET-2 ET-3 ET-4,ET-5 >/dev/null
rec "$F" 0 ET-1 1 1 1; rec "$F" 0 ET-1 2 0 2; rec "$F" 0 ET-2 1 1 unknown; rec "$F" 0 ET-2 2 1 1
check "score: runs" [ "$(field "$F" 0 runs)" = 4 ]
check "score: passes" [ "$(field "$F" 0 passes)" = 3 ]
check "score: pass_rate is passes over runs (3 of 4)" [ "$(field "$F" 0 pass_rate)" = 0.75 ]
check "score: unknown cost counts at the cap" [ "$(field "$F" 0 cost_usd)" = "$(awk -v c="$SPEND_RUN_CAP_USD" 'BEGIN{print 1+2+c+1}')" ]
check "score: cost_unknown_runs" [ "$(field "$F" 0 cost_unknown_runs)" = 1 ]
check "score --set train matches" [ "$(field "$F" 0 pass_rate --set train)" = 0.75 ]
check "score --set test with no runs has pass_rate 0" [ "$(field "$F" 0 pass_rate --set test)" = 0 ]
check "score --set test counts tasks without runs on their own line" [ "$(field "$F" 0 tasks_without_runs --set test)" = 2 ]
U="$W/uneven"; init "$U" ET-1 ET-2 ET-4,ET-5 >/dev/null
rec "$U" 0 ET-4 1 1 1; rec "$U" 0 ET-4 2 1 1; rec "$U" 0 ET-5 1 0 1
check "score --set test: uneven reps give passes over runs (2/3), not the mean of task means" [ "$(field "$U" 0 pass_rate --set test)" = 0.666667 ]
check "score --set test: tasks_without_runs is 0 when every task ran" [ "$(field "$U" 0 tasks_without_runs --set test)" = 0 ]
rec "$U" 0 ET-1 1 1 1
check "score --set test ignores rows of other sets" [ "$(field "$U" 0 runs --set test)" = 3 ]
printf '{"prompt_id":"ET-4","rep":9,"grade":{"pass":1}}\n' >> "$U/baseline/results.jsonl"
check "a hand-appended row without cost_usd counts at the cap" [ "$(field "$U" 0 cost_unknown_runs)" = 1 ]
check "a hand-appended row without cost_usd adds the cap to the cost" [ "$(field "$U" 0 cost_usd)" = "$(awk -v c="$SPEND_RUN_CAP_USD" 'BEGIN{print 4+c}')" ]
check "score --set test has no runs" [ "$(field "$F" 0 runs --set test)" = 0 ]
check "score refuses an unknown set" rc_is 2 hc score --dir "$F" --round 0 --set holdout
check "score never reads summary.json" bash -c 'echo "{\"pass_rate\":9}" > "$1/baseline/summary.json"; [ "$(bash "$2" score --dir "$1" --round 0 | grep pass_rate)" = "pass_rate: 0.75" ]' _ "$F" "$HC"
check "score --write stores summary.json" bash -c 'bash "$2" score --dir "$1" --round 0 --write >/dev/null && jq -e ".pass_rate==0.75 and .runs==4" "$1/baseline/summary.json" >/dev/null' _ "$F" "$HC"
printf 'not json\n' >> "$F/baseline/results.jsonl"
check "score refuses an unreadable row" rc_is 2 hc score --dir "$F" --round 0
check "a missing round is refused" rc_is 2 hc score --dir "$F" --round 7

B="$W/best"; init "$B" ET-1 ET-2 ET-4,ET-5 >/dev/null
rec "$B" 0 ET-4 1 1 1; rec "$B" 0 ET-5 1 0 1
rec "$B" 1 ET-4 1 1 3; rec "$B" 1 ET-5 1 0 3
rec "$B" 2 ET-4 1 1 1; rec "$B" 2 ET-5 1 0 1
rec "$B" 3 ET-4 1 0 0.1; rec "$B" 3 ET-5 1 0 0.1
hc best --dir "$B" >/dev/null
check "best: equal scores and equal costs go to the earlier round" jqe '.best=={round:0,test_score:0.5}' "$B/_state.json"
rec "$B" 4 ET-4 1 1 0.5; rec "$B" 4 ET-5 1 0 0.5
hc best --dir "$B" >/dev/null
check "best: a tie goes to the lower total cost" jqe '.best.round==4' "$B/_state.json"
rec "$B" 5 ET-4 1 1 9; rec "$B" 5 ET-5 1 1 9
hc best --dir "$B" >/dev/null
check "best: a higher score beats a lower cost" jqe '.best=={round:5,test_score:1}' "$B/_state.json"
check "best leaves the other state fields alone" jqe '.reps==2 and .test_ids==["ET-4","ET-5"]' "$B/_state.json"
V="$W/vbest"; init "$V" ET-1 ET-2 ET-4,ET-5 >/dev/null
rec "$V" 0 ET-4 1 0 1
rec "$V" 1 ET-1 1 1 0
hc best --dir "$V" >/dev/null
check "best skips a round with no test runs" jqe '.best.round==0' "$V/_state.json"
check "best breaks a score tie on cost per run" bash -c '
  . "$1/tests/_lib.sh"; W="$2"; HC="$3"
  bash "$HC" init --dir "$W/cpr" --train ET-1 --validation ET-2 --test ET-4,ET-5 --goal-target pass --reps 2 --harness-ref aaaaaaa --instrument-ref bbbbbbb 2>/dev/null
  r() { bash "$HC" record --dir "$W/cpr" --round "$1" --task "$2" --rep "$3" --pass 1 --cost "$4" --secs 1 --harness-ref aaaaaaa; }
  r 0 ET-4 1 3; r 1 ET-4 1 1; r 1 ET-4 2 1; r 1 ET-5 1 1
  bash "$HC" best --dir "$W/cpr" >/dev/null && jq -e ".best.round==1" "$W/cpr/_state.json" >/dev/null' _ "$ROOT" "$W" "$HC"
G="$W/vname"; init "$G" ET-1 ET-2 ET-4,ET-5 >/dev/null
mkdir -p "$G/v01" "$G/v0"; echo '{"prompt_id":"ET-4","rep":1,"grade":{"pass":1},"cost_usd":1}' | tee "$G/v01/results.jsonl" > "$G/v0/results.jsonl"
check "best ignores v0 and v01 and finds no round" rc_is 2 hc best --dir "$G"
rec "$G" 0 ET-4 1 0 1
check "best with only a baseline ignores v0 and v01" bash -c 'bash "$1" best --dir "$2" >/dev/null 2>&1 && jq -e ".best.round==0 and .best.test_score==0" "$2/_state.json" >/dev/null' _ "$HC" "$G"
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
check "score refuses a symlinked --dir with a trailing slash" rc_is 2 hc score --dir "$W/linkdir/" --round 0
check "score refuses a symlinked --dir with many trailing slashes" rc_is 2 hc score --dir "$W/linkdir///" --round 0
check "record refuses a symlinked --dir with a trailing slash" rc_is 2 rec "$W/linkdir/" 0 ET-1 2 1 1
check "best refuses a symlinked --dir with a trailing slash" rc_is 2 hc best --dir "$W/linkdir/"
check "init refuses a symlinked --dir with a trailing slash" rc_is 2 init "$W/linkdir/"
check "a symlink target is never written" [ "$(cat "$W/elsewhere")" = '{}' ]

N="$W/jail"; mkdir -p "$N"; before=$(find "$W" -mindepth 1 -not -path "$N/*" -newer "$HC" | sort | md5sum)
init "$N/flow" >/dev/null; rec "$N/flow" 0 ET-1 1 1 1; rec "$N/flow" 2 ET-4 1 1 1; hc score --dir "$N/flow" --round 0 --write >/dev/null; hc best --dir "$N/flow" >/dev/null
check "nothing is written outside --dir" bash -c '[ -z "$(find "$1" -mindepth 1 -maxdepth 1 -not -name flow)" ] && ! find "$1/flow" -name "*.??????" -type f | grep -q .' _ "$N"
check "the script makes no network or model call" bash -c '! grep -Eq "curl|wget|claude |ssh|git (fetch|pull|push|clone)" "$1"' _ "$HC"

seed_rng 20261217
cases=40; order_bad=0; cost_bad=0; delta_bad=0
P="$W/prop"
gen_rows() {
  local t k c any=0
  for t in 1 2 3 4 5; do for k in 1 2; do
    [ $((RANDOM % 2)) = 0 ] || continue
    any=1
    case $((RANDOM % 3)) in 0) c=unknown ;; *) c="$((RANDOM % 8)).$((RANDOM % 100))" ;; esac
    printf 'ET-%d %d %d %s\n' "$t" "$k" $((RANDOM % 2)) "$c"
  done; done
  [ "$any" = 1 ] || echo "ET-1 1 1 0.5"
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
    ca=$(awk -F': ' '$1=="cost_usd"{print $2}' <<<"$a"); cb=$(field "$P" 0 cost_usd); ck=$(awk '{print $4}' <<<"$known")
    awk -v a="$ca" -v b="$cb" -v c="$ck" -v cap="$SPEND_RUN_CAP_USD" 'BEGIN{exit !(c > cap || b >= a)}' || cost_bad=$((cost_bad+1))
    awk -v a="$ca" -v b="$cb" -v c="$ck" -v cap="$SPEND_RUN_CAP_USD" 'BEGIN{d = b - a - (cap - c); exit !(d < 0.0001 && d > -0.0001)}' || delta_bad=$((delta_bad+1))
  fi
done
check "property ($cases cases): the headline score is the same for any row order" [ "$order_bad" = 0 ]
check "property ($cases cases): replacing a known cost at or under the cap with unknown never lowers the total cost" [ "$cost_bad" = 0 ]
check "property ($cases cases): replacing a known cost with unknown changes the total by exactly the cap minus that cost" [ "$delta_bad" = 0 ]

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
