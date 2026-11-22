#!/usr/bin/env bash
# Search the library from the command line.
#   scripts/search.sh "axum handler that returns JSON 404" --lang rust
#   scripts/search.sh "zod form" --mode text -k 5
. "$(dirname "$0")/_common.sh"
[ $# -ge 1 ] || die 'Usage: scripts/search.sh "<query>" [--lang rust|ts] [--kind ...] [--mode hybrid|vector|text] [-k N] [--json]'
need uv "Install uv: https://docs.astral.sh/uv/"
require_db
case " $* " in *" --mode text "*) ;; *) require_embedder ;; esac
uv run python -m rag.search "$@"
