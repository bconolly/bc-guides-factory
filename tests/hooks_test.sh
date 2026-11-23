#!/usr/bin/env bash
# Tests for the hook scripts in template/.claude/hooks. Run: bash tests/hooks_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
H="$ROOT/template/.claude/hooks"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }

command -v jq >/dev/null || { echo "jq is required to run these tests"; exit 1; }

# --- plan-gate.sh ---
# gate <project dir> <file path>: runs the hook with a PreToolUse Write payload, prints its stdout.
gate() {
  jq -n --arg p "$2" '{hook_event_name:"PreToolUse",tool_name:"Write",tool_input:{file_path:$p,content:"x"}}' \
    | CLAUDE_PROJECT_DIR="$1" bash "$H/plan-gate.sh"
}
denied()  { out=$(gate "$1" "$2"); [ $? -eq 0 ] && [ "$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision' 2>/dev/null)" = deny ]; }
allowed() { out=$(gate "$1" "$2"); [ $? -eq 0 ] && [ -z "$out" ]; }

P=$(mktemp -d); trap 'rm -rf "$P"' EXIT; mkdir -p "$P/docs/plan"
check "allows docs path without marker" allowed "$P" "$P/docs/plan/intent.md"
check "allows .claude path without marker" allowed "$P" "$P/.claude/agents/x.md"
check "denies source path without marker" denied "$P" "$P/src/main.rs"
check "denies path that climbs out of docs" denied "$P" "$P/docs/../src/main.rs"
check "denies path outside the project" denied "$P" "/tmp/elsewhere.txt"
check "deny reason names the skill" test "$(gate "$P" "$P/src/main.rs" | jq -r '.hookSpecificOutput.permissionDecisionReason')" = "Plan not approved. Run the plan-approval skill."
check "denies writing the marker itself" denied "$P" "$P/docs/plan/APPROVED"
check "denies marker with ./ segment before approval" denied "$P" "$P/docs/plan/./APPROVED"
check "denies marker with double slash before approval" denied "$P" "$P//docs/plan/APPROVED"
check "denies writing the marker in other case" denied "$P" "$P/docs/plan/approved"
check "denies rewriting the hook script" denied "$P" "$P/.claude/hooks/plan-gate.sh"
check "denies rewriting settings.json" denied "$P" "$P/.claude/settings.json"
check "denies rewriting settings.local.json" denied "$P" "$P/.claude/settings.local.json"
# Non-plain paths must be denied with and without the marker.
plain_form_cases() {
  local tag="$1"
  check "$tag: denies docs/./plan/APPROVED" denied "$P" "$P/docs/./plan/APPROVED"
  check "$tag: denies docs//plan/APPROVED" denied "$P" "$P/docs//plan/APPROVED"
  check "$tag: denies .claude/./hooks" denied "$P" "$P/.claude/./hooks/plan-gate.sh"
  check "$tag: denies .claude//settings.json" denied "$P" "$P/.claude//settings.json"
  check "$tag: denies marker with trailing dot" denied 'C:\p' 'C:\p\docs\plan\APPROVED.'
  check "$tag: denies marker with trailing space" denied 'C:\p' 'C:\p\docs\plan\APPROVED '
  check "$tag: denies alternate data stream" denied 'C:\p' 'C:\p\docs\plan\APPROVED:x:$DATA'
  check "$tag: denies 8.3 short name" denied "$P" "$P/.claude/SETTIN~1.JSO"
  check "$tag: denies extended-length prefix" denied 'C:\p' '\\?\C:\p\docs\plan\APPROVED'
}

plain_form_cases "no marker"
# Other payload shapes and failure modes
rm -f "$P/docs/plan/APPROVED"
check "Edit payload to source is denied" sh -c "jq -n --arg p '$P/src/a.rs' '{tool_name:\"Edit\",tool_input:{file_path:\$p}}' | CLAUDE_PROJECT_DIR='$P' bash '$H/plan-gate.sh' | jq -e '.hookSpecificOutput.permissionDecision==\"deny\"' >/dev/null"
check "malformed JSON is denied" sh -c "printf '{not json' | CLAUDE_PROJECT_DIR='$P' bash '$H/plan-gate.sh' | jq -e '.hookSpecificOutput.permissionDecision==\"deny\"' >/dev/null"
check "unset CLAUDE_PROJECT_DIR is denied" sh -c "jq -n '{tool_input:{file_path:\"$P/docs/a.md\"}}' | env -u CLAUDE_PROJECT_DIR bash '$H/plan-gate.sh' | jq -e '.hookSpecificOutput.permissionDecision==\"deny\"' >/dev/null"
check "missing jq is denied with its own reason" sh -c "printf '{}' | CLAUDE_PROJECT_DIR='$P' PATH=/nonexistent /bin/bash '$H/plan-gate.sh' | grep -q 'needs jq'"
mkdir "$P/docs/plan/APPROVED"
check "marker that is a folder does not unlock" denied "$P" "$P/src/main.rs"
rmdir "$P/docs/plan/APPROVED"

# Windows style paths
check "allows backslash docs path" allowed 'C:\Users\bc\proj' 'C:\Users\bc\proj\docs\plan\intent.md'
check "allows docs path with mixed-case drive letter" allowed 'c:\Users\bc\proj' 'C:\Users\bc\proj\docs\a.md'
check "allows docs path with Git Bash style root" allowed '/c/Users/bc/proj' 'C:\Users\bc\proj\docs\a.md'
check "denies backslash source path" denied 'C:\Users\bc\proj' 'C:\Users\bc\proj\src\x.rs'
check "denies backslash climb out of docs" denied 'C:\Users\bc\proj' 'C:\Users\bc\proj\docs\..\src\x.rs'
check "denies backslash marker write" denied 'C:\Users\bc\proj' 'C:\Users\bc\proj\docs\plan\APPROVED'

echo "08/12/2026 abc" > "$P/docs/plan/APPROVED"
plain_form_cases "approved"
check "denies marker with ./ segment after approval" denied "$P" "$P/docs/plan/./APPROVED"
check "denies marker with double slash after approval" denied "$P" "$P//docs/plan/APPROVED"
check "denies climb to settings after approval" denied "$P" "$P/src/../.claude/settings.json"
check "denies ./ path to hook script after approval" denied "$P" "$P/./.claude/hooks/plan-gate.sh"
check "denies climb to hook script after approval" denied "$P" "$P/src/../.claude/hooks/plan-gate.sh"
check "still denies the marker after approval" denied "$P" "$P/docs/plan/APPROVED"
check "still denies the hook script after approval" denied "$P" "$P/.claude/hooks/plan-gate.sh"
check "still denies settings.json after approval" denied "$P" "$P/.claude/settings.json"
check "allows source path with marker" allowed "$P" "$P/src/main.rs"
check "empty input is denied, not allowed" sh -c "printf '' | CLAUDE_PROJECT_DIR='$P' bash '$H/plan-gate.sh' | jq -e '.hookSpecificOutput.permissionDecision==\"deny\"' >/dev/null"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
