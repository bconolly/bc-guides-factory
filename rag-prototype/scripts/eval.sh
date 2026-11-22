#!/usr/bin/env bash
# Retrieval evaluation: hit rate for text, vector and hybrid, the no-language-filter
# variant, and Giskard's deterministic checks. Results go to eval/results/.
# The LLM judge runs only if both ANTHROPIC_API_KEY and RAG_JUDGE_MODEL are set
# (it costs API tokens; RAG_JUDGE_LIMIT caps the number of queries, default 10).
. "$(dirname "$0")/_common.sh"
need uv "Install uv: https://docs.astral.sh/uv/"
require_db
require_embedder
mkdir -p eval/results

for m in text vector hybrid; do
  say "Hit rate: $m"
  uv run python -m eval.hit_rate --mode "$m" --out "eval/results/$m.json"
done
say "Hit rate: hybrid, no language filter"
uv run python -m eval.hit_rate --no-lang-filter --out eval/results/hybrid-nolang.json

if uv run --quiet python -c "import giskard.checks" >/dev/null 2>&1; then
  say "Giskard deterministic checks"
  uv run python -m eval.giskard_eval
  if [ -n "${ANTHROPIC_API_KEY:-}" ] && [ -n "${RAG_JUDGE_MODEL:-}" ]; then
    say "Giskard LLM judge ($RAG_JUDGE_MODEL, ${RAG_JUDGE_LIMIT:-10} queries)"
    uv run python -m eval.giskard_eval --judge "anthropic/$RAG_JUDGE_MODEL" --limit "${RAG_JUDGE_LIMIT:-10}" \
      --out eval/results/giskard-judge.json
  else
    echo "Skipping LLM judge (set ANTHROPIC_API_KEY and RAG_JUDGE_MODEL to run it)."
  fi
else
  echo "Skipping Giskard (not installed). Run: scripts/setup.sh --eval"
fi
say "Results in eval/results/"
