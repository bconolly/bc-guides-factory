#!/usr/bin/env bash
# PostToolUse hook for Edit and Write. Runs rustfmt on the edited .rs file inside the project.
# Does nothing for other files, and never fails: it exits 0 whatever happens.
# Needs jq and rustfmt. Without either it does nothing. Add a case for another language if you need one.
# rustfmt reads the file from standard input, so it formats that one file and never follows `mod` declarations.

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

# Edition: the nearest Cargo.toml above the file that sets one, else the root Cargo.toml
# (which covers [workspace.package]), else 2021.
edition=""
dir=$(dirname "$file")
while [ -z "$edition" ]; do
  if [ -f "$dir/Cargo.toml" ]; then
    edition=$(sed -n 's/^edition *= *"\([0-9]*\)".*/\1/p' "$dir/Cargo.toml" | head -n 1)
  fi
  [ "$dir" = "$root" ] && break
  parent=$(dirname "$dir")
  [ "$parent" = "$dir" ] && break
  dir="$parent"
done

# Run from the file's folder so rustfmt.toml and rust-toolchain.toml are the project's own.
cd "$(dirname "$file")" || exit 0
out=$(rustfmt --edition "${edition:-2021}" --emit stdout < "$file" 2>/dev/null) || exit 0
[ -n "$out" ] && printf '%s\n' "$out" > "$file"
exit 0
