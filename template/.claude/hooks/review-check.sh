#!/usr/bin/env bash
# Stop hook. Blocks stopping while docs/plan/progress.md has a task with status "built",
# which means it was built (or fixed) and not yet reviewed. Rows look like: | T1 | built | 1 | verdicts |
# A row is "building" while a developer runs and "reviewing" while both reviewers run. The hook ignores both. "reviewing" is never done.
# After a review turn the row is "reviewed", so stopping to ask the owner after turn 3 is allowed.
# Claude Code ends the turn after 8 blocked stops in a row, so a stuck row cannot loop forever.
# Needs no jq. Task ids are reduced to safe characters before they go into the JSON. In engine mode (fsm-mode.sh) it blocks unless fsm.sh check passes, and the built items come from fsm.sh state task.

root="${CLAUDE_PROJECT_DIR:-}"
progress="$root/docs/plan/progress.md"
[ -n "$root" ] || exit 0
. "${BASH_SOURCE[0]%/*}/fsm-mode.sh" 2>/dev/null && declare -F fsm_engine_mode fsm_block fsm_engine_call fsm_stop_gate >/dev/null \
  || { printf '{"decision":"block","reason":"fsm-mode.sh next to review-check.sh is missing or incomplete. Tell the owner and stop."}\n'; exit 0; }
fsm_stop_gate

if fsm_engine_mode; then
  fsm_engine_call state task || fsm_block "$FSM_OUT"
  tasks=$(printf '%s\n' "$FSM_OUT" | awk '$2 == "built" { id = $1; gsub(/[^A-Za-z0-9._-]/, "", id); print (id == "" ? "unnamed" : id) }' | paste -sd, -)
else
  [ -f "$progress" ] || exit 0
  tasks=$(awk -F'|' '
  /^[ \t]*\|/ { id = $2; st = tolower($3); gsub(/[`*_ \t]/, "", st)
    if (st == "built") { gsub(/[^A-Za-z0-9._-]/, "", id); print (id == "" ? "unnamed" : id) } }' "$progress" | paste -sd, -)
fi
[ -n "$tasks" ] || exit 0

printf '{"decision":"block","reason":"Built but not reviewed: %s. Run the code-reviewer and security-reviewer on each task and update docs/plan/progress.md. If the reviewers already ran turn 3, set the row to reviewed, tell the owner and stop."}\n' "$tasks"
exit 0
