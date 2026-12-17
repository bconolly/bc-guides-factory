#!/usr/bin/env bash
# The factory's own copy runs the template script, so the lock-file list is only template/.github/scripts/lock-files.txt.
# Usage: check-commit-size.sh <base-sha> <head-sha>
set -euo pipefail
exec bash "$(dirname "$0")/../../template/.github/scripts/check-commit-size.sh" "$@"
