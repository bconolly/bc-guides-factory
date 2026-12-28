#!/usr/bin/env bash
# The 3-arm cost experiment. Uses real Claude Code runs, so it costs money.
#   scripts/experiment.sh plan    <model-id>    # dry run: print what would run
#   scripts/experiment.sh pilot   <model-id> --approved-runs N --agent-user NAME   # 3 tasks x 3 arms x 1 rep
#   scripts/experiment.sh full    <model-id> --approved-runs N --agent-user NAME   # all ready tasks x 3 x 3 (resumable)
#   scripts/experiment.sh analyse               # summarise experiment/runs/results.csv
# plan and full refuse while any task is still draft (override: ALLOW_PARTIAL=1).
# pilot refuses a task that is not ready; pilot and full refuse unless N, the approved paid runs, equals the runs to do.
# Pilot tasks default to rust-01,rust-02,react-01; override with PILOT_TASKS=a,b,c.
. "$(dirname "$0")/_common.sh"
need uv "Install uv: https://docs.astral.sh/uv/"

cmd="${1:-}"; model="${2:-}"
extra=("${@:3}")
usage() { die "Usage: scripts/experiment.sh plan <model-id>   or   pilot|full <model-id> --approved-runs N --agent-user NAME   or   analyse
Paid runs give claude a fresh HOME and TMPDIR, so it signs in only from ANTHROPIC_ or CLAUDE_CODE_ environment variables.
CARGO_HOME and RUSTUP_HOME, if set, are used as they are: point them at system-wide copies the agent user cannot write."; }

if [ "$cmd" = analyse ]; then
  [ -s experiment/runs/results.csv ] || die "No results yet (experiment/runs/results.csv). Run pilot or full first."
  uv run python experiment/analyse.py ${ANALYSE_METRIC:+--metric "$ANALYSE_METRIC"}
  exit
fi
case "$cmd" in plan|pilot|full) ;; *) usage ;; esac
[ -n "$model" ] || usage

# Preconditions, checked up front so a long run does not fail half way.
need claude "Install Claude Code: https://docs.claude.com/en/docs/claude-code"
need git "Install git."
grep -q '/path/to/your' experiment/repos.env \
  && die "Edit experiment/repos.env: set the rust= and react= paths to your repo snapshots."
draft=$(awk -F, 'NR>1 && $7=="draft"{n++} END{print n+0}' experiment/tasks.csv)
if [ "$draft" -gt 0 ] && [ "$cmd" != pilot ] && [ -z "${ALLOW_PARTIAL:-}" ]; then
  die "$draft task(s) are still status=draft in experiment/tasks.csv, so a $cmd would cover only part of the set. Finish them, or set ALLOW_PARTIAL=1 to run just the ready ones."
fi
ready=$(awk -F, 'NR>1 && $7=="ready"{n++} END{print n+0}' experiment/tasks.csv)
[ "$ready" -gt 0 ] || die "No tasks have status=ready in experiment/tasks.csv. Write tasks first (see README, Experiment step 1)."
require_db
require_embedder
[ "$(uv run --quiet python -c 'import psycopg;c=psycopg.connect(__import__("os").environ["RAG_DATABASE_URL"]);print(c.execute("select count(*) from entries").fetchone()[0])')" -gt 0 ] \
  || die "The library is empty. Run scripts/ingest.sh first (arm B needs it)."

say "Building arm C static CLAUDE.md from experiment/arms/static_ids.txt"
uv run python experiment/arms/build_static_claude_md.py

case "$cmd" in
  plan)  uv run python experiment/run.py --model "$model" --dry-run ;;
  pilot) uv run python experiment/run.py --model "$model" --tasks "${PILOT_TASKS:-rust-01,rust-02,react-01}" --reps 1 ${extra[@]+"${extra[@]}"}
         uv run python experiment/analyse.py ${ANALYSE_METRIC:+--metric "$ANALYSE_METRIC"} ;;
  full)  uv run python experiment/run.py --model "$model" ${extra[@]+"${extra[@]}"}
         uv run python experiment/analyse.py ${ANALYSE_METRIC:+--metric "$ANALYSE_METRIC"} ;;
esac
