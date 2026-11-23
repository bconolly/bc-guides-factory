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

root="${CLAUDE_PROJECT_DIR:-$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)}"
root="${root:-$PWD}"
root="${root%/}"

# Approved: allow everything.
[ -f "$root/docs/plan/APPROVED" ] && exit 0

# Not approved: allow only docs/ and .claude/ inside the project, with no .. segments.
case "$file" in
  *"/../"*|*"/..") deny "Plan not approved. Run the plan-approval skill." ;;
  "$root"/docs/*|"$root"/.claude/*) exit 0 ;;
esac
deny "Plan not approved. Run the plan-approval skill."
