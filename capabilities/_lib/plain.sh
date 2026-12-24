#!/usr/bin/env bash
armature_plain() {
  [ ! -L "$1/.armature" ] && { [ ! -e "$1/.armature" ] || [ -d "$1/.armature" ]; } && [ ! -L "$2" ] && { [ ! -e "$2" ] || [ -f "$2" ]; }
}
armature_unwritable() {
  local project="$1" dir="$1/.armature" file
  [ -x "$project" ] || { echo "search permission on $project or a folder above it"; return 0; }
  if [ ! -e "$dir" ] && [ ! -L "$dir" ]; then
    [ -w "$project" ] || { echo "write permission on $project"; return 0; }
  elif [ ! -L "$dir" ] && [ -d "$dir" ]; then
    { [ -w "$dir" ] && [ -x "$dir" ]; } || { echo "read, write and search permission on $dir"; return 0; }
  fi
  for file in "${@:2}"; do
    [ ! -f "$file" ] || [ -w "$file" ] || { echo "write permission on $file"; return 0; }
  done
  return 1
}
armature_unreadable() {
  local dir="$1/.armature" file
  if [ -d "$dir" ] && { [ ! -r "$dir" ] || [ ! -x "$dir" ]; }; then echo "${2:-read and search} permission on $dir"; return 0; fi
  for file in "${@:3}"; do
    [ ! -f "$file" ] || [ -r "$file" ] || { echo "read permission on $file"; return 0; }
  done
  return 1
}
JQ_CLEAN='def clean: tostring | gsub("[[:cntrl:]]"; "?");'
clean() { jq -rn --arg s "$1" "$JQ_CLEAN"'$s | clean'; }
