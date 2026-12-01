#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
manifest="$HERE/tasks.txt"; ceiling=10; rate=1.51; seed=""; dir=""; run=""; cost=""; turns=""; wall=""
outcome=""; graded=""; rules=""; gate="n/a"; cjson=""; runner_exit="n/a"; model="unknown"; tasks=()
CEILING_MAX=10; RATE_MIN=1.2; RATE_MAX=2.0

die() { echo "refused: $1" >&2; exit 2; }
num() { [[ "$1" =~ ^[0-9]+(\.[0-9]+)?$ ]]; }
int() { [[ "$1" =~ ^[0-9]+$ ]]; }
word() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9\ ._/-]{0,39}$ ]]; }

parse_opts() {
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || die "$1 needs a value"
    case "$1" in
      --manifest) manifest="$2" ;; --ceiling-aud) ceiling="$2" ;; --rate) rate="$2" ;; --seed) seed="$2" ;;
      --dir) dir="$2" ;; --run) run="$2" ;; --cost) cost="$2" ;; --turns) turns="$2" ;; --wall) wall="$2" ;;
      --outcome) outcome="$2" ;; --graded) graded="$2" ;; --rules) rules="$2" ;; --gate) gate="$2" ;;
      --claude-json) cjson="$2" ;; --runner-exit) runner_exit="$2" ;; --model) model="$2" ;;
      *) die "unknown option $1" ;;
    esac
    shift 2
  done
}

load_tasks() {
  [ -f "$manifest" ] || die "no manifest at $manifest"
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in task=*) tasks+=("${line#task=}") ;; esac
  done < "$manifest"
  local t
  for t in "${tasks[@]}"; do
    [[ "$t" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "task name is not a plain lower-case slug: $t"
  done
  [ "${#tasks[@]}" -gt 0 ] || die "the manifest lists no tasks"
}

figures() {
  num "$ceiling" || die "--ceiling-aud must be a number"
  num "$rate" || die "--rate must be a number"
  awk -v c="$ceiling" -v m="$CEILING_MAX" 'BEGIN{exit !(c>0 && c<=m)}' || die "--ceiling-aud must be above 0 and at most A\$$CEILING_MAX"
  awk -v r="$rate" -v lo="$RATE_MIN" -v hi="$RATE_MAX" 'BEGIN{exit !(r>=lo && r<=hi)}' || die "--rate must be from $RATE_MIN to $RATE_MAX A\$ per US\$"
  load_tasks
  read -r total_x target_x per_x < <(awk -v c="$ceiling" -v r="$rate" -v n="${#tasks[@]}" 'BEGIN{t=c/r; g=t*0.7; printf "%.10f %.10f %.10f\n", t, g, g/(n*2)}')
}

show() { awk -v x="$1" 'BEGIN{s=sprintf("%.4f", int(x*10000+0.000001)/10000); sub(/0+$/,"",s); sub(/\.$/,"",s); print s}'; }

cmd_plan() {
  figures
  echo "ceiling_aud=$ceiling"; echo "rate_aud_per_usd=$rate"
  echo "total_usd=$(show "$total_x")"; echo "spend_target_usd=$(show "$target_x")"
  echo "per_run_budget_usd=$(show "$per_x")"; echo "runs=$(( ${#tasks[@]} * 2 ))"
}

cmd_shuffle() {
  int "$seed" || die "--seed must be a whole number"
  [ -n "$dir" ] || die "--dir is required"
  load_tasks
  [ ! -e "$dir/order.txt" ] && [ ! -e "$dir/key.txt" ] || die "$dir already holds an order or a key"
  mkdir -p "$dir"
  local t
  for t in "${tasks[@]}"; do printf '%s A\n%s B\n' "$t" "$t"; done | (umask 077; awk -v seed="$seed" '
    { item[NR] = $0 }
    END {
      s = (seed % 2147483646) + 1
      for (i = NR; i > 1; i--) { s = (s * 48271) % 2147483647; j = (s % i) + 1; t = item[i]; item[i] = item[j]; item[j] = t }
      for (i = 1; i <= NR; i++) printf "r%02d %s\n", i, item[i]
    }' > "$dir/.shuffled")
  awk '{print $1, $2}' "$dir/.shuffled" > "$dir/order.txt"
  (umask 077; awk '{print $1, $3}' "$dir/.shuffled" > "$dir/key.txt")
  rm -f "$dir/.shuffled"
  echo "wrote $dir/order.txt (run and task) and $dir/key.txt (run and arm, do not read until unblind)"
}

claude_field() {
  local v
  v=$(jq -r "$2 // \"unknown\"" "$1" 2>/dev/null || echo unknown)
  if num "$v"; then echo "$v"; else echo unknown; fi
}

cmd_record() {
  [ -f "$dir/order.txt" ] || die "no order.txt in $dir"
  local task
  task=$(awk -v r="$run" '$1 == r {print $2}' "$dir/order.txt")
  [ -n "$task" ] || die "run id is not in order.txt: $run"
  if [ -f "$dir/results.jsonl" ] && jq -e --arg r "$run" 'select(.run == $r)' "$dir/results.jsonl" >/dev/null 2>&1; then die "run $run is already recorded"; fi
  if [ -n "$cjson" ]; then
    [ -z "$cost$turns" ] || die "use --claude-json or --cost and --turns, not both"
    cost=$(claude_field "$cjson" .total_cost_usd); turns=$(claude_field "$cjson" .num_turns)
    int "$turns" || turns=unknown
  fi
  { num "$cost" || [ "$cost" = unknown ]; } || die "--cost must be a number or unknown"
  { int "$turns" || [ "$turns" = unknown ]; } || die "--turns must be a whole number or unknown"
  int "$wall" || die "--wall must be whole seconds"
  word "$outcome" || die "--outcome is missing or has odd characters"
  word "$graded" || die "--graded is missing or has odd characters"
  word "$gate" || die "--gate has odd characters"
  word "$runner_exit" || die "--runner-exit has odd characters"
  [[ -z "$rules" || "$rules" =~ ^[A-Za-z0-9._:,\ -]+$ ]] || die "--rules has odd characters"
  [[ "$model" =~ ^[A-Za-z0-9._:-]+$ ]] || die "--model has odd characters"
  local class=not-finished
  case "$outcome" in DONE|FINISHED) class=finished ;; TIMEOUT) class=timeout ;; esac
  jq -nc --arg run "$run" --arg task "$task" --arg model "$model" --arg class "$class" --arg cost "$cost" --arg turns "$turns" --argjson wall "$wall" \
    --arg graded "$graded" \
    '{run:$run, task:$task, model:$model, cost_usd:(try ($cost|tonumber) catch "unknown"), turns:(try ($turns|tonumber) catch "unknown"),
      wall_secs:$wall, outcome:$class, graded:$graded}' >> "$dir/results.jsonl"
  (umask 077; jq -nc --arg run "$run" --arg raw "$outcome" --arg rules "$rules" --arg gate "$gate" --arg rexit "$runner_exit" \
    '{run:$run, outcome_raw:$raw, gate:$gate, rules_fired:($rules|split(",")|map(select(length>0))), runner_exit:(try ($rexit|tonumber) catch $rexit)}' \
    >> "$dir/detail.jsonl")
  echo "recorded $run"
}

cmd_start() {
  [ -f "$dir/order.txt" ] || die "no order.txt in $dir"
  awk -v r="$run" '$1 == r {found = 1} END {exit !found}' "$dir/order.txt" || die "run id is not in order.txt: $run"
  if [ -f "$dir/results.jsonl" ] && jq -e --arg r "$run" 'select(.run == $r)' "$dir/results.jsonl" >/dev/null 2>&1; then die "run $run is already recorded"; fi
  if [ -f "$dir/started.txt" ] && grep -qx -- "$run" "$dir/started.txt"; then die "run $run was already started"; fi
  echo "$run" >> "$dir/started.txt"
  echo "started $run"
}

cmd_check_budget() {
  figures
  [ -f "$dir/order.txt" ] || die "no order.txt in $dir"
  local spent=0
  if [ -f "$dir/results.jsonl" ]; then
    spent=$(jq -s --argjson pr "$per_x" 'map(if (.cost_usd|type) == "number" then .cost_usd else $pr end) | add // 0' "$dir/results.jsonl")
  fi
  if [ -f "$dir/started.txt" ]; then
    local open
    local done_ids=""
    [ ! -f "$dir/results.jsonl" ] || done_ids=$(jq -r '.run' "$dir/results.jsonl" 2>/dev/null || true)
    open=$(awk -v done="$done_ids" 'BEGIN {n = split(done, a, "\n"); for (i = 1; i <= n; i++) seen[a[i]] = 1} !($1 in seen)' "$dir/started.txt" | wc -l | tr -d ' ')
    spent=$(awk -v s="$spent" -v n="$open" -v p="$per_x" 'BEGIN{printf "%.10f", s + n * p}')
  fi
  if awk -v s="$spent" -v r="$rate" -v c="$ceiling" 'BEGIN{exit !(s*r > c)}'; then
    die "recorded spend US\$$(show "$spent") is past the A\$$ceiling ceiling"
  fi
  if awk -v s="$spent" -v p="$per_x" -v t="$target_x" 'BEGIN{exit !(s+p > t+0.0000001)}'; then
    die "recorded spend US\$$(show "$spent") plus this run's budget US\$$(show "$per_x") would pass the spend target US\$$(show "$target_x")"
  fi
  echo "ok: recorded spend US\$$(show "$spent"), this run's budget US\$$(show "$per_x"), spend target US\$$(show "$target_x")"
}

task_count() { awk '{print $2}' "$dir/order.txt" | sort -u | wc -l | tr -d ' '; }

cmd_report() {
  [ -f "$dir/results.jsonl" ] || die "no results.jsonl in $dir"
  echo "run task cost_usd turns wall_secs outcome graded"
  jq -r '[.run, .task, .cost_usd, .turns, .wall_secs, (.outcome|gsub(" ";"_")), (.graded|gsub(" ";"_"))] | join(" ")' "$dir/results.jsonl" | sort
  echo "pilot, not proof: $(task_count) tasks, 1 run per condition, read blind"
}

cmd_unblind() {
  [ -f "$dir/key.txt" ] || die "no key.txt in $dir"
  [ -f "$dir/results.jsonl" ] || die "no results.jsonl in $dir"
  local a ids
  for a in A B; do
    ids=$(awk -v a="$a" '$2 == a {print $1}' "$dir/key.txt")
    jq -rs --arg ids "$ids" --arg a "$a" '($ids | split("\n")) as $i | map(select(.run as $r | $i | index($r))) as $m
      | "arm \($a): runs=\($m|length) cost_usd=\($m|map(select(.cost_usd|type == "number").cost_usd)|add // 0) cost_unknown=\($m|map(select(.cost_usd|type != "number"))|length) turns=\($m|map(select(.turns|type == "number").turns)|add // 0) wall_secs=\($m|map(.wall_secs)|add // 0) passed=\($m|map(select(.graded == "pass"))|length)"' "$dir/results.jsonl"
  done
  echo "pilot, not proof: $(task_count) tasks, 1 run per arm"
  echo "model: $(jq -rs 'map(.model) | unique | join(",") | if . == "" then "unknown" else . end' "$dir/results.jsonl")"
  if [ -f "$dir/detail.jsonl" ]; then
    jq -r --rawfile key "$dir/key.txt" '($key | split("\n") | map(select(length > 0) | split(" ") | {(.[0]): .[1]}) | add) as $k | "\(.run) \($k[.run]) \(.outcome_raw) exit=\(.runner_exit) gate=\(.gate) rules=\(.rules_fired | join(","))"' "$dir/detail.jsonl" | sort
    if jq -e 'select(.gate == "pre-satisfied")' "$dir/detail.jsonl" >/dev/null 2>&1; then
      echo "gate pre-satisfied: arm B plans were pre-approved from a fixed template, so this is not a test of the human gate"
    fi
  fi
}

[ $# -ge 1 ] || die "usage: bookkeeping.sh plan | shuffle | record | start | check-budget | report | unblind [options]"
sub="$1"; shift
case "$sub" in plan|shuffle|record|start|check-budget|report|unblind) ;; *) die "unknown subcommand: $sub" ;; esac
parse_opts "$@"
case "$sub" in
  plan) cmd_plan ;; shuffle) cmd_shuffle ;; record) cmd_record ;; start) cmd_start ;;
  check-budget) cmd_check_budget ;; report) cmd_report ;; unblind) cmd_unblind ;;
esac
