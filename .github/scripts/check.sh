#!/usr/bin/env bash
# The factory's own copy runs the template script, so the protected list is only template/.github/scripts/check-patterns.sh.
# Usage: check.sh --base SHA --head REF [--project DIR]
set -euo pipefail
exec bash "$(dirname "$0")/../../template/.github/scripts/check.sh" "$@"
