#!/usr/bin/env bash
# One command for everything that is free to run: setup, verify, ingest, smoke search, eval.
# It does NOT run the paid experiment; use scripts/experiment.sh for that.
#   scripts/run-all.sh                 # full
#   scripts/run-all.sh --eval          # also install Giskard (passed to setup.sh)
#   SKIP_VERIFY=1 scripts/run-all.sh   # skip cargo/npm tests of the library
. "$(dirname "$0")/_common.sh"
S="$ROOT/scripts"

"$S/setup.sh" "$@"
if [ "${SKIP_VERIFY:-0}" = 1 ]; then warn "Skipping library verification (SKIP_VERIFY=1)"; else "$S/verify.sh"; fi
"$S/ingest.sh"
say "Smoke search"
"$S/search.sh" "axum handler that returns JSON 404" --lang rust -k 3
"$S/eval.sh"
say "All done. Next: scripts/mcp-add.sh from your project, then the experiment (see README)."
