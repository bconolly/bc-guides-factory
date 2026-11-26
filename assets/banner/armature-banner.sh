#!/usr/bin/env sh
# Prints the Armature banner. Plain text when colour is off or output is not a terminal.
dir="$(cd "$(dirname "$0")" && pwd)"
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  cat "$dir/armature-banner.ansi"
else
  cat "$dir/armature-banner.txt"
fi
