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
# An approved marker carries the blob hash of plan.md on line 2, or the gate treats the approval as stale.
printf 'plan\n' > "$P/docs/plan/plan.md"; PLANHASH=$(git hash-object -- "$P/docs/plan/plan.md")
check "allows docs path without marker" allowed "$P" "$P/docs/plan/intent.md"
check "denies .claude agents without marker" denied "$P" "$P/.claude/agents/x.md"
check "denies .claude skills without marker" denied "$P" "$P/.claude/skills/x/SKILL.md"
check "denies other docs files without marker" denied "$P" "$P/docs/notes.md"
check "denies learningſ.md without marker (A5 sec-2)" denied "$P" "$P/docs/plan/learning$(printf '\305\277').md"
check "denies learnings.md without marker (A5)" denied "$P" "$P/docs/plan/learnings.md"
check "denies learnings.md in other case without marker (A5)" denied "$P" "$P/docs/plan/Learnings.MD"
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
check "denies the progress sidecar before approval" denied "$P" "$P/docs/plan/.progress-seen"
printf 'x\n' > "$P/docs/plan/APPROVED"
check "denies learnings.md after approval (A5)" denied "$P" "$P/docs/plan/learnings.md"
check "denies learnings.md in other case after approval (A5)" denied "$P" "$P/docs/plan/LEARNINGS.md"
check "denies a non-ASCII name under docs/plan after approval (A5 sec-2)" denied "$P" "$P/docs/plan/learning$(printf '\305\277').md"
check "learnings deny reason names the file and the Bash route (A5 code-1)" sh -c "jq -n --arg p '$P/docs/plan/learnings.md' '{tool_name:\"Write\",tool_input:{file_path:\$p}}' | CLAUDE_PROJECT_DIR='$P' bash '$H/plan-gate.sh' | jq -r '.hookSpecificOutput.permissionDecisionReason' | grep -qF 'Bash command after the owner' "
check "denies a non-ASCII folder in front of docs/plan after approval (A5 sec-4)" denied "$P" "$P/doc$(printf '\305\277')/plan/learnings.md"
check "denies a non-ASCII folder below docs after approval (A5 sec-4)" denied "$P" "$P/docs/pl$(printf '\305\277')n/learnings.md"
check "approved: reason says a docs/plan name needs plain ASCII, with the comma (A5 code-12)" sh -c "$(declare -f gate); H='$H'; gate '$P' '$P/docs/plan/learning$(printf '\305\277').md' | grep -qF 'docs/plan name'"
printf 'x\n' > "$P/docs/plan/learnings.md"; mkdir -p "$P/src"; ln "$P/docs/plan/learnings.md" "$P/src/x.md"
check "denies a hard link to learnings.md after approval (A5 code-10)" denied "$P" "$P/src/x.md"
rm -f "$P/src/x.md" "$P/docs/plan/learnings.md"
check "still allows deferred.md after approval (A5)" allowed "$P" "$P/docs/plan/deferred.md"
rm -f "$P/docs/plan/APPROVED"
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

printf '08/12/2026 abc\n%s\n' "$PLANHASH" > "$P/docs/plan/APPROVED"
plain_form_cases "approved"
check "denies marker with ./ segment after approval" denied "$P" "$P/docs/plan/./APPROVED"
check "denies marker with double slash after approval" denied "$P" "$P//docs/plan/APPROVED"
check "denies climb to settings after approval" denied "$P" "$P/src/../.claude/settings.json"
check "denies ./ path to hook script after approval" denied "$P" "$P/./.claude/hooks/plan-gate.sh"
check "denies climb to hook script after approval" denied "$P" "$P/src/../.claude/hooks/plan-gate.sh"
check "still denies the marker after approval" denied "$P" "$P/docs/plan/APPROVED"
check "still denies the hook script after approval" denied "$P" "$P/.claude/hooks/plan-gate.sh"
check "still denies settings.json after approval" denied "$P" "$P/.claude/settings.json"
check "denies the progress sidecar after approval" denied "$P" "$P/docs/plan/.progress-seen"
check "denies a progress sidecar temp file after approval" denied "$P" "$P/docs/plan/.progress-seen.AbC123"
check "denies the progress sidecar in other case after approval" denied "$P" "$P/docs/plan/.Progress-Seen"
check "Edit payload to the sidecar is denied after approval" sh -c "jq -n --arg p '$P/docs/plan/.progress-seen' '{tool_name:\"Edit\",tool_input:{file_path:\$p}}' | CLAUDE_PROJECT_DIR='$P' bash '$H/plan-gate.sh' | jq -e '.hookSpecificOutput.permissionDecision==\"deny\"' >/dev/null"
check "still allows progress.md after approval" allowed "$P" "$P/docs/plan/progress.md"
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
rm -f "$P/docs/plan/APPROVED"; printf '08/12/2026 abc\n%s\n' "$PLANHASH" > "$P/docs/plan/APPROVED"
check "empty input is denied, not allowed" sh -c "printf '' | CLAUDE_PROJECT_DIR='$P' bash '$H/plan-gate.sh' | jq -e '.hookSpecificOutput.permissionDecision==\"deny\"' >/dev/null"

# Root CLAUDE.md, CLAUDE.local.md and .mcp.json: hand edits only, before and after approval, for every edit tool.
# Only the root files are protected. A CLAUDE.md in a subfolder is a normal file.
# prot checks the deny reason too, so a case passes only when the protected-file rule fired and not another check.
mkdir -p "$P/src/sub" "$P/docs/plan"; : > "$P/CLAUDE.md"; : > "$P/CLAUDE.local.md"; : > "$P/.mcp.json"; : > "$P/src/sub/CLAUDE.md"
reason_has() { jq -r '.hookSpecificOutput.permissionDecisionReason // empty' | grep -qF "$1"; }
prot() { gate "$1" "$2" | reason_has "Protected file"; }
gpp() { jq -n --arg t "$1" --argjson ti "$2" '{tool_name:$t,tool_input:$ti}' | CLAUDE_PROJECT_DIR="$P" bash "$H/plan-gate.sh" | reason_has "Protected file"; }
root_cfg_cases() {
  local tag=$1 f t
  for f in CLAUDE.md CLAUDE.local.md .mcp.json; do
    for t in Edit Write MultiEdit; do
      check "$tag: $t to root $f is refused as protected" gpp "$t" "{\"file_path\":\"$P/$f\"}"
    done
    check "$tag: NotebookEdit to root $f is refused as protected" gpp NotebookEdit "{\"notebook_path\":\"$P/$f\"}"
    check "$tag: ./ segment before $f is refused as protected" prot "$P" "$P/./$f"
    check "$tag: double slash before $f is refused as protected" prot "$P" "$P//$f"
  done
  check "$tag: claude.md in lower case is refused as protected" prot "$P" "$P/claude.md"
  check "$tag: Claude.MD in mixed case is refused as protected" prot "$P" "$P/Claude.MD"
  check "$tag: .MCP.JSON in upper case is refused as protected" prot "$P" "$P/.MCP.JSON"
  check "$tag: CLAUDE.LOCAL.MD in upper case is refused as protected" prot "$P" "$P/CLAUDE.LOCAL.MD"
  check "$tag: CLAUDE.md with a Windows path is refused as protected" prot 'C:\p' 'C:\p\CLAUDE.md'
  check "$tag: .mcp.json with a Git Bash root is refused as protected" prot '/c/p' 'C:\p\.mcp.json'
  for f in CLAUDE.md CLAUDE.local.md .mcp.json; do
    ln "$P/$f" "$P/src/hard-link"
    check "$tag: a hard link to $f is refused as protected" prot "$P" "$P/src/hard-link"
    rm -f "$P/src/hard-link"
    ln -s "../$f" "$P/src/sym-link"
    check "$tag: a symlink to $f is denied" denied "$P" "$P/src/sym-link"
    rm -f "$P/src/sym-link"
  done
  check "$tag: a relative CLAUDE.md is denied" denied "$P" "./CLAUDE.md"
}
root_cfg_cases "approved"
check "approved: allows CLAUDE.md in a subfolder" allowed "$P" "$P/src/sub/CLAUDE.md"
check "approved: allows a new .mcp.json in a subfolder" allowed "$P" "$P/src/sub/.mcp.json"
check "approved: allows a file that only starts with CLAUDE.md" allowed "$P" "$P/CLAUDE.md.bak"
check "approved: allows docs/CLAUDE.md" allowed "$P" "$P/docs/CLAUDE.md"
check "approved: allows an ordinary root file" allowed "$P" "$P/Cargo.toml"
check "approved: allows a root file with a space" allowed "$P" "$P/release notes.md"
check "approved: allows a root file with @ and +" allowed "$P" "$P/a@b+c-d_e.txt"
check "approved: denies a non-ASCII root file name (.mcp.jſon)" denied "$P" "$P/.mcp.jſon"
check "approved: denies a non-ASCII root file name (CLAUDE.local.mdſ)" denied "$P" "$P/CLAUDE.local.mdſ"
check "approved: S2 refusal gives its own reason" sh -c "$(declare -f gate reason_has); H='$H'; gate '$P' '$P/.mcp.jſon' | reason_has 'root file name'"
check "approved: allows a non-ASCII name below the root" allowed "$P" "$P/src/café.rs"
rm -f "$P/docs/plan/APPROVED"
root_cfg_cases "no marker"
check "no marker: allows docs/plan/CLAUDE.md (plan folder rules)" allowed "$P" "$P/docs/plan/CLAUDE.md"
check "no marker: still denies CLAUDE.md in a source subfolder" denied "$P" "$P/src/sub/CLAUDE.md"
printf '08/12/2026 abc\n%s\n' "$PLANHASH" > "$P/docs/plan/APPROVED"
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
printf '| T1.1 | building | 0 | base: 0123456789abcdef0123456789abcdef01234567 |\n' > "$R/docs/plan/progress.md"
check "review-check allows stopping on a building row that carries a base sha" allowed_stop
printf '| T1.1 | built | 1 | base: 0123456789abcdef0123456789abcdef01234567 |\n' > "$R/docs/plan/progress.md"
check "review-check blocks a built row that carries a base sha" blocked
printf '| T1.1 | reviewing | 1 | base: 0123456789abcdef0123456789abcdef01234567 |\n' > "$R/docs/plan/progress.md"
check "review-check allows stopping while reviewers run (reviewing)" allowed_stop
printf '| T1.1 | reviewing | 1 | base: 0123456789abcdef0123456789abcdef01234567 |\n| T2 | built | 1 | base: 0123456789abcdef0123456789abcdef01234567 |\n' > "$R/docs/plan/progress.md"
check "review-check still blocks a built row beside a reviewing row, and names only the built one" sh -c "printf '{}' | CLAUDE_PROJECT_DIR='$R' bash '$H/review-check.sh' | jq -r .reason | grep -q 'T2' && ! printf '{}' | CLAUDE_PROJECT_DIR='$R' bash '$H/review-check.sh' | jq -r .reason | grep -q 'T1.1'"
printf '| T1.1 | reviewed | 3 | code: CHANGES, sec: PASS |\nrepro-before: "x | y | built | z"\n' > "$R/docs/plan/progress.md"
check "review-check ignores pipes in a below-table quote" allowed_stop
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

# --- progress-check.sh ---
G=$(mktemp -d); trap 'rm -rf "$P" "$F" "$R" "$G"' EXIT; mkdir -p "$G/docs/plan"
GP="$G/docs/plan/progress.md"; GS="$G/docs/plan/.progress-seen"
SHA=0123456789abcdef0123456789abcdef01234567
pcheck() { printf '{"hook_event_name":"Stop"}' | CLAUDE_PROJECT_DIR="$G" bash "$H/progress-check.sh"; }
pblocked() { out=$(pcheck); [ $? -eq 0 ] && [ "$(printf '%s' "$out" | jq -r '.decision')" = block ]; }
pallowed() { out=$(pcheck); [ $? -eq 0 ] && [ -z "$out" ]; }
rows() { rm -f "$GS"; printf '%s\n' "$@" > "$GP"; }
rm -f "$GS"
no_env_pc() { out=$(printf '{}' | env -u CLAUDE_PROJECT_DIR bash "$H/progress-check.sh"); [ $? -eq 0 ] && [ -z "$out" ]; }
check "progress-check is silent when CLAUDE_PROJECT_DIR is unset" no_env_pc
rm -f "$GP"
check "progress-check is silent with no progress file" pallowed
rows '| task | state | turn | cell |' '|---|---|---|---|' 'free text' "| T1 | done | 1 | base: $SHA, code: PASS, sec: PASS |" "| T2 | reviewed | 3 | base: $SHA, code: CHANGES, sec: PASS |" "| T3 | \`building\` | 0 | base: $SHA |"
check "progress-check passes valid rows silently" pallowed
rows "| T1 | reviewed | 1 | base: $SHA, head: $SHA, code: PASS, sec: PASS |"
check "progress-check accepts a head: field after base" pallowed
rows "| T1 | reviewing | 1 | base: $SHA |"
check "progress-check accepts a reviewing row" pallowed
rows "| T1 | done | 1 | base: $SHA |"
check "progress-check blocks a done row that skipped review (no verdicts)" pblocked
rows "| T1 | done | 1 | base: $SHA, code: PASS |"
check "progress-check blocks a done row with only one PASS" pblocked
rows "| T1 | started | 0 | base: $SHA |"
check "progress-check blocks an unknown state" pblocked
rows "| T1 | reviewed | 4 | base: $SHA, code: CHANGES |"
check "progress-check blocks turn 4 without an owner quote" pblocked
rows "| T1 | reviewed | 4 | base: $SHA, msg: \"go on\" |"
check "progress-check allows turn 4 with an owner quote" pallowed
rows "| T1 | reviewed | 5 | base: $SHA, msg: \"go on\" |"
check "progress-check blocks turn 5" pblocked
rows "| T1 | reviewed | x | base: $SHA |"
check "progress-check blocks a non-numeric turn" pblocked
rows "| T1 | building | 0 | no base here |"
check "progress-check blocks a missing base" pblocked
rows "| T1 | building | 0 | base: ${SHA%?} |"
check "progress-check blocks a 39 hex base" pblocked
rows "| T1 | building | 0 | base: ${SHA}a |"
check "progress-check blocks a 41 hex base" pblocked
rows "| T1 | done | 1 | base: $SHA, code: PASS |"
check "progress-check blocks done without both PASS" pblocked
rows "| T1 | done | 4 | base: $SHA, owner accepted B1, 24/11/2026, msg: \"fine\" |"
check "progress-check allows done by owner accepted with a quote" pallowed
rows "| T1 | done | 3 | base: $SHA, owner accepted B1, 24/11/2026 |"
check "progress-check blocks owner accepted without a quote" pblocked
rows "| slice S1 | judged-fail | 24/11/2026 |"
check "progress-check blocks judged-fail with no follow-up" pblocked
rows "| slice S1 | judged-fail | 24/11/2026 |" "| S1-fix1 | building | 0 | base: $SHA |"
check "progress-check allows judged-fail followed by a fix row" pallowed
rows "| slice S1 | judged-fail | 24/11/2026 |" "| slice S1 | accepted with open criteria: AC1 | 24/11/2026 | msg: \"ok\" |"
check "progress-check allows judged-fail followed by acceptance" pallowed
rows "| S1-fix1 | building | 0 | base: $SHA |" "| slice S1 | judged-fail | 24/11/2026 |"
check "progress-check blocks a fix row that comes before the judged-fail" pblocked
rows "| slice S1 | accepted with open criteria: AC1 | 24/11/2026 |"
check "progress-check blocks acceptance without a quote" pblocked
# Sidecar. Deliberately no one-step transition check: Stop fires once per turn, so building to done in one turn is legal.
rows "| T1 | reviewed | 2 | base: $SHA, code: CHANGES |"; pcheck >/dev/null
check "progress-check writes the sidecar after a clean check" grep -qx 'T1 reviewed 2' "$GS"
rows "| T1 | reviewed | 1 | base: $SHA, code: CHANGES |"; printf '# nogit\nT1 reviewed 2\n' > "$GS"
check "progress-check blocks a turn that decreases" pblocked
rows "| T9 | building | 0 | base: $SHA |"; printf '# nogit\nT1 reviewed 2\n' > "$GS"
check "progress-check blocks a deleted row" pblocked
rows "| T1 | reviewed | 1 | base: $SHA, code: CHANGES |"; printf '# nogit\nT1 done 1\n' > "$GS"
check "progress-check blocks a done row that reverts" pblocked
rows "| T1 | done | 1 | base: $SHA, code: PASS, sec: PASS |"; printf '# nogit\nT1 building 0\n' > "$GS"
check "progress-check allows building to done in one step" pallowed
rows "| T1 | bogus | 1 | base: $SHA |"; printf '# nogit\nT1 building 0\n' > "$GS"; pcheck >/dev/null
check "progress-check leaves the sidecar alone when it blocks" grep -qx 'T1 building 0' "$GS" && ! grep -q bogus "$GS"
rows '| task | state | turn | cell |' '|---|---|---|---|' "| T1 | reviewed | 2 | base: $SHA, code: CHANGES |" 'repro-before: "the page said msg: "x" then failed"' 'repro-after: "it works"' 'FIX-2 removed by owner: "drop it"'
check "progress-check allows below-table repro and removed by owner lines" pallowed
rows '| task | state | turn | cell |' '|---|---|---|---|' "| T1 | reviewed | 2 | base: $SHA, code: CHANGES |" 'repro-before: "the page said msg: "x" then failed"' 'repro-after: "it works"' 'FIX-2 removed by owner: "drop it"'; pcheck >/dev/null
check "progress-check writes the sidecar with below-table lines present" grep -qx 'T1 reviewed 2' "$GS"
rows "| T1 | building | 0 | base: $SHA |"; rm -f "$GS"; printf 'T1 done 3\n' > "$G/seen-target"; ln -s "$G/seen-target" "$GS"
check "progress-check ignores a symlinked sidecar" pallowed
check "progress-check does not write through a symlinked sidecar" test "$(cat "$G/seen-target")" = 'T1 done 3'
rm -f "$GS" "$G/seen-target"
rows "| T3<\"x\"\\\\> | bogus | 9 | |"
check "progress-check keeps JSON valid with odd ids" sh -c "printf '{}' | CLAUDE_PROJECT_DIR='$G' bash '$H/progress-check.sh' | jq -e .decision >/dev/null"
rows "| $(printf 'A%.0s' $(seq 1 300)) | bogus | 9 | |" "| B$(printf 'B%.0s' $(seq 1 300)) | bogus | 9 | |"
check "progress-check caps the reason length" sh -c "[ \$(printf '{}' | CLAUDE_PROJECT_DIR='$G' bash '$H/progress-check.sh' | jq -r .reason | wc -c) -le 420 ]"
rows "| T1 | built | 1 | base: $SHA |" "| T2 | bogus | 0 | base: $SHA |"
both_hooks() { a=$(pcheck); b=$(printf '{}' | CLAUDE_PROJECT_DIR="$G" bash "$H/review-check.sh"); printf '%s' "$a" | jq -e .decision >/dev/null && printf '%s' "$b" | jq -e .decision >/dev/null; }
check "both Stop hooks can run together" both_hooks

# Row validation, sidecar handling and failure modes.
rows "| T1 | reviewed | 1 | base: $SHA, code: CHANGES |"; printf '# nogit\nx","decision":"approve","y":" done 1\nT1 reviewed 0\n' > "$GS"
rows_bad() { printf '%s\n' "| T1 | bogus | 0 | base: $SHA |" > "$GP"; }
rows_bad; printf '# nogit\nx","decision":"approve","y":" done 1\n' > "$GS"
check "hostile sidecar ids are dropped and the block stays valid JSON" sh -c "printf '{}' | CLAUDE_PROJECT_DIR='$G' bash '$H/progress-check.sh' | jq -e '.decision==\"block\"' >/dev/null"
rows "| T1 | building | 0 | base: $SHA |"; printf '# otherbranch\nT1 done 3\n' > "$GS"
check "a different branch key skips the monotonic checks" pallowed
check "the sidecar is rewritten with the new key" sh -c "head -1 '$GS' | grep -qx '# nogit'"
rows "| T1 | building | 0 | base: $SHA |"; printf '# nogit\nT1 done 3\n' > "$GS"
check "removed, decreased and left-done reasons say to ask the owner and delete the sidecar" sh -c "printf '{}' | CLAUDE_PROJECT_DIR='$G' bash '$H/progress-check.sh' | jq -r .reason | grep -q 'ask them and then delete docs/plan/.progress-seen'"
BS="$G/b\\tx"; mkdir -p "$BS/docs/plan"; printf '%s\n' "| T1 | building | 0 | base: $SHA |" > "$BS/docs/plan/progress.md"
bs_run() { printf '{}' | CLAUDE_PROJECT_DIR="$BS" bash "$H/progress-check.sh"; }
bs_ok() { out=$(bs_run); [ $? -eq 0 ] && [ -z "$out" ] && grep -qx "T1 building 0" "$BS/docs/plan/.progress-seen"; }
check "a backslash in CLAUDE_PROJECT_DIR still works and writes the sidecar" bs_ok
SH=$(mktemp -d); printf '#!/bin/sh\nexit 2\n' > "$SH/awk"; chmod +x "$SH/awk"
awk_fail() { out=$(printf '{}' | PATH="$SH:$PATH" CLAUDE_PROJECT_DIR="$G" bash "$H/progress-check.sh"); printf '%s' "$out" | jq -e '.decision=="block" and (.reason|test("could not read"))' >/dev/null; }
check "an awk failure blocks instead of passing" awk_fail
check "an awk failure leaves no temp file" sh -c "! ls '$G/docs/plan/' | grep -q 'progress-seen\.'"
rm -rf "$SH"
rows "| slice S1 | judged-fail | 24/11/2026 |" "| slice S1 | accepted with open criteria: AC1, AC2 | 24/11/2026 | msg: \"ok\" |"
check "the step 6 slice row formats pass" pallowed
rows "| slice S1 | accepted walking skeleton | 29/11/2026 | msg: \"looks good\" |"
check "the walking skeleton approval row with a quote passes (D2)" pallowed
rows "| slice S1 | accepted walking skeleton | 29/11/2026 |"
check "the walking skeleton approval row without a quote is blocked (D2)" pblocked
rows "| slice S1 | judged-fail | 29/11/2026 |" "| slice S1 | accepted walking skeleton | 29/11/2026 | msg: \"looks good\" |"
check "a walking skeleton approval does not clear a judged-fail (D2)" pblocked
rows "| slice S1 | judged-fail | 29/11/2026 |" "| slice S1 | accepted  walking   skeleton | 29/11/2026 | msg: \"looks good\" |"
check "extra spaces in the approval state do not clear a judged-fail (D2)" pblocked
rows "| slice S1 | accepted anything | 29/11/2026 | msg: \"ok\" |"
check "an accepted state with free text stays allowed as main allowed it (D2)" pallowed
rows "| slice S1 | judged-fail | 29/11/2026 |" "| slice S1 | accepted, AC1 | 29/11/2026 | msg: \"ok\" |"
check "hand-written state accepted, AC1 stays allowed and clears a judged-fail (D2)" pallowed
rows "| slice S1 | judged-fail | 29/11/2026 |" "| slice S1 | accepted. | 29/11/2026 | msg: \"ok\" |"
check "hand-written state accepted. stays allowed and clears a judged-fail (D2)" pallowed
rows "| slice S1 | judged-fail | 29/11/2026 |" "| slice S1 | accepted; | 29/11/2026 | msg: \"ok\" |"
check "hand-written state accepted; stays allowed and clears a judged-fail (D2)" pallowed
rows "| slice S1 | judged-fail | 29/11/2026 |" "| slice S1 | accepted(AC1) | 29/11/2026 | msg: \"ok\" |"
check "hand-written state accepted(AC1) stays allowed and clears a judged-fail (D2)" pallowed
rows "| slice S1 | judged-fail | 29/11/2026 |" "| slice S1 | accepted/AC1 | 29/11/2026 | msg: \"ok\" |"
check "hand-written state accepted/AC1 stays allowed and clears a judged-fail (D2)" pallowed
rows "| slice S1 | judged-fail | 29/11/2026 |" "| slice S1 | accepted_with_open | 29/11/2026 | msg: \"ok\" |"
check "hand-written state accepted_with_open stays allowed and clears a judged-fail (D2)" pallowed
rows "| slice S1 | judged-fail | 29/11/2026 |" "| slice S1 | acceptedx | 29/11/2026 | msg: \"ok\" |"
check "hand-written state acceptedx stays allowed and clears a judged-fail (D2)" pallowed
rows "| slice S1 | judged-fail | 29/11/2026 |" "| slice S1 | accepted_walking_skeleton | 29/11/2026 | msg: \"ok\" |"
check "accepted_walking_skeleton counts as the skeleton form and does not clear a judged-fail (D2)" pblocked
rows "| slice S1 | accepted_walking_skeleton | 29/11/2026 |"
check "accepted_walking_skeleton without a quote is blocked (D2)" pblocked
rows "| slice S1 | judged-fail | 29/11/2026 |" "| slice S1 | accepted | 29/11/2026 | msg: \"ok\" |"
check "plain accepted with a quote stays allowed and clears a judged-fail (D2)" pallowed
rows "| slice S1 | accepted: AC1 | 29/11/2026 | msg: \"ok\" |"
check "accepted with a colon stays allowed (D2)" pallowed
rows "| slice S1 | **accepted** | 29/11/2026 | msg: \"ok\" |"
check "bold accepted stays allowed (D2)" pallowed
rows "| slice S1 | accepted with open criteria: AC1 | 29/11/2026 | msg: \"ok\" |"
check "accepted with open criteria stays allowed (D2)" pallowed
rows "| slice S1 | accepted walking skeleton extra | 29/11/2026 | msg: \"ok\" |"
check "walking skeleton match is anchored, a trailing word still passes as that form (D2)" pallowed
rows "| slice S1 | accepted walkingskeleton | 29/11/2026 | msg: \"ok\" |"
check "a near miss of the walking skeleton form is blocked (D2)" pblocked
rows "| T1 | done | 4 | base: $SHA, code: PASS, sec: PASS, msg: \"go on\" |"
check "a turn 4 done row with PASS, PASS and the quote passes" pallowed
rows "| T1 | done | 4 | base: $SHA, code: PASS, sec: PASS |"
check "a turn 4 done row without the quote blocks" pblocked
rows "| T1 | done | 5 | base: $SHA, code: PASS, sec: PASS, msg: \"go on\" |"
check "turn 5 blocks even with PASS, PASS and a quote" pblocked
rows "| T1 | done | 3 | base: $SHA, code: PASS, sec: PASS, deferred: 1, closed: code-1@2f, code-2@3d, sec-1@3a |" "| T2 | done | 1 | base: $SHA, code: PASS, sec: PASS, closed: none |"
check "a done row carrying closed: ids and turns passes (D4)" pallowed
rows "| T1 | done | 3 | base: $SHA, code: CHANGES, sec: PASS, closed: code-1@2f |"
check "a closed: field does not stand in for PASS on both reviewers (D4)" pblocked
rows "| T1 | done | 2 | base: $SHA, code: PASS, sec: PASS, closed: code-1@2f, sec-1@1d, msg: \"ok\" |"
check "a closed: field before an owner quote passes (D4)" pallowed
for bad in "code-1@0f" "code-1@1a" "code-1@2" "code-1@2x" "none, code-1@1f" "text-1@1f" "code-1@3f" "code-1@1f,sec-1@1f"; do
  rows "| T1 | done | 2 | base: $SHA, code: PASS, sec: PASS, closed: $bad |"
  check "a malformed or too-late closed: ($bad) blocks (D4)" pblocked
done
rows "| T1 | done | 2 | base: $SHA, code: PASS, sec: PASS, closed: code-1@2a, sec-1@1w, code-2@2f |"
check "closed: accepts a at the row turn and w (D4)" pallowed
rows "| T1 | done | 2 | base: $SHA, code: PASS, sec: PASS, msg: \"it was closed: yes\" |"
check "an owner quote containing closed: with no field passes (D4)" pallowed
rows "| T1 | done | 3 | base: $SHA, code: PASS, sec: PASS, msg: \"it was closed: yes\", closed: code-1@3a |"
check "that quote followed by a closed: field passes (D4)" pallowed
rows "| T1 | done | 2 | base: $SHA, code: PASS, sec: PASS, unclosed: foo |"
check "unclosed: is not treated as the field (D4)" pallowed
rows "| T1 | done | 2 | base: $SHA, code: PASS, sec: PASS, CR-6 closed: owner approved the change, closed: code-1@2f |"
check "an old free-text note containing closed: before the field passes (D4)" pallowed
rows "| T1 | done | 2 | base: $SHA, code: PASS, sec: PASS, note CR-6 closed: owner approved the change |"
check "free text with closed: and no field passes (D4)" pallowed
rows "| T1 | done | 2 | base: $SHA, code: PASS, sec: PASS, CR-6 closed: owner approved, closed: code-1@3f |"
check "a real closed: field after an old note is still checked (D4)" pblocked
rows "$(printf '| T1 | done | 2 | base: %s, code: PASS, sec: PASS, closed: code-1@2f |\r' "$SHA")"
check "a CRLF row with closed: passes (D4)" pallowed
rows "| T1 | building | 0 | xbase: $SHA |"
check "base must start a word" pblocked
rows "| T1 |  | 0 | base: $SHA |"
check "an empty state cell blocks" pblocked
rows "| T1 | building | 0 | base: $SHA |" "| T1 | built | 1 | base: $SHA |"
check "a duplicate task id blocks" pblocked
rows "| slice S.1 | judged-fail | 24/11/2026 |" "| SX1-fix1 | building | 0 | base: $SHA |"
check "a dot in the slice id is not a wildcard in the fix row match" pblocked
rows "| T1 | built | 1 | base: ${SHA%?} |"
check "the block reason tells the model to ask the owner" sh -c "printf '{}' | CLAUDE_PROJECT_DIR='$G' bash '$H/progress-check.sh' | jq -r .reason | grep -q 'ask the owner'"
rm -f "$GS"

# NotebookEdit after approval: source allowed, .claude and the marker refused
mkdir -p "$P/docs/plan" "$P/src"; printf '08/12/2026 abc\n%s\n' "$PLANHASH" > "$P/docs/plan/APPROVED"
check "NotebookEdit to source is allowed after approval" nb_allowed "$P/src/a.ipynb"
check "NotebookEdit to .claude is denied after approval" gp NotebookEdit "{\"notebook_path\":\"$P/.claude/settings.json\"}"
check "NotebookEdit to the marker is denied after approval" gp NotebookEdit "{\"notebook_path\":\"$P/docs/plan/APPROVED\"}"
rm -f "$P/docs/plan/APPROVED"

# --- plan-approval/check-owners.sh ---
CO="$ROOT/template/.claude/skills/plan-approval/check-owners.sh"
# plan_with <dir> <deferred lines>: AC-1 to AC-3 are defined, AC-1 and AC-2 are in task rows, AC-3 is only in prose.
plan_with() {
  mkdir -p "$1/docs/plan"
  printf '%s\n' '# Plan' '' '## UX and acceptance criteria' '' '- AC-1: a' '- AC-2: b' '- AC-3: c' '' \
    '## Slices and tasks' '' 'AC-3 is mentioned here in prose only.' '' '| Task id | Slice | AC ids | Files | Size | Properties |' '|---|---|---|---|---|---|' \
    '| T1 | S1 | AC-1 | a.rs | 10 | x |' '| T2 | S1 | AC-2, AC-9 | b.rs | 10 | y |' '' '## Deferred acceptance criteria' '' "${@:2}" > "$1/docs/plan/plan.md"
}
O=$(mktemp -d); trap 'rm -rf "$P" "$O"' EXIT
plan_with "$O/a" '(none)'
check "check-owners fails and names the orphan id" sh -c "(cd '$O/a' && out=\$(bash '$CO'); rc=\$?; [ \"\$out\" = 'UNOWNED: AC-3' ] && [ \$rc -ne 0 ])"
plan_with "$O/b" '- AC-3: needs a real device, planned for the next release'
check "check-owners passes when an id is deferred with a reason" sh -c "(cd '$O/b' && [ \"\$(bash '$CO')\" = 'UNOWNED: none' ])"
plan_with "$O/c" '- AC-3:' '- AC-3: '
check "check-owners counts a deferred id with no reason as unowned" sh -c "(cd '$O/c' && bash '$CO' | grep -qx 'UNOWNED: AC-3')"
plan_with "$O/d" '- AC-3: later'; sed -i 's/$/\r/' "$O/d/docs/plan/plan.md"
check "check-owners works with CRLF files" sh -c "(cd '$O/d' && [ \"\$(bash '$CO')\" = 'UNOWNED: none' ])"
mkdir -p "$O/e"
check "check-owners exits 2 with a message when plan.md is missing" sh -c "(cd '$O/e' && out=\$(bash '$CO' 2>&1); rc=\$?; [ \$rc -eq 2 ] && printf '%s' \"\$out\" | grep -q 'Cannot read')"
check "check-owners is executable plain bash with no eval or network" sh -c "[ -x '$CO' ] && head -1 '$CO' | grep -q bash && ! grep -qE 'eval|curl|wget' '$CO'"
# co <dir>: prints "<stdout>|<exit code>" from a run in that project.
co() { (cd "$1" && out=$(bash "$CO" 2>/dev/null); echo "$out|$?"); }
# mkplan <dir> <lines...>: writes the lines as plan.md.
mkplan() { mkdir -p "$1/docs/plan"; printf '%s\n' "${@:2}" > "$1/docs/plan/plan.md"; }
TASKS=('## Slices and tasks' '' '| Task id | Slice | AC ids | Files |' '|---|---|---|---|' '| T1 | S1 | AC-1 | a |' '')
mkplan "$O/f" '## UX and acceptance criteria' '' 'No criteria here.' '' "${TASKS[@]}"
check "check-owners reports no AC ids found and exits 2" test "$(co "$O/f")" = 'UNOWNED: no AC ids found|2'
mkplan "$O/g" '## UX and acceptance criteria' '' 'No criteria here.'
check "check-owners reports no AC ids found when the section is missing" test "$(co "$O/g")" = 'UNOWNED: no AC ids found|2'
mkplan "$O/h" '## ux AND Acceptance Criteria  ' '' '1. AC-1: a' '2) AC-2: b' '+ AC-3: c' '### AC-4: d' '| AC-5 | e |' '' "${TASKS[@]}"
check "check-owners accepts numbered, plus, heading and pipe definitions and any heading case" test "$(co "$O/h")" = 'UNOWNED: AC-2, AC-3, AC-4, AC-5|1'
mkplan "$O/i" '## UX and acceptance criteria' '' '- AC-1: a' '' '## Slices and tasks' '' '| Task id | Slice | AC ids |' '|---|---|---|' '| (example) T1 | S1 | AC-1 |'
check "check-owners ignores the example row" test "$(co "$O/i")" = 'UNOWNED: AC-1|1'
mkplan "$O/j" '## UX and acceptance criteria' '' '- AC-1: a' '- AC-2: b' '- AC-3: c' '- AC-4: d' '- AC-5: e' '' '## Deferred acceptance criteria' '' '- AC-1: TBD' '- AC-2: todo' '- AC-3: N/A' '- AC-4: 123' '- AC-5: waiting on the vendor'
check "check-owners rejects TBD, todo, n/a and reasons with no letter" test "$(co "$O/j")" = 'UNOWNED: AC-1, AC-2, AC-3, AC-4|1'
mkplan "$O/k" '## UX and acceptance criteria' '' '- AC-1: a' '```' '- AC-2: inside a fence' '```' '' "${TASKS[@]}"
check "check-owners skips fenced code blocks" test "$(co "$O/k")" = 'UNOWNED: none|0'
mkplan "$O/l" '## UX and acceptance criteria' '' '- AC-1: a' '' '## Deferred' '' '- AC-1: a real reason'
check "check-owners does not accept the old Deferred heading" test "$(co "$O/l")" = 'UNOWNED: AC-1|1'
mkdir -p "$O/m=x/docs/plan"; cp "$O/b/docs/plan/plan.md" "$O/m=x/docs/plan/plan.md"
check "check-owners works in a folder whose name has an equals sign" sh -c "(cd '$O/m=x' && [ \"\$(bash '$CO' docs/plan/plan.md)\" = 'UNOWNED: none' ])"
check "check-owners uses no bash associative arrays" sh -c "! grep -q 'declare -A' '$CO'"




# --- build-slice/check-quotes.sh (O2) and finding-stats.sh (O3), Open Code Review review 01/12/2026 ---
BSD="$ROOT/template/.claude/skills/build-slice"
CQ="$BSD/check-quotes.sh"; FS="$BSD/finding-stats.sh"
Q=$(mktemp -d)
(
  cd "$Q" && git init -q . && git config user.email t@example.com && git config user.name t && git config commit.gpgsign false
  mkdir src
  { for i in $(seq 1 30); do echo "line $i filler"; done; echo 'let re = a.*b[0-9]+(x);'; echo 'xaay'; } > src/a.rs
  printf 'fn gone() { removed_marker_line(); }\n' > src/del.rs
  git add -A && git commit -q -m base && git rev-parse HEAD > "$Q.base"
  { for i in $(seq 1 30); do echo "line $i filler"; done; echo 'let re = a.*b[0-9]+(x);'; echo 'xaay'; echo 'let pipe = a | b;'; echo '--flag value here'; } > src/a.rs
  git rm -q src/del.rs && git add -A && git commit -q -m head && git rev-parse HEAD > "$Q.head"
)
QB=$(cat "$Q.base"); QH=$(cat "$Q.head"); rm -f "$Q.base" "$Q.head"
# cq <findings text> [base] [head]: prints "<stdout>|<exit code>" with the repo as the working folder.
cq() { local in="$1" b="${2:-$QB}" h="${3:-$QH}"; (cd "$Q" && out=$(printf '%s\n' "$in" | bash "$CQ" "$b" "$h" 2>/dev/null); rc=$?; echo "$out" | tr '\n' ';'; echo "|$rc"); }
cqrc() { (cd "$Q" && printf '%s\n' "$1" | bash "$CQ" "${@:2}" >/dev/null 2>&1; echo $?); }

check "check-quotes ok when the quote is on the named line" test "$(cq 'CR-1 | major | src/a.rs:5 | `line 5 filler` | x | y')" = 'QUOTE-OK CR-1;QUOTES: 1 ok, 0 moved, 0 missing;|0'
check "check-quotes ok within 3 lines of the named line" test "$(cq 'SR-2 | confirmed | src/a.rs:8 | `line 5 filler` | fix')" = 'QUOTE-OK SR-2;QUOTES: 1 ok, 0 moved, 0 missing;|0'
check "check-quotes moved (warning only, exit 0) when further than 3 lines away" test "$(cq 'CR-1 | minor | src/a.rs:20 | `line 5 filler` | x | y')" = 'QUOTE-MOVED CR-1;QUOTES: 0 ok, 1 moved, 0 missing;|0'
check "check-quotes missing exits 1 when the quote is not in the file" test "$(cq 'CR-1 | minor | src/a.rs:5 | `invented code here` | x | y')" = 'QUOTE-MISSING CR-1;QUOTES: 0 ok, 0 moved, 1 missing;|1'
check "check-quotes missing for an absolute path" test "$(cq 'CR-1 | minor | /etc/passwd:1 | `root:x:0:0` | x | y')" = 'QUOTE-MISSING CR-1;QUOTES: 0 ok, 0 moved, 1 missing;|1'
check "check-quotes missing for a .. component" test "$(cq 'CR-1 | minor | src/../src/a.rs:5 | `line 5 filler` | x | y')" = 'QUOTE-MISSING CR-1;QUOTES: 0 ok, 0 moved, 1 missing;|1'
check "check-quotes missing for a path with odd characters" test "$(cq 'CR-1 | minor | src/a.rs;id:5 | `line 5 filler` | x | y')" = 'QUOTE-MISSING CR-1;QUOTES: 0 ok, 0 moved, 1 missing;|1'
check "check-quotes missing for a quote under 4 non-space characters" test "$(cq 'CR-1 | minor | src/a.rs:5 | `a  b` | x | y')" = 'QUOTE-MISSING CR-1;QUOTES: 0 ok, 0 moved, 1 missing;|1'
check "check-quotes missing when the quote has no backticks" test "$(cq 'CR-1 | minor | src/a.rs:5 | line 5 filler | x | y')" = 'QUOTE-MISSING CR-1;QUOTES: 0 ok, 0 moved, 1 missing;|1'
check "check-quotes missing for a line that is not a number" test "$(cq 'CR-1 | minor | src/a.rs:five | `line 5 filler` | x | y')" = 'QUOTE-MISSING CR-1;QUOTES: 0 ok, 0 moved, 1 missing;|1'
check "check-quotes matches regex metacharacters as plain text" test "$(cq 'CR-1 | minor | src/a.rs:31 | `let re = a.*b[0-9]+(x);` | x | y')" = 'QUOTE-OK CR-1;QUOTES: 1 ok, 0 moved, 0 missing;|0'
check "check-quotes never treats the quote as a regex" test "$(cq 'CR-1 | minor | src/a.rs:32 | `x.*y` | x | y')" = 'QUOTE-MISSING CR-1;QUOTES: 0 ok, 0 moved, 1 missing;|1'
check "check-quotes accepts a quote that starts with a dash" test "$(cq 'CR-1 | minor | src/a.rs:34 | `--flag value here` | x | y')" = 'QUOTE-OK CR-1;QUOTES: 1 ok, 0 moved, 0 missing;|0'
check "check-quotes does not run a command inside the quote" sh -c "(cd '$Q' && printf '%s\n' 'CR-1 | minor | src/a.rs:5 | \`\$(touch pwned) line 5\` | x | y' | bash '$CQ' '$QB' '$QH' >/dev/null 2>&1; [ ! -e pwned ])"
check "check-quotes uses the base version for a deleted file" test "$(cq 'CR-1 | major | src/del.rs:1 | `removed_marker_line();` | x | y')" = 'QUOTE-OK CR-1;QUOTES: 1 ok, 0 moved, 0 missing;|0'
check "check-quotes ignores STRIDE and hardening lines and blank lines" test "$(cq $'STRIDE ROWS OPEN: none\nHARDENING NOTES: x\n\nHEAD: abc')" = 'QUOTES: 0 ok, 0 moved, 0 missing;|0'
check "check-quotes counts a mix and exits 1" test "$(cq $'CR-1 | minor | src/a.rs:5 | `line 5 filler` | x | y\nSR-1 | confirmed | src/a.rs:5 | `nope nope` | fix\nCR-2 | minor | src/a.rs:25 | `line 5 filler` | x | y')" = 'QUOTE-OK CR-1;QUOTE-MISSING SR-1;QUOTE-MOVED CR-2;QUOTES: 1 ok, 1 moved, 1 missing;|1'
check "check-quotes quotes the part of a line before a pipe" test "$(cq 'CR-1 | minor | src/a.rs:33 | `let pipe = a ` | x | y')" = 'QUOTE-OK CR-1;QUOTES: 1 ok, 0 moved, 0 missing;|0'
check "check-quotes prints only the id for a finding with a hostile id" test "$(cq 'CR-1$(id)`x` | minor | src/a.rs:5 | `nope nope` | x | y')" = 'QUOTE-MISSING CR-1idx;QUOTES: 0 ok, 0 moved, 1 missing;|1'
check "check-quotes exits 2 for a base that is not 40 hex" test "$(cqrc 'CR-1 | minor | src/a.rs:5 | `line 5 filler` | x | y' HEAD "$QH")" = 2
check "check-quotes exits 2 for a head with 39 hex" test "$(cqrc 'CR-1 | minor | src/a.rs:5 | `line 5 filler` | x | y' "$QB" "${QH:1}")" = 2
check "check-quotes exits 2 for a ref with an option in it" test "$(cqrc 'x' "--output=x$QB" "$QH")" = 2
check "check-quotes exits 2 with no arguments" test "$(cqrc 'x')" = 2
check "check-quotes is executable plain bash with no eval or network" sh -c "[ -x '$CQ' ] && head -1 '$CQ' | grep -q bash && ! grep -qE 'eval|curl|wget' '$CQ'"
check "check-quotes only reads (no git write commands)" sh -c "! grep -qE 'git (commit|add|checkout|reset|push|fetch|clean|rm)' '$CQ'"
check "check-quotes ignores lines that only say fixed or withdrawn" test "$(cq $'CR-1 | fixed\nSR-2 | withdrawn\nCR-3 | minor | src/a.rs:5 | `line 5 filler` | x | y')" = 'QUOTE-OK CR-3;QUOTES: 1 ok, 0 moved, 0 missing;|0'
check "check-quotes ignores fixed and withdrawn lines when they are the only input" test "$(cq $'CR-12 | fixed\nSR-7 | withdrawn  ')" = 'QUOTES: 0 ok, 0 moved, 0 missing;|0'
check "check-quotes still checks a fixed line that carries a location or other text" test "$(cq $'CR-1 | fixed | src/a.rs:5 | `invented code here` | x\nCR-2 | fixed because I said so')" = 'QUOTE-MISSING CR-1;QUOTE-MISSING CR-2;QUOTES: 0 ok, 0 moved, 2 missing;|1'
check "check-quotes reads a line number with a leading zero as decimal" test "$(cq $'CR-1 | minor | src/a.rs:08 | `line 8 filler` | x | y\nCR-2 | minor | src/a.rs:09 | `line 10 filler` | x | y')" = 'QUOTE-OK CR-1;QUOTE-OK CR-2;QUOTES: 2 ok, 0 moved, 0 missing;|0'
check "check-quotes reads 0000000000008 as line 8 too" test "$(cq 'CR-1 | minor | src/a.rs:0000000000008 | `line 8 filler` | x | y')" = 'QUOTE-OK CR-1;QUOTES: 1 ok, 0 moved, 0 missing;|0'

# fs <file> [plan]: stdout of finding-stats.sh on a progress file, "|rc".
fsr() { out=$(cd "$(dirname "$1")" && bash "$FS" "$1" 2>/dev/null); rc=$?; echo "$(echo "$out" | tr '\n' ';')|$rc"; }
mkprog() { mkdir -p "$(dirname "$1")"; printf '%s\n' "${@:2}" > "$1"; }
HEAD_ROWS=('| Task | State | Turn | Notes |' '|---|---|---|---|')
mkprog "$Q/s1/progress.md" "${HEAD_ROWS[@]}" \
  '| T1 | done | 2 | base: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, code: PASS, sec: PASS, closed: code-1@2f, code-2@1w, sec-1@2w |' \
  '| T2 | done | 1 | base: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, code: PASS, sec: PASS, closed: none |' \
  '| T3 | done | 3 | base: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, code: PASS, sec: PASS, closed: code-1@3d, msg: "closed: code-9@9w" |' \
  '| T4 | reviewed | 1 | base: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, closed: code-1@1w |' \
  '| T5 | done | 1 | base: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, code: PASS, sec: PASS |' \
  '| slice S1 | accepted | 01/12/2026 | msg: "ok" |'
printf '## Slices and tasks\n\n| Task id | Slice | AC ids | Files |\n|---|---|---|---|\n| T1 | S1 | AC-1 | a |\n| T2 | S1 | AC-2 | a |\n| T3 | S2 | AC-3 | a |\n| T4 | S3 | AC-4 | a |\n' > "$Q/s1/plan.md"
check "finding-stats counts findings and the share closed w (done rows with closed: only)" test "$(fsr "$Q/s1/progress.md")" = 'FINDINGS: 4, CLOSED w: 2, SHARE w: 50.0%;SLICES WITH DONE ROWS: 2;|0'
mkprog "$Q/s2/progress.md" "${HEAD_ROWS[@]}" '| T1 | done | 1 | base: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, code: PASS, sec: PASS, closed: none |'
check "finding-stats with only closed: none prints n/a" test "$(fsr "$Q/s2/progress.md")" = 'FINDINGS: 0, CLOSED w: 0, SHARE w: n/a;SLICES WITH DONE ROWS: 0;|0'
mkprog "$Q/s3/progress.md" "${HEAD_ROWS[@]}"
check "finding-stats on an empty record prints n/a" test "$(fsr "$Q/s3/progress.md")" = 'FINDINGS: 0, CLOSED w: 0, SHARE w: n/a;SLICES WITH DONE ROWS: 0;|0'
mkprog "$Q/s4/progress.md" "${HEAD_ROWS[@]}" '| T1 | built | 1 | base: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, closed: code-1@1w |'
check "finding-stats ignores rows that are not done" test "$(fsr "$Q/s4/progress.md")" = 'FINDINGS: 0, CLOSED w: 0, SHARE w: n/a;SLICES WITH DONE ROWS: 0;|0'
mkprog "$Q/s5/progress.md" "${HEAD_ROWS[@]}" '| T1 | done | 1 | base: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, code: PASS, sec: PASS, closed: code-1@1w, sec-1@1w, code-2@1f |'
check "finding-stats gives one decimal" test "$(fsr "$Q/s5/progress.md")" = 'FINDINGS: 3, CLOSED w: 2, SHARE w: 66.7%;SLICES WITH DONE ROWS: 0;|0'
mkprog "$Q/s6/progress.md" "${HEAD_ROWS[@]}" '| T1 | done | 1 | base: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, code: PASS, sec: PASS, closed: banana |'
check "finding-stats skips a malformed closed: cell" test "$(fsr "$Q/s6/progress.md")" = 'FINDINGS: 0, CLOSED w: 0, SHARE w: n/a;SLICES WITH DONE ROWS: 0;|0'
mkprog "$Q/s7/progress.md" "${HEAD_ROWS[@]}" '| T1 | done | 1 | base: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, code: PASS, sec: PASS, CR-6 closed: owner approved, closed: code-1@1w |'
check "finding-stats reads the real closed: field after an old free-text note" test "$(fsr "$Q/s7/progress.md")" = 'FINDINGS: 1, CLOSED w: 1, SHARE w: 100.0%;SLICES WITH DONE ROWS: 0;|0'
check "finding-stats reads the default path docs/plan/progress.md" sh -c "mkdir -p '$Q/s7/docs/plan' && cp '$Q/s5/progress.md' '$Q/s7/docs/plan/progress.md' && (cd '$Q/s7' && bash '$FS' | head -1 | grep -qx 'FINDINGS: 3, CLOSED w: 2, SHARE w: 66.7%')"
check "finding-stats exits 2 when the file is missing" sh -c "bash '$FS' '$Q/nope.md' >/dev/null 2>&1; [ \$? -eq 2 ]"
check "finding-stats is executable plain bash with no eval or network and does not write" sh -c "[ -x '$FS' ] && head -1 '$FS' | grep -q bash && ! grep -qE 'eval|curl|wget|>>' '$FS'"
OB="$BSD/observations.sh"
obr() { out=$(cd "$(dirname "$1")" && bash "$OB" "${@:2}" 2>/dev/null); rc=$?; echo "$out|$rc"; }
check "observations: slice S1 routing line counts f, d, a, w and late tasks" sh -c "$(declare -f obr); OB='$OB'; obr '$Q/s1/progress.md' --slice S1 '$Q/s1/progress.md' | grep -qF 'OBSERVATION S1 #1 | Findings are routed by severity | sent back and fixed (f) 1, deferred (d) 0, owner-accepted (a) 0, withdrawn (w) 2; done tasks that closed at review turn 3 or 4: 0 of 2'"
check "observations: slice S1 false alarm share and closing turns" sh -c "$(declare -f obr); OB='$OB'; o=\$(obr '$Q/s1/progress.md' --slice S1 '$Q/s1/progress.md'); printf %s \"\$o\" | grep -qF 'closed w: 2 of 3 findings (66.7%)' && printf %s \"\$o\" | grep -qF 'f closures at turns 2, 3, 4: 1, 0, 0; a closures at turns 2, 3, 4: 0, 0, 0' && ! printf %s \"\$o\" | grep -qF 'OBSERVATION S2'"
check "observations: slice S2 counts a deferral at turn 3 and ignores a closed: inside a quote" sh -c "$(declare -f obr); OB='$OB'; obr '$Q/s1/progress.md' --slice S2 '$Q/s1/progress.md' | grep -qF 'sent back and fixed (f) 0, deferred (d) 1, owner-accepted (a) 0, withdrawn (w) 0; done tasks that closed at review turn 3 or 4: 1 of 1'"
check "observations: a done task with no closed: cell is reported and left out" sh -c "$(declare -f obr); OB='$OB'; obr '$Q/s1/progress.md' '$Q/s1/progress.md' | grep -qF 'OBSERVATION unknown #4 | Closing turn is recorded | 1 done task(s) have no well-formed closed: cell'"
check "observations: ends with the candidates-only line and exits 0" sh -c "$(declare -f obr); OB='$OB'; obr '$Q/s1/progress.md' '$Q/s1/progress.md' | tail -2 | grep -qF 'CANDIDATES ONLY: nothing was written'"
check "observations: an empty record prints NO DONE ROWS TO OBSERVE and exits 0" test "$(obr "$Q/s3/progress.md" "$Q/s3/progress.md")" = 'NO DONE ROWS TO OBSERVE|0'
check "observations: a missing file and a bad slice id exit 2" sh -c "bash '$OB' '$Q/none.md' >/dev/null 2>&1; a=\$?; bash '$OB' --slice 'a b' '$Q/s1/progress.md' >/dev/null 2>&1; b=\$?; [ \$a -eq 2 ] && [ \$b -eq 2 ]"
mkdir -p "$Q/ap/docs/plan" "$Q/ap6/docs/plan" "$Q/ap7/docs/plan" "$Q/ap8/docs/plan"
for d in ap ap6 ap7 ap8; do cp "$Q/s1/progress.md" "$Q/s1/plan.md" "$Q/$d/docs/plan/"; done
printf '%s\n' '# Evals' '' '## Results' '' '| Date | Project | Slice | Eval | Result | Notes | Fired in run | Verdict |' '|---|---|---|---|---|---|---|---|' '| 01/12/2026 | p | S0 | old | pass | n | yes | helped: x |' '' 'Trailing text.' > "$Q/ap/docs/evals.md"
printf '%s\n' '# Evals' '' '## Results' '' '| Date | Project | Slice | Eval | Result | Notes |' '|---|---|---|---|---|---|' '| 01/12/2026 | p | S0 | old | pass | n |' > "$Q/ap6/docs/evals.md"
printf 'x\n' > "$Q/ap7/real.md"; ln -s ../real.md "$Q/ap7/docs/evals.md"; printf '%s\n' '# Evals' '' 'no table here' > "$Q/ap8/docs/evals.md"
apr() { (cd "${APD:-$Q/ap}" && bash "$OB" "$@" docs/plan/progress.md 2>&1); }
ap_row() { apr --slice S1 --append 1 --project demo >/dev/null; grep -qF '| demo | S1 | Findings are routed by severity | observed |' "$Q/ap/docs/evals.md" && grep -q 'not recorded | not yet |$' "$Q/ap/docs/evals.md" && [ "$(tail -1 "$Q/ap/docs/evals.md")" = 'Trailing text.' ] && [ "$(grep -c 'demo | S1' "$Q/ap/docs/evals.md")" = 1 ]; }
ap_again() { before=$(cksum < "$Q/ap/docs/evals.md"); out=$(apr --slice S1 --append 1 --project demo); after=$(cksum < "$Q/ap/docs/evals.md"); [ "$before" = "$after" ] && printf '%s' "$out" | grep -qF 'ALREADY RECORDED #1' && printf '%s' "$out" | grep -qF 'APPENDED 0 row(s)'; }
ap_print_only() { before=$(cksum < "$Q/ap/docs/evals.md"); apr --slice S1 >/dev/null; after=$(cksum < "$Q/ap/docs/evals.md"); [ "$before" = "$after" ]; }
ap_skip() { out=$(apr --slice S1 --append 4 --project demo); printf '%s' "$out" | grep -qF 'SKIPPED #4' && printf '%s' "$out" | grep -qF 'APPENDED 0 row(s)'; }
ap_six() { APD="$Q/ap6" apr --slice S1 --append 2 --project demo >/dev/null; grep -q 'False alarm rate is known | observed | .*confirmed by the owner. |$' "$Q/ap6/docs/evals.md" && ! grep -q 'not yet' "$Q/ap6/docs/evals.md"; }
ap_refuse() { apr --append 1 >/dev/null; a=$?; apr --slice S1 --append 5 >/dev/null; b=$?; APD="$Q/ap7" apr --slice S1 --append 1 >/dev/null; c=$?; APD="$Q/ap8" apr --slice S1 --append 1 >/dev/null; d=$?; [ "$a" = 2 ] && [ "$b" = 2 ] && [ "$c" = 2 ] && [ "$d" = 2 ] && [ "$(cat "$Q/ap7/real.md")" = x ]; }
check "observations --append adds one 8-column row inside the results table" ap_row
check "observations --append again records nothing new (ALREADY RECORDED)" ap_again
check "observations without --append leaves docs/evals.md untouched" ap_print_only
check "observations --append skips a number with no candidate" ap_skip
check "observations --append fills a 6-column results table and stops at Notes" ap_six
check "observations --append refuses no slice, a bad number, a symlinked evals.md and a file with no results table" ap_refuse
check "observations: executable plain bash with no eval or network" sh -c "[ -x '$OB' ] && head -1 '$OB' | grep -q bash && ! grep -qE '(^|[ ;(])eval[ ;(]|curl|wget' '$OB'"
rm -rf "$Q"

CD="$ROOT/template/.claude/skills/build-slice/check-deferred.sh"
D=$(mktemp -d); trap 'rm -rf "$P" "$O" "$D"' EXIT
mkdef() { mkdir -p "$1"; printf '%s\n' '| id | task | finding | reviewer | status |' '|----|------|---------|----------|--------|' "${@:2}" > "$1/deferred.md"; }
mkprg() { printf '%s\n' '| task | state | turn | verdicts |' '|---|---|---|---|' "${@:2}" > "$1/progress.md"; }
cdr() { local out rc; out=$(bash "$CD" "$1/deferred.md" "$D/progress.md" 2>/dev/null); rc=$?; echo "$out|$rc"; }
mkprg "$D" '| T1 | done | 1 | x |' '| FIX-1 | done | 1 | x |' '| T9 | built | 1 | x |'
mkdef "$D/a" '| T1-code-1 | T1 | a.rs:3 odd | code | open |' '| T1-sec-1 | T1 | b.rs:4 x | sec | planned in T9 |' '| T1-code-2 | T1 | c.rs:5 y | code | dropped by owner, msg: "drop" |' '| T1-code-3 | T1 | d.rs:6 z | code | fixed in FIX-1 |'
check "check-deferred accepts open, planned, dropped and fixed in a done task" test "$(cdr "$D/a")" = 'DEFERRED: ok|0'
mkdef "$D/b" '| T1-code-1 | T1 | a.rs:3 odd | code | fixed in T9 |'
check "check-deferred refuses fixed in a task that is not done" test "$(cdr "$D/b")" = 'DEFERRED BAD: T1-code-1|1'
mkdef "$D/c" '| T1-code-1 | T1 | a.rs:3 odd | code | fixed in NOPE |'
check "check-deferred refuses fixed in an unknown task" test "$(cdr "$D/c")" = 'DEFERRED BAD: T1-code-1|1'
mkdef "$D/d" '| T1-code-1 | T1 | a.rs:3 odd | code | fixed |' '| T1-code-2 | T1 | a.rs:3 odd | code | wontfix |'
check "check-deferred refuses fixed with no task and unknown statuses" test "$(cdr "$D/d")" = 'DEFERRED BAD: T1-code-1, T1-code-2|1'
mkdef "$D/e" '| T1-code-1 | T1 | a.rs:3 odd | code | fixed in FIX-1 $(x) |'
check "check-deferred refuses extra text after the task id" test "$(cdr "$D/e")" = 'DEFERRED BAD: T1-code-1|1'
mkdef "$D/f" '| T1-code-1 | T1 | a | code | dropped by owner |' '| T1-Code-5 | T1 | a | code | junk |' '| T1-code-3 | T1 | a | code | fixed in T1 |' '| T1-flaky-1 | T1 | a | code | fixed in FIX-1 |' '| T1-code-4 | T1 | a | x | code | open |'
check "check-deferred refuses bare drop, bad id, own task, flaky fixed and extra columns" test "$(cdr "$D/f")" = 'DEFERRED BAD: T1-code-1, T1-Code-5, T1-code-3, T1-flaky-1, T1-code-4|1'
: > "$D/empty.md"
check "check-deferred does not pass everything on an empty progress.md" sh -c "bash '$CD' '$D/a/deferred.md' '$D/empty.md' | grep -q 'DEFERRED BAD'"
check "check-deferred exits 2 when a file is missing" sh -c "bash '$CD' '$D/nope.md' '$D/progress.md' >/dev/null 2>&1; [ \$? -eq 2 ]"
check "check-deferred is plain bash, read-only, no eval or network" sh -c "[ -x '$CD' ] && head -1 '$CD' | grep -q bash && ! grep -qE 'eval|curl|wget|>>' '$CD'"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
