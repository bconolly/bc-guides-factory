#!/usr/bin/env bash
# The factory's own copy runs the template script, so there is only one set of hidden character rules.
# Usage: check-hidden-unicode.sh [file ...] | -- [file ...]
set -euo pipefail
exec bash "$(dirname "$0")/../../template/.github/scripts/check-hidden-unicode.sh" "$@"
