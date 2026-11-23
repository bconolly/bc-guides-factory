#!/usr/bin/env bash
# PostToolUse hook for Edit and Write. Runs rustfmt on the edited .rs file inside the project.
# Does nothing for other files, and never fails: it exits 0 whatever happens.
# Needs jq and rustfmt. Without either it does nothing. Add a case for another language if you need one.

command -v jq >/dev/null 2>&1 || exit 0
file=$(cat | jq -r '.tool_input.file_path // empty' 2>/dev/null)
root="${CLAUDE_PROJECT_DIR:-}"
[ -n "$file" ] && [ -n "$root" ] || exit 0

case "$file" in
  *"/../"*|*"/..") exit 0 ;;
  "$root"/*.rs) ;;
  *) exit 0 ;;
esac
[ -f "$file" ] || exit 0
command -v rustfmt >/dev/null 2>&1 || exit 0

edition=$(sed -n 's/^edition *= *"\([0-9]*\)".*/\1/p' "$root/Cargo.toml" 2>/dev/null | head -n 1)
rustfmt --edition "${edition:-2021}" "$file" >/dev/null 2>&1
exit 0
