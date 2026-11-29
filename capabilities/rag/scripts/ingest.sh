#!/usr/bin/env bash
# Load library/ into Postgres. Unchanged files are skipped, so it is safe to re-run.
#   scripts/ingest.sh            # add new/changed entries
#   scripts/ingest.sh --prune    # also remove library entries whose files were deleted (never learnings)
#   scripts/ingest.sh --learnings ~/proj [--project-name N] [--prune]   # one-way copy of the project's docs/plan/learnings.md
#   scripts/ingest.sh --force    # re-embed everything (e.g. after changing model)
. "$(dirname "$0")/_common.sh"
need uv "Install uv: https://docs.astral.sh/uv/"
require_db
require_embedder
case " $* " in *" --learnings "*) say "Copying project learnings (read only)" ;; *) say "Ingesting library/" ;; esac
uv run python -m rag.ingest "$@"
