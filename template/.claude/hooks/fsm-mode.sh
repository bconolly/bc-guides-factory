#!/usr/bin/env bash
fsm_engine_mode() {
  [ -n "${root:-}" ] || return 1
  [ -e "$root/docs/machines/task.json" ] || [ -L "$root/docs/machines/task.json" ] \
    || [ -e "$root/docs/plan/fsm-history.jsonl" ] || [ -L "$root/docs/plan/fsm-history.jsonl" ]
}

fsm_block() {
  local msg
  msg=$(printf '%s' "$1" | head -n 1 | head -c 300 | sed -E 's/[A-Za-z0-9_=-]{24,}/redacted/g' | tr -c 'A-Za-z0-9 .,:;()_/=-' ' ')
  printf '{"decision":"block","reason":"State machine engine check failed: %s. Fix it through scripts/fsm/fsm.sh (check, rebuild, export). Never edit docs/plan/progress.md or fsm-history.jsonl by hand. If it stays stuck, tell the owner and stop."}\n' "$msg"
  exit 0
}

FSM_LIMIT=20

fsm_limited() {
  local pid dog rc
  export -n SHELLOPTS
  set +m; set -m
  "$@" & pid=$!
  { sleep "$FSM_LIMIT"; kill -KILL -- "-$pid"; } >/dev/null 2>&1 & dog=$!
  set +m
  wait "$pid"; rc=$?
  kill -KILL -- "-$pid" "-$dog" >/dev/null 2>&1
  return "$rc"
}

fsm_engine_call() {
  local sh="$root/scripts/fsm/fsm.sh"
  FSM_OUT=""
  command -v python3 >/dev/null 2>&1 || { FSM_OUT="python3 is not installed"; return 1; }
  { [ -f "$sh" ] && [ ! -L "$sh" ]; } || { FSM_OUT="scripts/fsm/fsm.sh is missing"; return 1; }
  FSM_OUT=$(unset FSM_DB GIT_DIR; cd "$root" 2>/dev/null && fsm_limited bash "$sh" "$@" 2>&1 </dev/null) || {
    [ $? -ne 137 ] || FSM_OUT="fsm.sh $1 was stopped after the $FSM_LIMIT second limit"
    [ -n "$FSM_OUT" ] || FSM_OUT="fsm.sh $1 failed"; return 1; }
}

fsm_stop_gate() {
  fsm_engine_mode || return 0
  fsm_engine_call check || fsm_block "$FSM_OUT"
}
