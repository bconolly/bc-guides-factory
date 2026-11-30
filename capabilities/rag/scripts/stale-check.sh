#!/usr/bin/env bash
# Flag entries whose `source_quote` is no longer in their `source` file. Read only and offline:
# it only runs `git show` in RAG_SOURCE_REPO. It never edits or deletes an entry.
#   scripts/stale-check.sh
# Prints one `STALE: <entry id>` line per stale entry, then a count. Exit 0 even when entries are
# stale (flag only, you decide); exit 2 when an entry header is malformed.
. "$(dirname "$0")/_common.sh"
need uv "Install uv."
exec uv run --quiet python -m rag.stale "$@"
