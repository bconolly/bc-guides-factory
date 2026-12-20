#!/usr/bin/env bash
if ! command -v python3 >/dev/null 2>&1; then
  echo "refused: python3 is not installed, so the state machine engine cannot run" >&2
  exit 127
fi
exec python3 -I -B "${BASH_SOURCE[0]%/*}/fsm.py" "$@"
