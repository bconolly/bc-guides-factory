#!/usr/bin/env bash
# Load library/ into Postgres. Unchanged files are skipped, so it is safe to re-run.
#   scripts/ingest.sh            # add new/changed entries
#   scripts/ingest.sh --prune    # also remove entries whose files were deleted
#   scripts/ingest.sh --force    # re-embed everything (e.g. after changing model)
. "$(dirname "$0")/_common.sh"
need uv "Install uv: https://docs.astral.sh/uv/"
require_db
require_embedder
say "Ingesting library/"
uv run python -m rag.ingest "$@"
