#!/usr/bin/env bash
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../_lib/measures.sh"
. "$HERE/../_lib/spend.sh"

usage() {
  echo "usage: hillclimb-state.sh init   --dir D --train IDS --validation IDS --test IDS --goal-target pass --reps N --harness-ref SHA --instrument-ref SHA" >&2
  echo "       hillclimb-state.sh record --dir D --round N --task ET-n --rep K --pass 0|1 --cost X|unknown --secs S --harness-ref SHA" >&2
  echo "       hillclimb-state.sh score  --dir D --round N [--set test|train|validation] [--write]" >&2
  echo "       hillclimb-state.sh best   --dir D" >&2
  echo "  IDS is a comma list of ET-<n> ids; the three sets must not overlap. Round 0 is baseline/, round N is vN/." >&2
  echo "  Layout: _state.json, and per round change.md, results.jsonl (one row per task run), summary.json." >&2
  echo "  score recomputes from results.jsonl alone, so the order of rows does not matter: runs, passes," >&2
  echo "  pass_rate (passes over runs, over the rows of the set with --set; 0 when there are no runs), tasks_without_runs" >&2
  echo "  (with --set, how many tasks of the set have no rows; 0 otherwise)," >&2
  echo "  cost_usd (a missing, unknown or unreadable cost counts at the per-run cap of $SPEND_RUN_CAP_USD) and cost_unknown_runs." >&2
  echo "  --write also stores that result as the round's summary.json. best picks, among rounds with test runs, the highest" >&2
  echo "  test pass_rate, then the lower cost per run, then the earlier round, and stores it as best in _state.json." >&2
  echo "  Writes only under --dir, through a temp file and mv, and refuses symbolic links. No network or model call." >&2
  exit 2
}

die() { echo "hillclimb-state.sh: $*" >&2; exit 2; }

plain_file() { [ -f "$1" ] && [ ! -L "$1" ] || die "$1 is missing, not a regular file or a symbolic link"; }
plain_dir() { [ -d "$1" ] && [ ! -L "$1" ] || die "$1 is missing, not a directory or a symbolic link"; }

atomic_write() {
  local tmp
  [ ! -L "$1" ] || die "$1 is a symbolic link"
  tmp=$(spend_mktemp "$1") || die "cannot write $1"
  if cat > "$tmp" && spend_swap "$tmp" "$1"; then return 0; fi
  rm -f -- "$tmp"
  die "cannot write $1"
}

flow_lock() {
  FLOW_STATE="$1/_state.json"
  spend_lock "$FLOW_STATE" || exit 2
  trap 'spend_unlock "$FLOW_STATE"' EXIT
}

need_int() { spend_int "$2" && [ "${#2}" -le 9 ] || die "$1 must be a whole number"; }
need_ref() { [[ "$2" =~ ^[0-9a-fA-F]{7,64}$ ]] || die "$1 must be a hex commit id"; }
need_task() { [[ "$1" =~ $EVAL_TASK_RE ]] || die "bad task id: $1"; }

round_dir() {
  spend_int "$2" && [ "${#2}" -le 9 ] || { echo "hillclimb-state.sh: round must be a whole number" >&2; return 2; }
  if [ "$((10#$2))" -eq 0 ]; then echo "$1/baseline"; else echo "$1/v$((10#$2))"; fi
}

ids_json() {
  local id out=()
  if [ -n "$1" ]; then
    IFS=, read -ra out <<<"$1"
    for id in "${out[@]}"; do need_task "$id"; done
  fi
  printf '%s\n' "${out[@]}" | jq -R . | jq -s .
}

parse_opts() {
  local k
  declare -gA O=()
  while [ $# -gt 0 ]; do
    k="${1#--}"
    case "$1" in
      --write) O[write]=1; shift; continue ;;
      --dir|--train|--validation|--test|--goal-target|--reps|--harness-ref|--instrument-ref|--round|--task|--rep|--pass|--cost|--secs|--set) ;;
      *) usage ;;
    esac
    [ $# -ge 2 ] || usage
    [[ "$2" != *[[:cntrl:]]* ]] || die "$1 has a control character"
    O[$k]="$2"; shift 2
  done
  while [[ "${O[dir]:-}" == ?*/ ]]; do O[dir]="${O[dir]%/}"; done
  [ -n "${O[dir]:-}" ] || usage
}

cmd_init() {
  local sets t reps
  for t in dir train validation test goal-target reps harness-ref instrument-ref; do [ -n "${O[$t]+x}" ] || usage; done
  [ "${O[goal-target]}" = pass ] || die "goal-target must be pass"
  need_int reps "${O[reps]}"; reps=$((10#${O[reps]}))
  [ "$reps" -gt 0 ] || die "reps must be above zero"
  need_ref harness-ref "${O[harness-ref]}"; need_ref instrument-ref "${O[instrument-ref]}"
  sets=$(jq -n --argjson a "$(ids_json "${O[train]}")" --argjson b "$(ids_json "${O[validation]}")" --argjson c "$(ids_json "${O[test]}")" '{train:$a, validation:$b, test:$c}') || exit 2
  jq -e '[.train[], .validation[], .test[]] | length == (unique | length)' <<<"$sets" >/dev/null || die "the train, validation and test sets overlap"
  [ ! -e "${O[dir]}/_state.json" ] && [ ! -L "${O[dir]}" ] || die "${O[dir]} already holds a flow or is a symbolic link"
  mkdir -p -- "${O[dir]}/baseline" || die "cannot create ${O[dir]}"
  plain_dir "${O[dir]}/baseline"
  flow_lock "${O[dir]}"
  [ ! -e "${O[dir]}/_state.json" ] || die "${O[dir]} already holds a flow"
  jq -n --argjson s "$sets" --argjson reps "$reps" --arg h "${O[harness-ref]}" --arg i "${O[instrument-ref]}" '
    {current_round: 0, reps: $reps, goal: {target: "pass", direction: "higher", hold: ["cost_usd"]},
     train_ids: $s.train, validation_ids: $s.validation, test_ids: $s.test,
     best: null, harness_ref: $h, instrument_ref: $i}' | atomic_write "${O[dir]}/_state.json"
  : | atomic_write "${O[dir]}/baseline/results.jsonl"
  printf 'Baseline: the unchanged harness.\n' | atomic_write "${O[dir]}/baseline/change.md"
  echo '{}' | atomic_write "${O[dir]}/baseline/summary.json"
}

cmd_record() {
  local t rd row reps rnd
  for t in dir round task rep pass cost secs harness-ref; do [ -n "${O[$t]+x}" ] || usage; done
  plain_dir "${O[dir]}"; plain_file "${O[dir]}/_state.json"
  need_task "${O[task]}"; need_int rep "${O[rep]}"; need_ref harness-ref "${O[harness-ref]}"
  [[ "${O[pass]}" =~ ^[01]$ ]] || die "pass must be 0 or 1"
  { spend_num "${O[cost]}" || [ "${O[cost]}" = unknown ]; } || die "cost must be a non-negative number or unknown"
  spend_num "${O[secs]}" || die "secs must be a non-negative number"
  jq -e --arg t "${O[task]}" '[.train_ids[], .validation_ids[], .test_ids[]] | index($t) != null' "${O[dir]}/_state.json" >/dev/null || die "task ${O[task]} is in none of the sets"
  rd=$(round_dir "${O[dir]}" "${O[round]}") || exit 2
  { mkdir -p -- "$rd" && plain_dir "$rd"; } || die "cannot create $rd"
  flow_lock "${O[dir]}"
  reps=$(jq -r '.reps | if type == "number" then floor else 0 end' "${O[dir]}/_state.json") || die "unreadable _state.json"
  [ "$((10#${O[rep]}))" -ge 1 ] && [ "$((10#${O[rep]}))" -le "$reps" ] || die "rep must be from 1 to $reps"
  if [ -e "$rd/results.jsonl" ]; then
    plain_file "$rd/results.jsonl"
    [ "$(jq -s --arg t "${O[task]}" --argjson k "$((10#${O[rep]}))" 'any(.[]; .prompt_id == $t and .rep == $k)' "$rd/results.jsonl")" = false ] || die "round ${O[round]} already has task ${O[task]} rep ${O[rep]}"
  fi
  row=$(jq -nc --arg t "${O[task]}" --arg rep "${O[rep]}" --arg p "${O[pass]}" --arg c "${O[cost]}" --arg s "${O[secs]}" --arg h "${O[harness-ref]}" '
    {prompt_id: $t, rep: ($rep | tonumber), grade: {pass: ($p | tonumber)}, latency_s: ($s | tonumber),
     cost_usd: (if $c == "unknown" then "unknown" else ($c | tonumber) end), harness_ref: $h}') || exit 2
  { [ ! -f "$rd/results.jsonl" ] || cat "$rd/results.jsonl"; echo "$row"; } | atomic_write "$rd/results.jsonl"
  rnd=$((10#${O[round]}))
  jq --argjson r "$rnd" 'if (.current_round // 0) < $r then .current_round = $r else . end' "${O[dir]}/_state.json" | atomic_write "${O[dir]}/_state.json"
  [ -e "$rd/change.md" ] || printf 'Round %s: what changed and why.\n' "$((10#${O[round]}))" | atomic_write "$rd/change.md"
}

score_json() {
  local rd ids='null'
  rd=$(round_dir "$1" "$2") || exit 2
  plain_dir "$rd"; plain_file "$rd/results.jsonl"
  if [ -n "$3" ]; then
    plain_file "$1/_state.json"
    ids=$(jq -c --arg k "${3}_ids" '.[$k] // error("unknown set")' "$1/_state.json") || die "unknown set $3"
  fi
  jq -s -c --argjson cap "$SPEND_RUN_CAP_USD" --argjson ids "$ids" '
    if all(.[]; type == "object" and (.prompt_id | type == "string") and (.grade | type == "object") and (.grade.pass == 0 or .grade.pass == 1)) | not
    then error("unreadable row") else . end
    | map(select($ids == null or (.prompt_id | IN($ids[])))) as $rows
    | ($rows | map(.grade.pass) | add // 0) as $passes
    | ($rows | map(if (.cost_usd | type) == "number" and .cost_usd >= 0 then .cost_usd else null end)) as $costs
    | {runs: ($rows | length), passes: $passes,
       pass_rate: (($passes / ([$rows | length, 1] | max)) * 1000000 | round / 1000000),
       tasks_without_runs: (if $ids == null then 0 else ($ids | length) - ($rows | map(.prompt_id) | unique | length) end),
       cost_usd: (($costs | map(. // $cap) | sort | add // 0) * 1000000 | round / 1000000),
       cost_unknown_runs: ($costs | map(select(. == null)) | length)}' "$rd/results.jsonl" || die "unreadable results in $rd/results.jsonl"
}

cmd_score() {
  local out set="${O[set]:-}"
  [ -n "${O[round]+x}" ] || usage
  [[ -z "$set" || "$set" =~ ^(train|validation|test)$ ]] || die "set must be train, validation or test"
  plain_dir "${O[dir]}"
  [ -z "${O[write]:-}" ] || flow_lock "${O[dir]}"
  out=$(score_json "${O[dir]}" "${O[round]}" "$set") || exit 2
  jq -r 'to_entries[] | "\(.key): \(.value)"' <<<"$out"
  [ -z "${O[write]:-}" ] || echo "$out" | jq . | atomic_write "$(round_dir "${O[dir]}" "${O[round]}")/summary.json"
}

cmd_best() {
  local d="${O[dir]}" rd n rows=() s pick
  plain_dir "$d"; plain_file "$d/_state.json"
  flow_lock "$d"
  for rd in "$d"/baseline "$d"/v[0-9]*; do
    [ -e "$rd" ] || continue
    n=${rd##*/}; if [ "$n" = baseline ]; then n=0; else n=${n#v}; fi
    [[ "$n" =~ ^(0|[1-9][0-9]*)$ ]] || continue
    [ "${rd##*/}" = baseline ] || [[ "${rd##*/}" =~ ^v[1-9][0-9]*$ ]] || continue
    plain_dir "$rd"; plain_file "$rd/results.jsonl"
    [ -s "$rd/results.jsonl" ] || continue
    s=$(score_json "$d" "$n" test) || exit 2
    s=$(jq -c --argjson r "$((10#$n))" 'select(.runs > 0) | {round: $r, test_score: .pass_rate, cost_per_run: (.cost_usd / .runs)}' <<<"$s") || exit 2
    [ -z "$s" ] || rows+=("$s")
  done
  [ "${#rows[@]}" -gt 0 ] || die "no round has test runs"
  pick=$(printf '%s\n' "${rows[@]}" | jq -s -c 'sort_by([-.test_score, .cost_per_run, .round])[0] | {round, test_score}')
  jq --argjson b "$pick" '.best = $b' "$d/_state.json" | atomic_write "$d/_state.json"
  echo "$pick"
}

[ $# -ge 1 ] || usage
sub="$1"; shift
case "$sub" in
  init|record|score|best) parse_opts "$@"; "cmd_$sub" ;;
  *) usage ;;
esac
