#!/usr/bin/env bash
# PreToolUse hook for Edit and Write. Refuses edits outside docs/ and .claude/
# until docs/plan/APPROVED exists. Fails closed: bad input or a missing jq is a deny.
# Needs jq. Limits: a Bash command can still write files past this gate.

deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$1"
  exit 0
}

command -v jq >/dev/null 2>&1 || deny "Plan gate needs jq. Install jq, then try again."

input=$(cat)
file=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null)
[ -n "$file" ] || deny "Plan not approved. Run the plan-approval skill."

# The project root must come from Claude Code. Do not guess it from the working directory.
[ -n "${CLAUDE_PROJECT_DIR:-}" ] || deny "Plan gate could not find the project folder. Plan not approved."

# Normalise Windows paths: forward slashes, Git Bash /c/ form to c:/, lowercase drive letter, no trailing slash.
norm() {
  local p="${1//\\//}"
  case "$p" in
    /[A-Za-z]/*) p="$(printf '%s' "${p:1:1}" | tr 'A-Z' 'a-z'):${p:2}" ;;
    [A-Za-z]:/*) p="$(printf '%s' "${p:0:1}" | tr 'A-Z' 'a-z')${p:1}" ;;
  esac
  while [[ $p == *//* ]]; do p=${p//\/\//\/}; done
  while [[ $p == */./* ]]; do p=${p//\/.\//\/}; done
  p=${p%/.}
  printf '%s' "${p%/}"
}
file=$(norm "$file")
root=$(norm "$CLAUDE_PROJECT_DIR")

# Refuse paths that are not in plain form, before and after approval: .. segments,
# a part ending in a dot or space (Windows trims these), a second colon (alternate data
# stream), a ~ (Windows 8.3 short names) and the \\?\ prefix. Doubled slashes and /./ were already removed by norm.
case "$file" in
  *"/../"*|*"/.."|*[.\ ]/*|*[.\ ]|?*:*:*|*"/?/"*|*"~"*) deny "Plan gate refuses paths that are not in plain form." ;;
esac

# Protected before and after approval, compared without regard to case: the marker
# and the gate itself. The marker is written by the owner approving through Bash, never by Edit or Write.
lower=$(printf '%s' "$file" | tr 'A-Z' 'a-z')
lroot=$(printf '%s' "$root" | tr 'A-Z' 'a-z')
case "$lower" in
  "$lroot"/docs/plan/approved|"$lroot"/.claude/hooks/*|"$lroot"/.claude/settings*.json)
    deny "Plan gate files are protected. The owner approves with the plan-approval skill." ;;
esac

# Approved: allow everything else.
[ -f "$CLAUDE_PROJECT_DIR/docs/plan/APPROVED" ] && exit 0

# Not approved: allow only docs/ and .claude/ inside the project, (.. segments were refused above).
case "$file" in
  "$root"/docs/*|"$root"/.claude/*) exit 0 ;;
esac
deny "Plan not approved. Run the plan-approval skill."
