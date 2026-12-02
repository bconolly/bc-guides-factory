#!/usr/bin/env bash
# Stop hook. Blocks stopping while docs/plan/progress.md has a task with status "built",
# which means it was built (or fixed) and not yet reviewed. Rows look like: | T1 | built | 1 | verdicts |
# A row is "building" while a developer call is still running and "reviewing" while both reviewers run. The hook ignores both.
# build-slice sets "reviewing" in the same edit as the reviewer call, so "built" never spans a wait. "reviewing" is not a verdict and never counts as done.
# After a review turn the row is "reviewed", so stopping to ask the owner after turn 3 is allowed.
# Claude Code ends the turn after 8 blocked stops in a row, so a stuck row cannot loop forever.
# Needs no jq. Task ids are reduced to safe characters before they go into the JSON.

root="${CLAUDE_PROJECT_DIR:-}"
progress="$root/docs/plan/progress.md"
[ -n "$root" ] && [ -f "$progress" ] || exit 0

tasks=$(awk -F'|' '
  /^[ \t]*\|/ { id = $2; st = tolower($3); gsub(/[`*_ \t]/, "", st)
    if (st == "built") { gsub(/[^A-Za-z0-9._-]/, "", id); print (id == "" ? "unnamed" : id) } }' "$progress" | paste -sd, -)
[ -n "$tasks" ] || exit 0

printf '{"decision":"block","reason":"Built but not reviewed: %s. Run the code-reviewer and security-reviewer on each task and update docs/plan/progress.md. If the reviewers already ran turn 3, set the row to reviewed, tell the owner and stop."}\n' "$tasks"
exit 0
