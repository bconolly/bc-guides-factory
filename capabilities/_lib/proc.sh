#!/usr/bin/env bash

proc_spawn() {
  if command -v setsid >/dev/null 2>&1; then setsid "$@" & else "$@" & fi
  PROC_PID=$!
}

proc_descendants() { local p; for p in $(pgrep -P "$1" 2>/dev/null); do echo "$p"; proc_descendants "$p"; done; }

proc_signal() { kill "-$1" -- "-$2" 2>/dev/null || kill "-$1" "$2" 2>/dev/null; }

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
