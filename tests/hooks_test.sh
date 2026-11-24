#!/usr/bin/env bash
# Tests for the hook scripts in template/.claude/hooks. Run: bash tests/hooks_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
H="$ROOT/template/.claude/hooks"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }

command -v jq >/dev/null || { echo "jq is required to run these tests"; exit 1; }
command -v rustfmt >/dev/null || { echo "rustfmt is required to run these tests"; exit 1; }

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
check "denies .claude agents without marker" denied "$P" "$P/.claude/agents/x.md"
check "denies .claude skills without marker" denied "$P" "$P/.claude/skills/x/SKILL.md"
check "denies other docs files without marker" denied "$P" "$P/docs/notes.md"
check "allows docs/plan mockup without marker" allowed "$P" "$P/docs/plan/mockups/home.html"
check "denies non-ASCII name in docs/plan without marker" denied "$P" "$P/docs/plan/caf$(printf '\303\251').md"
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
# Tools other than Edit and Write: the path field differs (NotebookEdit uses notebook_path)
gp() { jq -n --arg t "$1" --argjson ti "$2" '{tool_name:$t,tool_input:$ti}' | CLAUDE_PROJECT_DIR="$P" bash "$H/plan-gate.sh" | jq -e '.hookSpecificOutput.permissionDecision=="deny"' >/dev/null; }
check "NotebookEdit to source is denied before approval" gp NotebookEdit "{\"notebook_path\":\"$P/src/a.ipynb\",\"new_source\":\"x\"}"
check "MultiEdit to source is denied before approval" gp MultiEdit "{\"file_path\":\"$P/src/a.rs\",\"edits\":[]}"
check "NotebookEdit with no path is denied" gp NotebookEdit '{"new_source":"x"}'
check "NotebookEdit to the hook script is denied" gp NotebookEdit "{\"notebook_path\":\"$P/.claude/hooks/plan-gate.sh\"}"
check "two different paths in one payload are denied" gp NotebookEdit "{\"file_path\":\"$P/docs/plan/a.md\",\"notebook_path\":\"$P/src/a.ipynb\"}"
check "a path field that is false is denied" gp NotebookEdit "{\"file_path\":\"$P/docs/plan/a.md\",\"notebook_path\":false}"
check "an object path field next to a valid notebook_path is denied" gp NotebookEdit "{\"file_path\":{\"a\":1},\"notebook_path\":\"$P/docs/plan/a.ipynb\"}"
nb_allowed() { local o; o=$(jq -n --arg p "$1" '{tool_name:"NotebookEdit",tool_input:{notebook_path:$p}}' | CLAUDE_PROJECT_DIR="$P" bash "$H/plan-gate.sh"); [ $? -eq 0 ] && [ -z "$o" ]; }
both_allowed() { local o; o=$(jq -n --arg p "$1" '{tool_name:"NotebookEdit",tool_input:{file_path:$p,notebook_path:$p}}' | CLAUDE_PROJECT_DIR="$P" bash "$H/plan-gate.sh"); [ $? -eq 0 ] && [ -z "$o" ]; }
check "NotebookEdit under docs/plan is allowed before approval" nb_allowed "$P/docs/plan/a.ipynb"
check "the same path in both fields is allowed under docs/plan" both_allowed "$P/docs/plan/a.ipynb"
check "malformed JSON is denied" sh -c "printf '{not json' | CLAUDE_PROJECT_DIR='$P' bash '$H/plan-gate.sh' | jq -e '.hookSpecificOutput.permissionDecision==\"deny\"' >/dev/null"
check "unset CLAUDE_PROJECT_DIR is denied" sh -c "jq -n '{tool_input:{file_path:\"$P/docs/a.md\"}}' | env -u CLAUDE_PROJECT_DIR bash '$H/plan-gate.sh' | jq -e '.hookSpecificOutput.permissionDecision==\"deny\"' >/dev/null"
check "missing jq is denied with its own reason" sh -c "printf '{}' | CLAUDE_PROJECT_DIR='$P' PATH=/nonexistent /bin/bash '$H/plan-gate.sh' | grep -q 'needs jq'"
mkdir "$P/docs/plan/APPROVED"
check "marker that is a folder does not unlock" denied "$P" "$P/src/main.rs"
rmdir "$P/docs/plan/APPROVED"

check "allows file names with @ and + in docs/plan" allowed "$P" "$P/docs/plan/mockups/home@2x+a.png"
check "denies a newline in the path" denied "$P" "$P/docs/plan/$(printf 'a\nb').md"
check "denies a relative path" denied "$P" "docs/plan/a.md"
# Symlinks and aliases, before approval
mkdir -p "$P/src" "$P/.claude/hooks" "$P/.claude/agents"; : > "$P/src/main.rs"; : > "$P/.claude/hooks/plan-gate.sh"
ln -s ../../src/main.rs "$P/docs/plan/link-to-src.md"
ln -s ../.claude "$P/docs/link-to-claude"
ln -s ../.claude "$P/docs/plan/alias"
check "denies a symlink in docs/plan that points at source" denied "$P" "$P/docs/plan/link-to-src.md"
check "denies a path through a symlinked folder" denied "$P" "$P/docs/plan/alias/agents/x.md"
check "denies a symlinked docs folder that points at .claude" denied "$P" "$P/docs/link-to-claude/hooks/plan-gate.sh"
ln "$P/src/main.rs" "$P/docs/plan/hard.md"
check "denies a hard link to a source file in docs/plan before approval" denied "$P" "$P/docs/plan/hard.md"
rm -f "$P/docs/plan/hard.md"
rm -f "$P/docs/plan/link-to-src.md" "$P/docs/plan/alias" "$P/docs/link-to-claude"

# Windows style paths
check "allows backslash docs path" allowed 'C:\Users\bc\proj' 'C:\Users\bc\proj\docs\plan\intent.md'
check "allows docs path with mixed-case drive letter" allowed 'c:\Users\bc\proj' 'C:\Users\bc\proj\docs\plan\a.md'
check "allows docs path with Git Bash style root" allowed '/c/Users/bc/proj' 'C:\Users\bc\proj\docs\plan\a.md'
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
check "denies .claude agents after approval" denied "$P" "$P/.claude/agents/developer.md"
check "denies .claude skills after approval" denied "$P" "$P/.claude/skills/tdd/SKILL.md"
check "denies new file in .claude after approval" denied "$P" "$P/.claude/new.md"
check "allows other docs after approval" allowed "$P" "$P/docs/evals.md"
ln -s ../.claude/hooks/plan-gate.sh "$P/src/sneaky.rs"
ln -s .claude "$P/cfg"
check "denies a symlink to the hook script after approval" denied "$P" "$P/src/sneaky.rs"
check "denies a path through a symlinked folder to .claude after approval" denied "$P" "$P/cfg/hooks/plan-gate.sh"
ln "$P/.claude/hooks/plan-gate.sh" "$P/src/hardlink.rs"
check "denies a hard link to the hook script after approval" denied "$P" "$P/src/hardlink.rs"
ln -s docs/plan/APPROVED "$P/marker-alias"
check "denies a symlink to the marker after approval" denied "$P" "$P/marker-alias"
ln -s ../.claude/agents "$P/src/ag"
check "denies a new file through a link to .claude/agents after approval" denied "$P" "$P/src/ag/new.md"
ln -s ../.claude/settings.local.json "$P/src/dangle.json"
check "denies a dangling link into .claude after approval" denied "$P" "$P/src/dangle.json"
ROOTALIAS=$(mktemp -u); ln -s "$P" "$ROOTALIAS"
check "denies the project reached through an alias of the root after approval" denied "$P" "$ROOTALIAS/.claude/agents/x.md"
check "denies a relative path after approval" denied "$P" ".claude/agents/x.md"
check "denies a newline in the path after approval" denied "$P" "$P/src/$(printf 'a\nb').rs"
check "denies a path outside the project after approval" denied "$P" "/tmp/elsewhere.txt"
rm -f "$ROOTALIAS" "$P/src/ag" "$P/src/dangle.json"
rm -f "$P/src/sneaky.rs" "$P/cfg" "$P/src/hardlink.rs" "$P/marker-alias"
rm "$P/docs/plan/APPROVED"; ln -s ../../src/main.rs "$P/docs/plan/APPROVED"
check "a marker that is a symlink does not unlock" denied "$P" "$P/src/a.rs"
rm -f "$P/docs/plan/APPROVED"; echo "08/12/2026 abc" > "$P/docs/plan/APPROVED"
check "empty input is denied, not allowed" sh -c "printf '' | CLAUDE_PROJECT_DIR='$P' bash '$H/plan-gate.sh' | jq -e '.hookSpecificOutput.permissionDecision==\"deny\"' >/dev/null"

# Root CLAUDE.md and .mcp.json: hand edits only, before and after approval, for every edit tool.
# Only the root files are protected. A CLAUDE.md in a subfolder is a normal file.
mkdir -p "$P/src/sub" "$P/docs/plan"; : > "$P/CLAUDE.md"; : > "$P/.mcp.json"; : > "$P/src/sub/CLAUDE.md"
root_cfg_cases() {
  local tag=$1 f t
  for f in CLAUDE.md .mcp.json; do
    for t in Edit Write MultiEdit; do
      check "$tag: $t to root $f is denied" gp "$t" "{\"file_path\":\"$P/$f\"}"
    done
    check "$tag: NotebookEdit to root $f is denied" gp NotebookEdit "{\"notebook_path\":\"$P/$f\"}"
    check "$tag: denies ./$f via ./ segment" denied "$P" "$P/./$f"
    check "$tag: denies $f via double slash" denied "$P" "$P//$f"
    check "$tag: denies $f via a climb from src" denied "$P" "$P/src/../$f"
    check "$tag: denies a relative $f" denied "$P" "./$f"
    check "$tag: denies $f with a trailing dot" denied "$P" "$P/$f."
  done
  check "$tag: denies claude.md in lower case" denied "$P" "$P/claude.md"
  check "$tag: denies Claude.MD in mixed case" denied "$P" "$P/Claude.MD"
  check "$tag: denies .MCP.JSON in upper case" denied "$P" "$P/.MCP.JSON"
  check "$tag: denies CLAUDE.md with a Windows path" denied 'C:\p' 'C:\p\CLAUDE.md'
  check "$tag: denies .mcp.json with a Git Bash root" denied '/c/p' 'C:\p\.mcp.json'
  ln "$P/CLAUDE.md" "$P/src/hard-claude.md"
  check "$tag: denies a hard link to CLAUDE.md" denied "$P" "$P/src/hard-claude.md"
  rm -f "$P/src/hard-claude.md"
  ln "$P/.mcp.json" "$P/src/hard-mcp.json"
  check "$tag: denies a hard link to .mcp.json" denied "$P" "$P/src/hard-mcp.json"
  rm -f "$P/src/hard-mcp.json"
  ln -s ../CLAUDE.md "$P/src/sym-claude.md"
  check "$tag: denies a symlink to CLAUDE.md" denied "$P" "$P/src/sym-claude.md"
  rm -f "$P/src/sym-claude.md"
  ln -s ../.mcp.json "$P/src/sym-mcp.json"
  check "$tag: denies a symlink to .mcp.json" denied "$P" "$P/src/sym-mcp.json"
  rm -f "$P/src/sym-mcp.json"
  ln -s CLAUDE.md "$P/new-alias.md"
  check "$tag: denies a symlink beside CLAUDE.md" denied "$P" "$P/new-alias.md"
  rm -f "$P/new-alias.md"
  ln -s "$P" "$ROOTALIAS"
  check "$tag: denies CLAUDE.md through an alias of the root" denied "$P" "$ROOTALIAS/CLAUDE.md"
  rm -f "$ROOTALIAS"
}
root_cfg_cases "approved"
check "approved: allows CLAUDE.md in a subfolder" allowed "$P" "$P/src/sub/CLAUDE.md"
check "approved: allows a new .mcp.json in a subfolder" allowed "$P" "$P/src/sub/.mcp.json"
check "approved: allows a file that only starts with CLAUDE.md" allowed "$P" "$P/CLAUDE.md.bak"
check "approved: allows docs/CLAUDE.md" allowed "$P" "$P/docs/CLAUDE.md"
rm -f "$P/docs/plan/APPROVED"
root_cfg_cases "no marker"
check "no marker: allows docs/plan/CLAUDE.md (plan folder rules)" allowed "$P" "$P/docs/plan/CLAUDE.md"
check "no marker: still denies CLAUDE.md in a source subfolder" denied "$P" "$P/src/sub/CLAUDE.md"
echo "08/12/2026 abc" > "$P/docs/plan/APPROVED"
# Edit and Write to .github/workflows stay allowed after approval: planned tasks change CI.
mkdir -p "$P/.github/workflows"; : > "$P/.github/workflows/ci.yml"
check "approved: allows .github/workflows/ci.yml" allowed "$P" "$P/.github/workflows/ci.yml"

# --- format.sh ---
F=$(mktemp -d); trap 'rm -rf "$P" "$F"' EXIT
fmt() { jq -n --arg p "$1" '{hook_event_name:"PostToolUse",tool_name:"Write",tool_input:{file_path:$p}}' | CLAUDE_PROJECT_DIR="$F" bash "$H/format.sh"; }
printf 'fn   main( ){let x=1;println!("{}",x);}\n' > "$F/a.rs"
printf 'a   b\n' > "$F/a.txt"
fmt "$F/a.rs"; rs_rc=$?
check "format.sh exits 0 on a rust file" test "$rs_rc" -eq 0
check "format.sh formats a rust file" grep -q '^fn main() {' "$F/a.rs"
fmt "$F/a.txt"
check "format.sh leaves other files alone" test "$(cat "$F/a.txt")" = "a   b"
check "format.sh exits 0 for a missing file" fmt "$F/none.rs"
O=$(mktemp -d); printf 'fn   x( ){}\n' > "$O/outside.rs"
fmt_outside() { jq -n --arg p "$O/outside.rs" '{tool_input:{file_path:$p}}' | CLAUDE_PROJECT_DIR="$F" bash "$H/format.sh"; grep -q 'fn   x' "$O/outside.rs"; }
check "format.sh ignores a rust file outside the project" fmt_outside
rm -rf "$O"
# Edition comes from the nearest Cargo.toml, so edition 2024 style is used for a 2024 member crate.
mkdir -p "$F/crates/m/src"; printf '[package]\nname="m"\nedition = "2024"\n' > "$F/crates/m/Cargo.toml"
printf 'use std::{io, Read as R, alpha};\nfn   f( ){}\n' > "$F/crates/m/src/lib.rs"
fmt "$F/crates/m/src/lib.rs"
check "format.sh uses the nearest Cargo.toml edition" grep -q '^use std::{Read as R, alpha, io};' "$F/crates/m/src/lib.rs"
printf 'mod child;\nfn   f( ){}\n' > "$F/crates/m/src/other.rs"; printf 'fn   child( ){}\n' > "$F/crates/m/src/child.rs"
fmt "$F/crates/m/src/other.rs"
check "format.sh does not rewrite child modules" grep -q 'fn   child' "$F/crates/m/src/child.rs"
check "format.sh exits 0 on malformed input" sh -c "printf 'nope' | CLAUDE_PROJECT_DIR='$F' bash '$H/format.sh'"

# --- review-check.sh ---
R=$(mktemp -d); trap 'rm -rf "$P" "$F" "$R"' EXIT; mkdir -p "$R/docs/plan"
stopcheck() { printf '{"hook_event_name":"Stop","stop_hook_active":false}' | CLAUDE_PROJECT_DIR="$R" bash "$H/review-check.sh"; }
blocked() { out=$(stopcheck); [ $? -eq 0 ] && [ "$(printf '%s' "$out" | jq -r '.decision')" = block ]; }
allowed_stop() { out=$(stopcheck); [ $? -eq 0 ] && [ -z "$out" ]; }
check "review-check allows stopping with no progress file" allowed_stop
printf '| task | status | turn | verdicts |\n|---|---|---|---|\n| T1 | done | 1 | PASS, PASS |\n| T2 | reviewed | 2 | PASS, PASS |\n' > "$R/docs/plan/progress.md"
check "review-check allows stopping when nothing is built" allowed_stop
printf '| T1 | reviewed | 3 | code: CHANGES, sec: PASS |\n' > "$R/docs/plan/progress.md"
check "review-check allows the turn 3 stop when the row is reviewed" allowed_stop
printf '| T1.1 | building | 0 | |\n' > "$R/docs/plan/progress.md"
check "review-check allows stopping while a developer call is still running (building)" allowed_stop
printf '| T1.1 | reviewed | 3 | code: CHANGES, sec: PASS |\n' > "$R/docs/plan/progress.md"
printf '| T3 | built | 1 | |\n' >> "$R/docs/plan/progress.md"
check "review-check blocks while a task is built" blocked
check "block reason names the task" sh -c "printf '{}' | CLAUDE_PROJECT_DIR='$R' bash '$H/review-check.sh' | jq -r .reason | grep -q T3"
printf '| T4 | `Built` | 1 | |\n' > "$R/docs/plan/progress.md"
check "review-check blocks on backticks and capitals" blocked
printf '| <> | built | 1 | |\n' > "$R/docs/plan/progress.md"
check "review-check blocks when the id is all stripped characters" blocked
printf '| T3<"x"> | built | 1 | |\n' > "$R/docs/plan/progress.md"
check "block output stays valid JSON with odd task ids" sh -c "printf '{}' | CLAUDE_PROJECT_DIR='$R' bash '$H/review-check.sh' | jq -e .decision >/dev/null"
no_root_stop() { out=$(printf '{}' | env -u CLAUDE_PROJECT_DIR bash "$H/review-check.sh"); [ $? -eq 0 ] && [ -z "$out" ]; }
check "review-check allows stopping when CLAUDE_PROJECT_DIR is unset" no_root_stop

# NotebookEdit after approval: source allowed, .claude and the marker refused
mkdir -p "$P/docs/plan" "$P/src"; : > "$P/docs/plan/APPROVED"
check "NotebookEdit to source is allowed after approval" nb_allowed "$P/src/a.ipynb"
check "NotebookEdit to .claude is denied after approval" gp NotebookEdit "{\"notebook_path\":\"$P/.claude/settings.json\"}"
check "NotebookEdit to the marker is denied after approval" gp NotebookEdit "{\"notebook_path\":\"$P/docs/plan/APPROVED\"}"
rm -f "$P/docs/plan/APPROVED"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]

