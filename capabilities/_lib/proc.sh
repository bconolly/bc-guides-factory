#!/usr/bin/env bash

PROC_NEEDS_SETSID="setsid is not installed, and a child could not be stopped by process group without it"
proc_ok() { command -v setsid >/dev/null 2>&1; }

proc_spawn() {
  PROC_PID=""
  proc_ok || { echo "$PROC_NEEDS_SETSID" >&2; return 1; }
  setsid "$@" &
  PROC_PID=$!
}

proc_descendants() { local p; for p in $(pgrep -P "$1" 2>/dev/null); do echo "$p"; proc_descendants "$p"; done; }

proc_signal() { kill "-$1" -- "-$2" 2>/dev/null; }

proc_groups() {
  local own p; own=$(ps -o pgid= -p $$ 2>/dev/null | tr -d ' ')
  for p in "$1" $(proc_descendants "$1"); do ps -o pgid= -p "$p" 2>/dev/null; done | tr -d ' ' | sort -u | grep -vx -- "${own:-0}"
  return 0
}

proc_stop() {
  local pid="$1" groups g
  local -a kills=()
  groups=$(proc_groups "$pid")
  proc_signal TERM "$pid"
  if [ -n "${2:-}" ]; then sleep "$2"; else wait "$pid" 2>/dev/null; fi
  for g in $groups; do kills+=("-$g"); done
  [ "${#kills[@]}" -eq 0 ] || kill -KILL -- "${kills[@]}" 2>/dev/null
  return 0
}
