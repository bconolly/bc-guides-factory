#!/usr/bin/env bash
export LC_ALL=C
refuse() { printf 'check-approved: %s\n' "$1" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || refuse 'jq is not installed'
[ . -ef "$(dirname "$0")/../../.." ] || refuse 'run it from the project root'
gate="$(dirname "$0")/../../hooks/plan-gate.sh"
ask() { local req; req=$(jq -n --arg f "$PWD/$1" '{tool_input:{file_path:$f}}') && [ -n "$req" ] && CLAUDE_PROJECT_DIR=$PWD bash "$gate" 2>&1 <<<"$req"; }
deny_reason() { jq -r 'select(.hookSpecificOutput.permissionDecision == "deny") | .hookSpecificOutput.permissionDecisionReason' 2>/dev/null <<<"$1"; }
out=$(ask .claude/check-approved-probe) && [ -n "$(deny_reason "$out")" ] || refuse 'the plan gate did not refuse a protected file'
out=$(ask check-approved-probe) && [ -z "$out" ] && { echo approved; exit; }
why=$(deny_reason "$out")
refuse "${why:-the plan gate gave no clear answer}"
