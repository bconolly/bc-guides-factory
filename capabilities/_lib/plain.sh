#!/usr/bin/env bash
armature_plain() {
  [ ! -L "$1/.armature" ] && { [ ! -e "$1/.armature" ] || [ -d "$1/.armature" ]; } && [ ! -L "$2" ] && { [ ! -e "$2" ] || [ -f "$2" ]; }
}
JQ_CLEAN='def clean: tostring | gsub("[[:cntrl:]]"; "?");'
clean() { jq -rn --arg s "$1" "$JQ_CLEAN"'$s | clean'; }
