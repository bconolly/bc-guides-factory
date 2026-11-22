#!/usr/bin/env bash
# Stop the containers. Data is kept unless you pass --wipe.
#   scripts/down.sh          # stop, keep the database and the Ollama model
#   scripts/down.sh --wipe   # stop and delete both volumes (re-run setup + ingest after)
. "$(dirname "$0")/_common.sh"
need docker "Install Docker."
if [ "${1:-}" = "--wipe" ]; then
  say "Stopping and deleting volumes"
  docker compose down -v
else
  say "Stopping containers (data kept)"
  docker compose down
fi
