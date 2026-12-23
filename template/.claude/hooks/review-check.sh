#!/usr/bin/env bash
# Stop hook. Blocks stopping while docs/plan/progress.md has a task with status "built",
# which means it was built (or fixed) and not yet reviewed. Rows look like: | T1 | built | 1 | verdicts |
# A row is "building" while a developer runs and "reviewing" while both reviewers run. The hook ignores both. "reviewing" is never done.
# After a review turn the row is "reviewed", so stopping to ask the owner after turn 3 is allowed.
# Claude Code ends the turn after 8 blocked stops in a row, so a stuck row cannot loop forever.
# Needs no jq. Task ids are reduced to safe characters before they go into the JSON.

root="${CLAUDE_PROJECT_DIR:-}"
[ -n "$root" ] || exit 0
helper="$(dirname "$0")/item-dir.sh"
[ -r "$helper" ] && . "$helper"
if declare -F item_resolve >/dev/null; then item_resolve "$root"
elif [ -e "$root/docs/plan/items" ] || [ -L "$root/docs/plan/items" ]; then
  printf '{"decision":"block","reason":"The hook helper item-dir.sh is missing or broken, so the item record cannot be found. Tell the owner and stop."}\n'; exit 0
else item_branch=$(git -C "$root" symbolic-ref --short -q HEAD 2>/dev/null); plan_dir="$root/docs/plan"; plan_rel=docs/plan; seen_name=.progress-seen
  item_pass() { exit 0; }; item_record() { progress="$plan_dir/progress.md"; [ -f "$progress" ] || exit 0; }
  item_state=legacy; fi
item_record

tasks=$(awk -F'|' '
  /^[ \t]*\|/ { id = $2; st = tolower($3); gsub(/[`*_ \t]/, "", st)
    if (st == "built") { gsub(/[^A-Za-z0-9._-]/, "", id); print (id == "" ? "unnamed" : id) } }' "$progress" | paste -sd, -)
[ -n "$tasks" ] || item_pass

printf '{"decision":"block","reason":"Built but not reviewed: %s. Run the code-reviewer and security-reviewer on each task and update %s/progress.md. If the reviewers already ran turn 3, set the row to reviewed, tell the owner and stop."}\n' "$tasks" "$plan_rel"
exit 0
