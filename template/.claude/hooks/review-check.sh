#!/usr/bin/env bash
# Stop hook. Blocks stopping while docs/plan/progress.md has a task with status "built",
# which means it was built but not yet reviewed. Rows look like: | T1 | built | 1 | verdicts |
# Claude Code ends the turn after 8 blocked stops in a row, so a stuck row cannot loop forever.
# Needs no jq. Task ids are reduced to safe characters before they go into the JSON.

root="${CLAUDE_PROJECT_DIR:-}"
progress="$root/docs/plan/progress.md"
[ -n "$root" ] && [ -f "$progress" ] || exit 0

tasks=$(awk -F'|' '
  { gsub(/^[ \t]+|[ \t]+$/, "", $2); gsub(/^[ \t]+|[ \t]+$/, "", $3) }
  $3 == "built" { print $2 }' "$progress" | tr -cd 'A-Za-z0-9._\n-' | paste -sd, -)
[ -n "$tasks" ] || exit 0

printf '{"decision":"block","reason":"Built but not reviewed: %s. Run the code-reviewer and security-reviewer on each task and update docs/plan/progress.md."}\n' "$tasks"
exit 0
