#!/usr/bin/env bash
# Tests for the hook scripts in template/.claude/hooks. Run: bash tests/hooks_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
H="$ROOT/template/.claude/hooks"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1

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
check "denies .claude agents after approval" denied "$P" "$P/.claude/agents/techmarine.md"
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
check "review-check allows stopping while a techmarine call is still running (building)" allowed_stop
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
mkplan "$O/nm" '## UX and acceptance criteria' '' '- AC-1: a' '- AC-2: b' '' '## Slices and tasks' '' '| Task id | Name | Slice | AC ids | Files |' '|---|---|---|---|---|' '| T1 | Covers AC-2 | S1 | AC-1 | a |'
check "check-owners reads the AC ids column by header, not a Name that mentions an AC" test "$(co "$O/nm")" = 'UNOWNED: AC-2|1'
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
check "observations: slice S1 routing line counts f, d, a, w and late tasks" bash -c "$(declare -f obr); OB='$OB'; obr '$Q/s1/progress.md' --slice S1 '$Q/s1/progress.md' | grep -qF 'OBSERVATION S1 | Findings are routed by severity | sent back and fixed (f) 1, deferred (d) 0, owner-accepted (a) 0, withdrawn (w) 2; done tasks that closed at review turn 3 or 4: 0 of 2'"
check "observations: slice S1 false alarm share and closing turns" bash -c "$(declare -f obr); OB='$OB'; o=\$(obr '$Q/s1/progress.md' --slice S1 '$Q/s1/progress.md'); printf %s \"\$o\" | grep -qF 'closed w: 2 of 3 findings (66.7%)' && printf %s \"\$o\" | grep -qF 'f closures at turns 2, 3, 4: 1, 0, 0; a closures at turns 2, 3, 4: 0, 0, 0' && ! printf %s \"\$o\" | grep -qF 'OBSERVATION S2'"
check "observations: slice S2 counts a deferral at turn 3 and ignores a closed: inside a quote" bash -c "$(declare -f obr); OB='$OB'; obr '$Q/s1/progress.md' --slice S2 '$Q/s1/progress.md' | grep -qF 'sent back and fixed (f) 0, deferred (d) 1, owner-accepted (a) 0, withdrawn (w) 0; done tasks that closed at review turn 3 or 4: 1 of 1'"
check "observations: a done task with no closed: cell is reported and left out" bash -c "$(declare -f obr); OB='$OB'; obr '$Q/s1/progress.md' '$Q/s1/progress.md' | grep -qF 'OBSERVATION unknown | Closing turn is recorded | 1 done task(s) have no well-formed closed: cell'"
check "observations: ends with the candidates-only line and exits 0" bash -c "$(declare -f obr); OB='$OB'; obr '$Q/s1/progress.md' '$Q/s1/progress.md' | tail -2 | grep -qF 'CANDIDATES ONLY: nothing was written'"
check "observations: an empty record prints NO DONE ROWS TO OBSERVE and exits 0" test "$(obr "$Q/s3/progress.md" "$Q/s3/progress.md")" = 'NO DONE ROWS TO OBSERVE|0'
check "observations: a missing file and a bad slice id exit 2" sh -c "bash '$OB' '$Q/none.md' >/dev/null 2>&1; a=\$?; bash '$OB' --slice 'a b' '$Q/s1/progress.md' >/dev/null 2>&1; b=\$?; [ \$a -eq 2 ] && [ \$b -eq 2 ]"
check "observations: executable plain bash with no eval, network or file writes" sh -c "[ -x '$OB' ] && head -1 '$OB' | grep -q bash && ! grep -qE '(^|[ ;(])eval[ ;(]|curl|wget|>>|tee ' '$OB'"
mkprog "$Q/nm/progress.md" "$(cat "$Q/s1/progress.md")"
printf '## Slices and tasks\n\n| Task id | Name | Slice | AC ids | Files |\n|---|---|---|---|---|\n| T1 | Parser | S1 | AC-1 | a |\n| T2 | Guard | S1 | AC-2 | a |\n| T3 | Loop | S2 | AC-3 | a |\n| T4 | Two words | S3 | AC-4 | a |\n' > "$Q/nm/plan.md"
check "finding-stats reads the Slice column by header when the plan has a Name column" test "$(fsr "$Q/nm/progress.md")" = "$(fsr "$Q/s1/progress.md")"
check "observations reads the Slice column by header when the plan has a Name column" test "$(obr "$Q/nm/progress.md" "$Q/nm/progress.md")" = "$(obr "$Q/s1/progress.md" "$Q/s1/progress.md")"
slice_column_position_is_irrelevant() {
  local k extra=""
  for k in 0 1 2 3 4 5; do
    { echo '## Slices and tasks'; echo; awk -v e="$extra" '/^\|/ { sub(/^\|[^|]*\|/, "&" e) } /^\|/' "$Q/s1/plan.md"; } > "$Q/nm/plan.md"
    [ "$(fsr "$Q/nm/progress.md")" = "$(fsr "$Q/s1/progress.md")" ] && [ "$(obr "$Q/nm/progress.md" "$Q/nm/progress.md")" = "$(obr "$Q/s1/progress.md" "$Q/s1/progress.md")" ] || { echo "differs with $k extra columns"; return 1; }
    extra="$extra Extra |"
  done
}
check "finding-stats and observations give the same result wherever the Slice column sits" slice_column_position_is_irrelevant
rm -rf "$Q"

CD="$ROOT/template/.claude/skills/build-slice/check-deferred.sh"
D=$(mktemp -d); trap 'rm -rf "$P" "$O" "$D" "${NOGIT:-}" "${WITHGIT:-}"' EXIT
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

check "check-deferred: the root copy and the template copy are identical" cmp -s "$CD" "$ROOT/.claude/skills/build-slice/check-deferred.sh"
rec() { mkdir -p "$D/w/$1"; printf '| %s | %s | 1 | x |\n' "${@:2}" >"$D/w/$1/progress.md"; }
fixed() { rm -rf "$D/w"; mkdef "$D/w/docs/plan" "$(printf '| T1-code-%s | T1 | a | code | fixed in %s |\n' 1 A1 2 B1)"; }
cdw() { local out rc; out=$(cd "$D/w" && bash "$CD" "$@" 2>/dev/null); rc=$?; echo "$out|$rc"; }
ARC=docs/plan/archive/root-20261225 ITM=docs/plan/items/FEAT-a
fixed; rec "$ARC" A1 done; rec "$ITM" B1 done
check "check-deferred with no argument counts done ids from the archived and item records" test "$(cdw)" = 'DEFERRED: ok|0'
check "check-deferred with the deferred file alone reads the same records" test "$(cdw docs/plan/deferred.md)" = 'DEFERRED: ok|0'
check "check-deferred counts done ids from every record it is given" test "$(cdw docs/plan/deferred.md "$ARC/progress.md" "$ITM/progress.md")" = 'DEFERRED: ok|0'
fixed; rec docs/plan A1 done; rec docs/plan/items/.b B1 done
check "check-deferred reads the root record and a dot item folder's record" test "$(cdw)" = 'DEFERRED: ok|0'
fixed; rec "$ARC" A1 done B1 done; rec "$ITM" A1 building
check "check-deferred refuses an id that is done in one record and not in another" test "$(cdw)" = 'DEFERRED BAD: T1-code-1|1'
check "check-deferred refuses it whichever record is named first" test "$(cdw docs/plan/deferred.md "$ITM/progress.md" "$ARC/progress.md")" = 'DEFERRED BAD: T1-code-1|1'
fixed
check "check-deferred with no argument exits 2 when there is no record" test "$(cdw)" = '|2'
fixed; rec "$ARC/notes" A1 done
check "check-deferred does not read a record below an archive folder" test "$(cdw)" = '|2'
for link in docs docs/plan docs/plan/archive "$ARC" "$ARC/progress.md" docs/plan/items "$ITM" "$ITM/progress.md"; do
  fixed; rec "$ARC" A1 done; rec "$ITM" B1 done; mv "$D/w/$link" "$D/w/real"; ln -s "$D/w/real" "$D/w/$link"
  check "check-deferred with no argument exits 2 on a link at $link" test "$(cdw)" = '|2'
done
fixed; rec "$ARC" A1 done B1 done; mkdir -p "$D/w/$ITM"; ln -s nowhere "$D/w/$ITM/progress.md"
check "check-deferred with no argument exits 2 on a dangling record link" test "$(cdw)" = '|2'
fixed; rec "$ARC" A1 done B1 done; mkdir -p "$D/w/$ITM/progress.md"
check "check-deferred with no argument exits 2 on a record that is not a file" test "$(cdw)" = '|2'
fixed; rec "$ARC" A1 done B1 done; mkdir "$D/w/alone"; cp "$CD" "$D/w/alone/"
check "check-deferred with no argument exits 2 when item-dir.sh cannot be loaded" test "$(cd "$D/w" && bash alone/check-deferred.sh >/dev/null 2>&1; echo $?)" = 2
for name in q=1 a=b/progress.md -; do
  fixed; rec "$ARC" A1 done B1 done; mkdir -p "$D/w/$(dirname -- "$name")"; mkprg "$D/w" '| A1 | built | 1 | x |'; mv "$D/w/progress.md" "$D/w/./$name"
  check "check-deferred reads a record named $name, which awk would take for something else" test "$(cdw docs/plan/deferred.md "$ARC/progress.md" "$name" </dev/null)" = 'DEFERRED BAD: T1-code-1|1'
  fixed; rec "$ARC" A1 done; mkdir -p "$D/w/$(dirname -- "$name")"; mv "$D/w/docs/plan/deferred.md" "$D/w/./$name"
  check "check-deferred reads a deferred file named $name" test "$(cdw "$name" "$ARC/progress.md" </dev/null)" = 'DEFERRED BAD: T1-code-2|1'
done
fixed; rec "$ARC" A1 done B1 done; mkdir "$D/w/bin"; printf '#!/bin/sh\nexit 2\n' >"$D/w/bin/awk"; chmod +x "$D/w/bin/awk"
check "check-deferred exits 2 and says so when awk fails" test "$(out=$(cd "$D/w" && PATH="$D/w/bin:$PATH" bash "$CD" 2>"$D/err"); echo "$out|$?|$(grep -c "awk failed" "$D/err")")" = '|2|1'
CDSEED=${CD_SEED:-$RANDOM}
merged_done_prop() {
  local i r n done_at open_at want got
  RANDOM=$CDSEED
  for i in $(seq 40); do
    fixed; done_at=0; open_at=0; n=0
    for r in "$ARC" "$ITM" docs/plan; do
      case $((RANDOM % 4)) in
        0) ;;
        1) rec "$r" A1 done; done_at=1; n=1 ;;
        2) rec "$r" A1 built; open_at=1; n=1 ;;
        3) rec "$r" A1 built A1 done; done_at=1; n=1 ;;
      esac
    done
    rec docs/plan/items/FEAT-b B1 done
    want='DEFERRED BAD: T1-code-1|1'; [ $((done_at - open_at)) != 1 ] || want='DEFERRED: ok|0'
    got=$(cdw)
    [ "$got" = "$want" ] || { echo "case $i (records $n): got $got, want $want (CD_SEED=$CDSEED)"; return 1; }
  done
}
check "property (40 cases, seed $CDSEED): an id is done only if a record has it done and no record names it only as not done" merged_done_prop

PINS="$D/pins"
id_pins() (
  . "$H/item-dir.sh"; . "$H/../skills/build-slice/plan-slices.sh"; . "$H/cloud-check.sh"
  chars() { [ -n "$1" ] && item_id_valid "a$1"; }
  differ() { echo "$1 disagrees with item_id_valid on [$2]"; bad=1; }
  agree() { local got=1 want=1; [ "$2" != yes ] || got=0; ! chars "$3" || want=0; [ "$got" = "$want" ] || differ "$1" "$3"; }
  same() { [ "$2" = "$3" ] || { echo "$1 disagrees with item_id_valid"; diff <(echo "$2") <(echo "$3") | head -6; bad=1; }; }
  bad=0; ids=(. .. - -x .x x. x- a.b a_b FEAT-1 'a b' 'a/b' 'a*' '*a' 'a$' 'é' '...' 'a;b' 'a\b' 'a"b' 'a`b' '`a`' 'a&b' 'a(b' 'a)b' 'a,b' 'a#b' 'a%b' 'a<b' 'a>b' 'a~b' 'a!b' 'a?b' 'a[b' 'a]b' 'a{b' 'a}b' 'a^b' "a'b" 'a:b' 'a+b' 'a@b' 'a=b' $'a\001b')
  seed_rng 20261226
  ALPHABET=(a b Z 0 9 a b Z 0 9 . . - - _ _ ' ' $'\t' / '*' '$' '\' ';' : '"' "'" + @ = é)
  while [ "${#ids[@]}" -lt 174 ]; do
    gen_text
    while [[ $TEXT == [[:blank:]]* ]]; do TEXT=${TEXT:1}; done
    while [[ $TEXT == *[[:blank:]] ]]; do TEXT=${TEXT%?}; done
    [ -z "$TEXT" ] || ids+=("$TEXT")
  done
  rm -rf "$PINS"; mkdir -p "$PINS/docs/plan/archive/F1"; cd "$PINS" || return 1
  : > empty.md
  mkdef . ; mkprg . ; nl=$'\n'
  for i in "${!ids[@]}"; do
    x=${ids[i]}
    if ! item_id_valid "$x" && chars "$x"; then [[ $x == . || $x == .. || $x == -* ]] || differ 'the folder rule' "$x"; fi
    out=$(bash "$H/../skills/build-slice/observations.sh" --slice "$x" empty.md 2>&1)
    got=yes; [ "$out" != 'Bad slice id' ] || got=no; agree 'observations.sh --slice' "$got" "$x"
  done

  got=$(printf '%s\n' "${ids[@]}" | awk "$IS_ID_AWK"'{ print is_id($0) ? "yes" : "no" }')
  want=$(for x in "${ids[@]}"; do if chars "$x"; then echo yes; else echo no; fi; done)
  same 'IS_ID_AWK' "$got" "$want"

  list=''; n=2
  row() { printf '| %s | T9 | a | code | %s |\n' "$1" "$2" >> deferred.md; n=$((n+1)); }
  refuse() { list+="${list:+, }$1"; }
  for x in "${ids[@]}"; do row "$x-code-1" open; chars "$x" || refuse "(row $n)"; printf '| %s | done | 1 | x |\n' "$x" >> progress.md; done
  for i in "${!ids[@]}"; do row "T$i-code-1" "planned in ${ids[i]}"; chars "${ids[i]}" || refuse "T$i-code-1"; done
  for i in "${!ids[@]}"; do row "T$i-code-2" "fixed in ${ids[i]}"; chars "${ids[i]}" || refuse "T$i-code-2"; done
  for x in "${ids[@]}"; do row "$x-z" open; if chars "$x"; then refuse "$x-z"; else refuse "(row $((n)))"; fi; done
  same 'check-deferred.sh' "$(bash "$H/../skills/build-slice/check-deferred.sh" deferred.md progress.md)" "DEFERRED BAD: $list"

  a=docs/plan/archive/F1
  printf '## Slices and tasks\n| Task id | Name |\n|---|---|\n| T1 | n |\n' > $a/plan.md
  printf '| task | state |\n|---|---|\n| T1 | done |\n' > $a/progress.md
  n=4; want_pipe=''; want_note=''; declare -A seen=()
  for x in "${ids[@]}"; do
    printf '%s | n\n' "$x" >> $a/plan.md; n=$((n+1)); y=$x
    while [[ $y == [*_\`]* ]]; do y=${y:1}; done; while [[ $y == *[*_\`] ]]; do y=${y%?}; done
    [ -n "$y" ] || [[ $x != *_* ]] || y=_
    ! chars "$y" || want_pipe+="CLOSE: plan.md line $n holds | but does not start with it$nl"
    printf '%s removed by owner: "w"\n' "$x" >> $a/progress.md
    { chars "$x" && [ -z "${seen[$x]+1}" ]; } || continue
    seen[$x]=1; want_note+="REMOVED: $x$nl"
  done
  out=$(CLAUDE_PROJECT_DIR="$PINS" bash "$H/../skills/close-feature/close-check.sh" F1)
  same 'close-check.sh unpiped rows' "$(grep -F 'holds |' <<<"$out")" "${want_pipe%$nl}"
  same 'close-check.sh removed notes' "$(grep '^REMOVED: ' <<<"$out")" "${want_note%$nl}"

  prec=docs/plan/progress.md; side=docs/plan/.progress-seen
  pc() { printf '{}' | CLAUDE_PROJECT_DIR="$PINS" bash "$H/progress-check.sh"; }
  printf '| task | state |\n|---|---|\n' > $prec
  pc >/dev/null; key=$(head -1 $side); [[ $key == '# '* ]] || { echo "progress-check wrote no sidecar"; return 1; }
  for x in "${ids[@]}"; do
    printf '%s\n%s building 0\n' "$key" "$x" > $side
    got=no; [[ $(pc) != *'was removed since'* ]] || got=yes; agree 'progress-check.sh sidecar' "$got" "$x"
  done

  rm -f $side; printf '| task | state | turn | verdicts |\n|---|---|---|---|\n' > $prec; cp $prec built.md
  for i in "${!ids[@]}"; do
    printf '| %s-n%s | building | 0 | base: %s |\n' "${ids[i]}" "$i" "$SHA" >> $prec
    printf '| %s-n%s | built | 1 | x |\n' "${ids[i]}" "$i" >> built.md
  done
  pc >/dev/null; mapfile -t kept < <(sed -n 's/ building 0$//p' $side)
  cp built.md $prec
  out=$(printf '{}' | CLAUDE_PROJECT_DIR="$PINS" bash "$H/review-check.sh" | jq -r .reason); out=${out#*reviewed: }
  IFS=, read -ra shown <<<"${out%%. Run the*}"
  [ "${#kept[@]} ${#shown[@]}" = "${#ids[@]} ${#ids[@]}" ] || { echo "cleaners named ${#kept[@]} and ${#shown[@]} of ${#ids[@]} ids"; return 1; }
  for i in "${!ids[@]}"; do
    got=no; [ "${kept[i]}" != "${ids[i]}-n$i" ] || got=yes; agree 'progress-check.sh cleaner' "$got" "${ids[i]}"
    got=no; [ "${shown[i]}" != "${ids[i]}-n$i" ] || got=yes; agree 'review-check.sh cleaner' "$got" "${ids[i]}"
    got=no; [ "$(clean_sid "${ids[i]}-n$i")" != "${ids[i]}-n$i" ] || got=yes; agree 'cloud-check.sh cleaner' "$got" "${ids[i]}"
  done
  return "$bad"
)
check "property (174 ids): every id validator, table reader and id cleaner that stays agrees with item_id_valid, except on . .. and a leading -" id_pins

IR="$P/ir"; mkdir -p "$IR"; git -C "$IR" init -q; git -C "$IR" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
BASE0=$(git -C "$IR" rev-parse HEAD)
item_id_ok() { [[ "$1" =~ ^[A-Za-z0-9._-]+$ ]] && [ "$1" != . ] && [ "$1" != .. ] && [[ "$1" != -* ]]; }
shared_hash() { (cd "$1/docs/plan" && git hash-object intent.md architecture.md security.md | git hash-object --stdin); }
item_marker() { printf '20/12/2026\n%s\n%s\n' "$1" "$2"; }
root_marker() { printf '20/12/2026\n%s\n' "$(shared_hash "$1")" > "$1/docs/plan/APPROVED"; }
fresh_items_repo() {
  local f
  rm -rf "$IR/docs"; mkdir -p "$IR/docs/plan/items"
  for f in intent architecture security; do printf '%s v1\n' "$f" > "$IR/docs/plan/$f.md"; done
  root_marker "$IR"
}
approve_item() {
  local d="$IR/docs/plan/items/$1"; mkdir -p "$d" 2>/dev/null || return 0
  printf 'plan %s\n' "$1" > "$d/plan.md" 2>/dev/null || return 0
  item_marker "$(git hash-object -- "$d/plan.md")" "${2:-$1}" > "$d/APPROVED"
}
on_branch() {
  if git check-ref-format "refs/heads/$1" 2>/dev/null; then git -C "$IR" update-ref "refs/heads/$1" "$BASE0" 2>/dev/null; fi
  printf 'ref: refs/heads/%s\n' "$1" > "$IR/.git/HEAD"
}
detach_head() { printf '%s\n' "$BASE0" > "$IR/.git/HEAD"; }
NOGIT=$(mktemp -d); WITHGIT=$(mktemp -d)
for t in bash jq sed tr find cat wc cut shasum sha1sum head tail dirname basename grep awk readlink realpath ls; do p=$(command -v "$t") && ln -s "$p" "$NOGIT/$t" && ln -s "$p" "$WITHGIT/$t"; done
ln -s "$(command -v git)" "$WITHGIT/git"
with_path() { local PATH=$1; shift; "$@"; }
legacy_valid_fixture() {
  fresh_items_repo; cp "$P/docs/plan/plan.md" "$IR/docs/plan/plan.md"
  printf '20/12/2026\n%s\n' "$PLANHASH" > "$IR/docs/plan/APPROVED"
}
SRC="$IR/src/main.rs"; PLANF="$IR/docs/plan/items/x/plan.md"

fresh_items_repo; approve_item feat-a; approve_item bug-7; on_branch item/feat-a
check "ITEM gate: approved item branch allows a code edit" allowed "$IR" "$SRC"
check "ITEM gate: the item branch still allows its own plan files" allowed "$IR" "$IR/docs/plan/items/feat-a/plan.md"
on_branch item/bug-7
check "ITEM gate: a second approved item branch allows a code edit" allowed "$IR" "$SRC"
approve_item feat-a; rm -f "$IR/docs/plan/items/bug-7/APPROVED"; on_branch item/feat-a
check "ITEM isolation: removing another item's marker leaves this item allowed" allowed "$IR" "$SRC"
printf 'changed\n' >> "$IR/docs/plan/items/bug-7/plan.md"; approve_item bug-7; printf 'edited\n' >> "$IR/docs/plan/items/bug-7/plan.md"
check "ITEM isolation: editing another item's plan leaves this item allowed" allowed "$IR" "$SRC"
on_branch item/bug-7
check "ITEM gate: an item whose plan changed after approval is denied code edits" denied "$IR" "$SRC"
check "ITEM gate: a stale item still allows edits under docs/plan" allowed "$IR" "$IR/docs/plan/items/bug-7/plan.md"
rm -f "$IR/docs/plan/items/bug-7/APPROVED"
check "ITEM gate: an item with no marker is denied code edits" denied "$IR" "$SRC"
approve_item bug-7; on_branch item/new-one
check "ITEM gate: an item branch with no item folder is denied" denied "$IR" "$SRC"
approve_item feat-a; approve_item bug-7
printf '20/12/2026\n%s\n' "$(git hash-object -- "$IR/docs/plan/items/feat-a/plan.md")" > "$IR/docs/plan/items/feat-a/APPROVED"; on_branch item/feat-a
check "ITEM marker: no id line is denied" denied "$IR" "$SRC"
approve_item feat-a bug-7
check "ITEM marker: another item's id on line 3 is denied" denied "$IR" "$SRC"
approve_item feat-a
cp "$IR/docs/plan/items/bug-7/APPROVED" "$IR/docs/plan/items/feat-a/APPROVED"
check "ITEM marker: a marker copied from another item is denied" denied "$IR" "$SRC"
approve_item feat-a; item_marker "" feat-a > "$IR/docs/plan/items/feat-a/APPROVED"
check "ITEM marker: an empty hash is denied" denied "$IR" "$SRC"
approve_item feat-a
check "ITEM marker: restored marker allows again" allowed "$IR" "$SRC"

on_branch main
check "ITEM fail closed: a non item branch is denied code edits" denied "$IR" "$SRC"
check "ITEM fail closed: a non item branch still allows docs/plan" allowed "$IR" "$IR/docs/plan/items/feat-a/plan.md"
on_branch feature/item/feat-a
check "ITEM fail closed: a branch that only contains item/<id> is denied" denied "$IR" "$SRC"
detach_head
check "ITEM fail closed: detached HEAD is denied code edits" denied "$IR" "$SRC"
check "ITEM fail closed: detached HEAD still allows docs/plan" allowed "$IR" "$IR/docs/plan/items/feat-a/plan.md"
on_branch item/feat-a
check "ITEM fail closed: control case, the item branch is allowed with git on PATH" allowed "$IR" "$SRC"
check "ITEM fail closed: control, git linked into the restricted PATH allows the item branch" with_path "$WITHGIT" allowed "$IR" "$SRC"
check "ITEM fail closed: missing git is denied code edits" with_path "$NOGIT" denied "$IR" "$SRC"
legacy_valid_fixture; on_branch main
check "ITEM fail closed: a legacy-valid plan does not allow code on main while items/ exists" denied "$IR" "$SRC"
detach_head
check "ITEM fail closed: a legacy-valid plan does not allow code on a detached HEAD while items/ exists" denied "$IR" "$SRC"
on_branch item/feat-a
check "ITEM fail closed: a legacy-valid plan does not allow code with git missing while items/ exists" with_path "$NOGIT" denied "$IR" "$SRC"

hostile_ids=('..' '.' 'a/b' '../x' 'a/../b' '' 'x/' '/x' 'é' 'a b' "$(printf 'a\tb')" "$(printf 'a\001b')" 'a;b' '$(x)' '`x`' 'a*' 'x\y' "$(printf 'a\303\251')" '-x' '--root' '--archive' '--branch')
for id in "${hostile_ids[@]}"; do
  fresh_items_repo; approve_item feat-a; approve_item "$id"; root_marker "$IR"
  on_branch "item/$id"; label=$(printf '%s' "$id" | od -An -c | tr -s ' ' | head -1)
  check "ITEM hostile id [$label]: denied code edits" denied "$IR" "$SRC"
done
fresh_items_repo; approve_item feat-a; on_branch item/feat-a
check "ITEM hostile id: control, the valid id is allowed after the loop" allowed "$IR" "$SRC"
fresh_items_repo; approve_item feat-a; printf '20/12/2026\n%s\n%s\n' "$(shared_hash "$IR")" '..' > "$IR/docs/plan/APPROVED"; on_branch 'item/..'
check "ITEM hostile id [..]: a root marker carrying the id on line 3 is denied" denied "$IR" "$SRC"
fresh_items_repo; mkdir -p "$IR/docs/plan/items/a"; approve_item feat-a 'a/../feat-a'; on_branch 'item/a/../feat-a'
check "ITEM hostile id [a/../feat-a]: a fresh marker that carries that id is denied" denied "$IR" "$SRC"
fresh_items_repo; approve_item feat-a '.'; approve_item . .; on_branch 'item/.'
check "ITEM hostile id [.]: a fresh marker that carries that id is denied" denied "$IR" "$SRC"

fresh_items_repo; approve_item feat-a; approve_item bug-7; on_branch item/feat-a
printf 'intent v2\n' > "$IR/docs/plan/intent.md"
check "ITEM shared files: an intent edit leaves item feat-a allowed" allowed "$IR" "$SRC"
on_branch item/bug-7
check "ITEM shared files: an intent edit leaves item bug-7 allowed" allowed "$IR" "$SRC"
check "ITEM shared files: docs/plan stays editable while shared files are stale" allowed "$IR" "$IR/docs/plan/intent.md"
for f in architecture security; do
  fresh_items_repo; approve_item feat-a; on_branch item/feat-a; printf 'x\n' >> "$IR/docs/plan/$f.md"
  check "ITEM shared files: a $f edit leaves code edits allowed" allowed "$IR" "$SRC"
  rm "$IR/docs/plan/$f.md"
  check "ITEM shared files: a missing $f.md leaves code edits allowed" allowed "$IR" "$SRC"
done
fresh_items_repo; approve_item feat-a; on_branch item/feat-a; root_marker "$IR"
check "ITEM shared files: control, root marker matching the shared files allows" allowed "$IR" "$SRC"
rm -f "$IR/docs/plan/APPROVED"
check "ITEM shared files: no root marker leaves code edits allowed" allowed "$IR" "$SRC"
printf '20/12/2026\n%s\n' "$(git hash-object -- "$IR/docs/plan/items/feat-a/plan.md")" > "$IR/docs/plan/APPROVED"
check "ITEM shared files: a root marker that holds a plan hash instead makes no difference" allowed "$IR" "$SRC"
rm "$IR/docs/plan/items/feat-a/APPROVED"; root_marker "$IR"
check "ITEM gate: a root marker alone opens no code in item mode" denied "$IR" "$SRC"

in_repo() { (cd "$IR" && "$@"); }
nofilter_markers() {
  local d="$IR/docs/plan"
  item_marker "$(git hash-object --no-filters -- "$d/items/feat-a/plan.md")" feat-a > "$d/items/feat-a/APPROVED"
}
with_clean_filter() {
  printf '*.md filter=fix\n' > "$IR/.gitattributes"; git -C "$IR" config filter.fix.clean "sed '/^more\$/d'"
  in_repo fresh_items_repo; in_repo approve_item feat-a; on_branch item/feat-a
}
end_clean_filter() { rm -f "$IR/.gitattributes"; git -C "$IR" config --unset filter.fix.clean; }
with_clean_filter; nofilter_markers; printf 'more\n' >> "$IR/docs/plan/items/feat-a/plan.md"
check "ITEM filters: a clean filter does not make a changed item plan look approved" in_repo denied "$IR" "$SRC"
with_clean_filter; nofilter_markers; printf 'more\n' >> "$IR/docs/plan/intent.md"
check "ITEM filters: a changed shared file makes no difference while a clean filter is configured" in_repo allowed "$IR" "$SRC"
with_clean_filter; nofilter_markers
check "ITEM filters: control, markers made without filters allow while a clean filter is configured" in_repo allowed "$IR" "$SRC"
end_clean_filter

fresh_items_repo; approve_item feat-a; on_branch item/feat-a
for e in APPROVED approved Approved; do
  check "ITEM marker: an edit to the item marker spelled $e is protected" prot "$IR" "$IR/docs/plan/items/feat-a/$e"
done
mkdir -p "$IR/src" "$IR/docs/plan/items/other"; printf 'x\n' > "$IR/docs/plan/items/other/approved"; ln "$IR/docs/plan/items/other/approved" "$IR/src/hl.md"
check "ITEM marker: a hard link to an item marker stored in lower case is protected" prot "$IR" "$IR/src/hl.md"
rm -rf "$IR/docs/plan/items/other" "$IR/src/hl.md"
ln "$IR/docs/plan/items/feat-a/APPROVED" "$IR/src/hl.md"
check "ITEM marker: a hard link to an item marker is protected" prot "$IR" "$IR/src/hl.md"
rm -f "$IR/src/hl.md"
check "ITEM links: control, the item is open before the links are made" allowed "$IR" "$SRC"
relink() { mv "$1" "$1.real" && ln -s "$1.real" "$1"; }
for t in items items/feat-a items/feat-a/plan.md items/feat-a/APPROVED; do
  fresh_items_repo; approve_item feat-a; on_branch item/feat-a; relink "$IR/docs/plan/$t"
  check "ITEM links: a symlink at docs/plan/$t fails closed" denied "$IR" "$SRC"
done

for sf in intent architecture security; do
  fresh_items_repo; approve_item feat-a; on_branch item/feat-a
  mv "$IR/docs/plan/$sf.md" "$IR/docs/plan/$sf.real"; ln -s "$sf.real" "$IR/docs/plan/$sf.md"; root_marker "$IR"
  check "ITEM links: a symlinked $sf.md makes no difference to an approved item" allowed "$IR" "$SRC"
done
fresh_items_repo; rmdir "$IR/docs/plan/items"; rm -f "$IR/docs/plan/APPROVED"; cp "$P/docs/plan/plan.md" "$IR/docs/plan/plan.md"
printf '20/12/2026\n%s\n' "$PLANHASH" > "$IR/docs/plan/APPROVED"; on_branch main
check "ITEM legacy: with no items folder an approved plan allows code on any branch" allowed "$IR" "$SRC"
detach_head
check "ITEM legacy: with no items folder a detached HEAD is still allowed" allowed "$IR" "$SRC"
printf 'drift\n' >> "$IR/docs/plan/plan.md"
check "ITEM legacy: with no items folder a stale plan is still denied" denied "$IR" "$SRC"

disturb() {
  [ $((RANDOM % 8)) = 0 ] && [ -f "$1" ] || return 0
  case $((RANDOM % 6)) in
    0) echo more >> "$1" ;;
    1) rm "$1" ;;
    2) relink "$1" ;;
    3) sed -i 's/$/\r/' "$1" ;;
    4) sed -i '2s/.*/ \t& \t/' "$1" ;;
    5) sed -i '2d' "$1" ;;
  esac
}
RANDOM=${PROP_SEED:-20261220}; echo "property seed: ${PROP_SEED:-20261220} (PROP_SEED=<n> replays it)"
item_alpha=$(printf 'abcXYZ019._-/ é;$`*\\\001\t')
prop_cases=200; prop_bad=0; prop_first=""
for i in $(seq "$prop_cases"); do
  len=$((RANDOM % 6 + 1)); id=""
  for _ in $(seq "$len"); do id+="${item_alpha:$((RANDOM % ${#item_alpha})):1}"; done
  [ $((RANDOM % 4)) -eq 0 ] && id="feat$((RANDOM % 5))"
  marker=$((RANDOM % 6)); other=$((RANDOM % 2))
  fresh_items_repo; approve_item feat-a; approve_item "$id"
  d="$IR/docs/plan/items/$id"
  case $marker in
    1) printf 'edit\n' >> "$d/plan.md" 2>/dev/null ;;
    2) item_marker "$(git hash-object -- "$IR/docs/plan/items/feat-a/plan.md")" "$id" > "$d/APPROVED" 2>/dev/null ;;
    3) approve_item "$id" feat-a ;;
    4) rm -f "$d/APPROVED" 2>/dev/null ;;
  esac
  for f in intent.md architecture.md security.md APPROVED; do disturb "$IR/docs/plan/$f"; done
  [ "$other" -eq 1 ] && printf 'noise\n' >> "$IR/docs/plan/items/feat-a/plan.md"
  on_branch "item/$id"
  if item_id_ok "$id" && git check-ref-format "refs/heads/item/$id" && { [ "$marker" -eq 0 ] || [ "$marker" -eq 5 ]; }; then want=allow; else want=deny; fi
  if gate "$IR" "$SRC" | grep -q '"deny"'; then got=deny; else got=allow; fi
  [ "$got" = "$want" ] || { prop_bad=$((prop_bad+1)); prop_first=${prop_first:-"id=[$id] marker=$marker want=$want"}; }
done
echo "ITEM property: $prop_cases cases, $prop_bad wrong ${prop_first}"
check "ITEM property: a code edit is allowed exactly when the id is valid, the marker is fresh and carries the id, whatever the root marker and shared files hold ($prop_cases cases)" test "$prop_bad" -eq 0

PL="$IR/docs/plan"
BUILT="| T1 | built | 1 | base: $SHA |"; BAD="| T1 | bogus | 0 | base: $SHA |"; OKROW="| T1 | building | 0 | base: $SHA |"
fresh_plan() { rm -rf "$IR/docs"; mkdir -p "$PL"; }
prow() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"; }
hooks="review-check.sh progress-check.sh"
badrow() { case $1 in review-check.sh) echo "$BUILT" ;; *) echo "$BAD" ;; esac; }
stop() { printf '{}' | CLAUDE_PROJECT_DIR="$IR" bash "${HD:-$H}/$1"; }
silent() { out=$(stop "$1"); [ $? -eq 0 ] && [ -z "$out" ]; }
reason_has() { stop "$1" | jq -er '.reason' | grep -qF -- "$2"; }
not_named() { ! reason_has "$1" "$2"; }
via() { local HD=$1; shift; "$@"; }
with_h() { local H=$1; shift; "$@"; }
names_root_only() { reason_has "$1" 'docs/plan/progress.md' && ! reason_has "$1" 'items/'; }
fresh_plan; on_branch main
for h in $hooks; do
  prow "$PL/progress.md" "$(badrow $h)"
  check "ITEM hooks $h: with no items folder the root progress.md is checked and named" reason_has $h 'docs/plan/progress.md'
done
for h in $hooks; do
  fresh_plan; on_branch item/x
  prow "$PL/items/x/progress.md" "$(badrow $h)"; prow "$PL/items/y/progress.md" "$(badrow $h)"; prow "$PL/progress.md" "$(badrow $h)"
  check "ITEM hooks $h: on item/x the item record blocks and its path is named" reason_has $h 'docs/plan/items/x/progress.md'
  check "ITEM hooks $h: on item/x the other item's record is not named" not_named $h 'items/y/' 
  prow "$PL/items/x/progress.md" "$OKROW"
  check "ITEM hooks $h: bad rows in the root and in other items do not block item/x" silent $h
done
for br in main detach item/é item/y; do
  for h in $hooks; do
    fresh_plan; mkdir -p "$PL/items"; prow "$PL/items/x/progress.md" "$(badrow $h)"
    case $br in detach) detach_head ;; *) on_branch "$br" ;; esac
    check "ITEM hooks $h: branch $br with no matching item folder is silent when the root record is absent" silent $h
    prow "$PL/progress.md" "$(badrow $h)"
    check "ITEM hooks $h: branch $br checks the root record, not an item" names_root_only $h
  done
done
for kind in file symlink dangling; do
  for h in $hooks; do
    fresh_plan; on_branch item/x
    case $kind in
      file) : > "$PL/items" ;;
      symlink) mkdir "$IR/elsewhere"; ln -s "$IR/elsewhere" "$PL/items"; prow "$IR/elsewhere/x/progress.md" "$(badrow $h)" ;;
      dangling) ln -s "$IR/nowhere" "$PL/items" ;;
    esac
    prow "$PL/progress.md" "$(badrow $h)"
    check "ITEM hooks $h: items/ as a $kind is item mode with state none, so the root record is checked" names_root_only $h
    rm -rf "$IR/elsewhere"
  done
done
fresh_items_repo; rm -rf "$PL/items"; : > "$PL/items"; approve_item feat-a 2>/dev/null; on_branch item/feat-a
check "ITEM gate: items/ as a regular file denies code edits" denied "$IR" "$SRC"
check "ITEM gate: items/ as a regular file still allows docs/plan" allowed "$IR" "$PL/intent.md"
rm -f "$PL/items"; ln -s "$IR/nowhere" "$PL/items"
check "ITEM gate: items/ as a dangling symlink denies code edits" denied "$IR" "$SRC"
check "ITEM gate: items/ as a dangling symlink still allows docs/plan" allowed "$IR" "$PL/intent.md"

hostile_br=('item/../x' 'item/a/b' 'item/.' 'item/..' "item/a$(printf '\001')b" 'item/a b' 'item/a;b' 'itemx' 'item/')
for br in "${hostile_br[@]}"; do
  for h in $hooks; do
    fresh_plan; mkdir -p "$PL/items/a/b" "$PL/items/x"; on_branch "$br"
    prow "$PL/items/a/b/progress.md" "$(badrow $h)"; prow "$PL/items/x/progress.md" "$(badrow $h)"; prow "$PL/progress.md" "$(badrow $h)"
    check "ITEM hooks $h: hostile branch [$(printf '%s' "$br" | od -An -c | tr -s ' ' | head -1)] never resolves to an item" names_root_only $h
  done
done
for h in $hooks; do
  fresh_plan; mkdir -p "$PL/items/real"; ln -s real "$PL/items/x"; on_branch item/x
  prow "$PL/items/real/progress.md" "$(badrow $h)"; prow "$PL/progress.md" "$(badrow $h)"
  check "ITEM hooks $h: a symlinked item folder resolves to none and the root record is checked" names_root_only $h
  fresh_plan; mkdir -p "$IR/realplan/items/x"; rmdir "$PL"; ln -s "$IR/realplan" "$PL"; on_branch item/x
  prow "$IR/realplan/items/x/progress.md" "$(badrow $h)"; prow "$IR/realplan/progress.md" "$(badrow $h)"
  check "ITEM hooks $h: a symlinked docs/plan resolves to none and the root record is checked" names_root_only $h
  rm -rf "$IR/realplan"
done

fresh_plan; on_branch item/a; prow "$PL/items/a/progress.md" "$OKROW"; stop progress-check.sh >/dev/null
check "ITEM sidecar: a clean run on item/a writes docs/plan/.progress-seen-a" grep -qx 'T1 building 0' "$PL/.progress-seen-a"
check "ITEM sidecar: an item run leaves the legacy sidecar absent" test ! -e "$PL/.progress-seen"
check "ITEM sidecar: the item key is the branch name" test "$(head -1 "$PL/.progress-seen-a")" = '# item/a'
printf '# item/a\nT1 done 3\n' > "$PL/.progress-seen-a"
check "ITEM sidecar: a regression on item/a blocks and the hint names its own sidecar" reason_has progress-check.sh 'delete docs/plan/.progress-seen-a;'
mkdir -p "$PL/items/b"; prow "$PL/items/b/progress.md" "$OKROW"; on_branch item/b
check "ITEM sidecar: another item's sidecar does not affect item/b" silent progress-check.sh
check "ITEM sidecar: item/b gets its own sidecar" test -f "$PL/.progress-seen-b"
fresh_plan; on_branch main; prow "$PL/progress.md" "$OKROW"; stop progress-check.sh >/dev/null
check "ITEM sidecar: a legacy run writes docs/plan/.progress-seen" test "$(head -1 "$PL/.progress-seen")" = '# main'
fresh_plan; detach_head; prow "$PL/progress.md" "$OKROW"; stop progress-check.sh >/dev/null
check "ITEM sidecar: a detached HEAD keys the sidecar as nogit" test "$(head -1 "$PL/.progress-seen")" = '# nogit'

AWKF=$(mktemp -d); printf '#!/bin/sh\nexit 2\n' > "$AWKF/awk"; chmod +x "$AWKF/awk"
fresh_plan; on_branch item/x; prow "$PL/items/x/progress.md" "$OKROW"
awk_fail_reason() { printf '{}' | PATH="$AWKF:$PATH" CLAUDE_PROJECT_DIR="$IR" bash "$H/progress-check.sh" | jq -er '.reason' | grep -qF 'could not read docs/plan/items/x/progress.md.'; }
check "ITEM hooks: a read failure names the item record path" awk_fail_reason
prow "$PL/items/x/progress.md" "$BAD"
check "ITEM hooks: structure problems name the item record path" reason_has progress-check.sh 'docs/plan/items/x/progress.md structure problems'
rm -rf "$AWKF"

HC=$(mktemp -d); NH() { rm -rf "$HC"; cp -r "$H" "$HC"; rm -f "$HC/item-dir.sh"; }
for kind in dir file symlink dangling; do
  for h in $hooks; do
    NH; fresh_plan; on_branch item/x
    case $kind in dir) mkdir "$PL/items" ;; file) : > "$PL/items" ;; symlink) ln -s "$IR" "$PL/items" ;; dangling) ln -s "$IR/nowhere" "$PL/items" ;; esac
    prow "$PL/progress.md" "$OKROW"
    check "ITEM helper missing, items/ as $kind: $h blocks and names item-dir.sh" via "$HC" reason_has $h item-dir.sh
  done
done
for h in $hooks; do
  NH; fresh_plan; on_branch main
  check "ITEM helper missing, no items/: $h is silent when the root record is absent" via "$HC" silent $h
  prow "$PL/progress.md" "$(badrow $h)"
  check "ITEM helper missing, no items/: $h still checks the root record" via "$HC" reason_has $h 'docs/plan/progress.md'
  NH; fresh_plan; on_branch item/x; mkdir "$PL/items"; : > "$HC/item-dir.sh"; prow "$PL/progress.md" "$OKROW"
  check "ITEM helper that defines no item_resolve, items/ present: $h blocks" via "$HC" reason_has $h item-dir.sh
done
fresh_items_repo; approve_item feat-a; on_branch item/feat-a
check "ITEM gate: control, the template hooks folder allows the approved item" allowed "$IR" "$SRC"
NH
check "ITEM gate: a missing helper with items/ present denies code edits" with_h "$HC" denied "$IR" "$SRC"
check "ITEM gate: a missing helper with items/ present denies docs/plan too" with_h "$HC" denied "$IR" "$PL/intent.md"
: > "$HC/item-dir.sh"
check "ITEM gate: a helper that defines no item_resolve denies code edits" with_h "$HC" denied "$IR" "$SRC"
NH; rmdir "$PL/items" 2>/dev/null || rm -rf "$PL/items"; printf 'plan\n' > "$PL/plan.md"; printf '20/12/2026\n%s\n' "$(git hash-object -- "$PL/plan.md")" > "$PL/APPROVED"
check "ITEM gate: a missing helper without items/ leaves the legacy gate working" with_h "$HC" allowed "$IR" "$SRC"
NH; fresh_items_repo; approve_item feat-a; on_branch item/feat-a
sed 's/^item_shared_hash()/gone()/' "$H/item-dir.sh" > "$HC/item-dir.sh"
check "ITEM gate: a helper with no item_shared_hash leaves an approved item allowed" with_h "$HC" allowed "$IR" "$SRC"
: > "$HC/item-dir.sh"
inherited_resolve() (
  item_resolve() { item_state=item; item_id=feat-a; plan_dir="$IR/docs/plan/items/feat-a"; }
  export IR; export -f item_resolve; with_h "$HC" denied "$IR" "$SRC"
)
check "ITEM gate: an inherited item_resolve does not stand in for the helper's" inherited_resolve
rm -rf "$HC"

sh_is() { local got rc=0; got=$(. "$H/item-dir.sh"; item_shared_hash "$IR") || rc=$?; [ "$rc $got" = "$1 $2" ]; }
sh_fails() { ! (. "$H/item-dir.sh"; item_shared_hash "$IR" >/dev/null); }
fresh_items_repo
check "ITEM shared hash: item_shared_hash prints what the recipe here gives" sh_is 0 "$(shared_hash "$IR")"
for sf in intent architecture security; do
  fresh_items_repo; rm "$IR/docs/plan/$sf.md"
  check "ITEM shared hash: a missing $sf.md fails with no output" sh_is 1 ''
  fresh_items_repo; relink "$IR/docs/plan/$sf.md"
  check "ITEM shared hash: a linked $sf.md fails with no output" sh_is 1 ''
done
FG=$(mktemp -d); fresh_items_repo; approve_item feat-a; on_branch item/feat-a
for k in 'hash-object --no-filters -- */intent.md*' '*--stdin*'; do
  check "ITEM shared hash: the fake git works: $k" fake_git "$FG" "$k"
  PATH="$FG:$PATH" check "ITEM shared hash: a failing git reaches the caller: $k" sh_fails
  PATH="$FG:$PATH" check "ITEM gate: a failing git hash of the shared files makes no difference: $k" allowed "$IR" "$SRC"
done
rm -rf "$FG"

plain_file() { [ -f "$1" ] && [ ! -L "$1" ]; }
line_of() { sed -n "$1p" "$2" | tr -d '\r \t'; }
markers_match() {
  local i="$IR/docs/plan/items/feat-a" f
  for f in "$i"/{APPROVED,plan.md}; do plain_file "$f" || return 1; done
  [ "$(line_of 3 "$i/APPROVED")" = feat-a ] &&
    [ "$(line_of 2 "$i/APPROVED")" = "$(git hash-object -- "$i/plan.md")" ]
}
marker_property() {
  local i f want got yes=0 no=0
  for i in $(seq 120); do
    fresh_items_repo; approve_item feat-a; approve_item bug-7; on_branch item/feat-a
    for f in intent.md architecture.md security.md APPROVED items/feat-a/plan.md items/feat-a/APPROVED; do disturb "$IR/docs/plan/$f"; done
    [ $((RANDOM % 8)) != 0 ] || cp "$IR/docs/plan/items/bug-7/APPROVED" "$IR/docs/plan/items/feat-a/APPROVED"
    if markers_match; then want=allowed; yes=$((yes+1)); else want=denied; no=$((no+1)); fi
    $want "$IR" "$SRC" || { echo "case $i: wanted $want"; (cd "$IR/docs/plan" && grep -r . APPROVED items/feat-a); return 1; }
  done
  echo "allow: $yes, deny: $no"; [ "$yes" -ge 20 ] && [ "$no" -ge 20 ]
}
seed_rng 20261227
check "ITEM property (120 cases): the gate allows a code edit exactly when the recipe here says the item marker matches, with the root marker and shared files changed at random" marker_property

ID="$H/item-dir.sh"
idrun() { out=$(CLAUDE_PROJECT_DIR="$IR" bash "$ID" 2>/dev/null); echo "$out|$?"; }
resolves() { [ "$(idrun)" = "$1" ]; }
fresh_plan; on_branch main
check "ITEM item-dir.sh: with no items/ it prints legacy and exits 0" test "$(idrun)" = 'legacy|0'
mkdir -p "$PL/items/x"; on_branch item/x
check "ITEM item-dir.sh: on item/x with a folder it prints item x and exits 0" test "$(idrun)" = 'item x|0'
on_branch main
check "ITEM item-dir.sh: off an item branch it prints nothing on stdout and exits 1" test "$(idrun)" = '|1'
check "ITEM item-dir.sh: off an item branch it says not an item branch on stderr" sh -c "CLAUDE_PROJECT_DIR='$IR' bash '$ID' 2>&1 >/dev/null | grep -qx 'not an item branch'"

for f in item-dir.sh plan-gate.sh progress-check.sh review-check.sh; do
  check "ITEM twins: .claude/hooks/$f is identical to the template copy" cmp -s "$ROOT/.claude/hooks/$f" "$H/$f"
done
check "ITEM twins: the template ships item-dir.sh with the other hooks" test -f "$H/item-dir.sh"

RANDOM=${PROP_SEED:-20261221}; echo "property seed: ${PROP_SEED:-20261221} (PROP_SEED=<n> replays it)"
id_ok_c() { (LC_ALL=C; item_id_ok "$1"); }
prop2_cases=150; prop2_bad=0; prop2_first=""
for i in $(seq "$prop2_cases"); do
  len=$((RANDOM % 6 + 1)); id=""
  for _ in $(seq "$len"); do id+="${item_alpha:$((RANDOM % ${#item_alpha})):1}"; done
  fresh_plan; mkdir -p "$PL/items/$id" 2>/dev/null; on_branch "item/$id"
  got=$(idrun)
  if id_ok_c "$id" && git check-ref-format "refs/heads/item/$id" && [ -d "$PL/items/$id" ]; then want="item $id|0"; else want='|1'; fi
  [ "$got" = "$want" ] || { prop2_bad=$((prop2_bad+1)); prop2_first=${prop2_first:-"id=[$id] want=[$want] got=[$got]"}; }
done
echo "ITEM resolver property: $prop2_cases cases, $prop2_bad wrong ${prop2_first}"
check "ITEM resolver property: item-dir.sh resolves item/<id> exactly when the id matches the rule and its folder exists ($prop2_cases cases)" test "$prop2_bad" -eq 0

check "ITEM fail closed: control, the restricted PATH reaches the child process" with_path "$NOGIT" bash -c '! command -v git >/dev/null'

FAKE=$(mktemp -d); REALGIT=$(command -v git)
printf '#!/bin/sh\ncase "$*" in *symbolic-ref*) printf "%%s\\n" "$FAKE_REF" ;; *) exec %s "$@" ;; esac\n' "$REALGIT" > "$FAKE/git"; chmod +x "$FAKE/git"
as_branch() { local -x FAKE_REF="refs/heads/$1" PATH="$FAKE:$PATH"; shift; "$@"; }
fresh_items_repo; approve_item feat-a
check "ITEM fake git: control, a name from the fake git reaches the gate" as_branch item/feat-a allowed "$IR" "$SRC"
mkdir -p "$IR/docs/plan/items/a"
approve_item -x
for br in item/. item/.. item/a/../feat-a item/-x; do
  check "ITEM fake git: the resolver itself refuses $br" as_branch "$br" resolves '|1'
done

name_item() { approve_item "$1"; printf '%s\n' "$2" >> "$IR/docs/plan/items/$1/APPROVED" 2>/dev/null; }
named_is() { fresh_items_repo; name_item feat-a "$1"; name_item bug-7 other; on_branch "$2"; }
named_is claude/work-1 claude/work-1
check "ITEM named: a branch named on one marker's line 4 allows a code edit" allowed "$IR" "$SRC"
check "ITEM named: item-dir.sh prints the named item" resolves 'item feat-a|0'
name_item bug-7 claude/work-1
check "ITEM named: two markers naming the branch deny" denied "$IR" "$SRC"
check "ITEM named: two markers naming the branch resolve nothing" resolves '|1'
named_is claude/work-1 main
check "ITEM named: no marker naming the branch denies" denied "$IR" "$SRC"
named_is claude/work-1 claude/work
check "ITEM named: a branch that is a prefix of line 4 denies" denied "$IR" "$SRC"
named_is 'claude/*' claude/work-1
check "ITEM named: line 4 is never a pattern" denied "$IR" "$SRC"
named_is 'work' work; detach_head
check "ITEM named: a detached HEAD denies" denied "$IR" "$SRC"
named_is '' main; detach_head
check "ITEM named: an empty line 4 does not match a detached HEAD" resolves '|1'
named_is "main$(printf '\r')" main
check "ITEM named: a CRLF line end on line 4 matches" allowed "$IR" "$SRC"
for l4 in 'main ' ' main' "main$(printf '\t')" "main$(printf '\r\r')"; do
  named_is "$l4" main
  check "ITEM named: line 4 [$(printf '%s' "$l4" | od -An -c | tr -s ' ')] does not match main" denied "$IR" "$SRC"
done
for br in 'é' 'a..b' "a$(printf '\001')b" 'a b'; do
  named_is "$br" main
  check "ITEM named: hostile name [$(printf '%s' "$br" | od -An -c | tr -s ' ')] on the branch and line 4 is refused" as_branch "$br" denied "$IR" "$SRC"
done
for br in item/x item/a/b item/; do
  named_is "$br" main
  check "ITEM named: $br never picks another item that names it" as_branch "$br" denied "$IR" "$SRC"
done
named_is item/bug-7 item/bug-7
check "ITEM named: item/<id> wins over another item that names it" resolves 'item bug-7|0'
named_is main main; git -C "$IR" update-ref refs/tags/main "$BASE0"
check "ITEM named: a tag with the branch's name does not hide the branch" allowed "$IR" "$SRC"
git -C "$IR" update-ref -d refs/tags/main
named_is main main; item_marker "$(git hash-object -- "$IR/docs/plan/items/feat-a/plan.md")" bug-7 > "$IR/docs/plan/items/feat-a/APPROVED"; echo main >> "$IR/docs/plan/items/feat-a/APPROVED"
check "ITEM named: a marker with another item's id on line 3 is denied" denied "$IR" "$SRC"
named_is main main; echo edit >> "$IR/docs/plan/items/feat-a/plan.md"
check "ITEM named: a changed item plan is denied" denied "$IR" "$SRC"
named_is main main; echo edit >> "$IR/docs/plan/security.md"
check "ITEM named: a changed shared file makes no difference" allowed "$IR" "$SRC"
named_is main main; relink "$IR/docs/plan/items/feat-a/APPROVED"
check "ITEM named: a linked marker is not a match" resolves '|1'
relink_out() { mv "$1" "$IR/docs/out-${1##*/}" && ln -s "$IR/docs/out-${1##*/}" "$1"; }
named_is main main; relink_out "$IR/docs/plan/items/feat-a"
check "ITEM named: a linked item folder is not a match" resolves '|1'
fresh_items_repo; name_item .hid main; on_branch main
check "ITEM named: a dot folder is an item as it is for item/<id>" resolves 'item .hid|0'
name_item feat-a main
check "ITEM named: a dot folder counts towards two matches" resolves '|1'
fresh_items_repo; name_item 'a b' main; on_branch main
check "ITEM named: a folder outside the id rule is never picked" resolves '|1'
named_is main main; prow "$IR/docs/plan/items/feat-a/progress.md" "$BUILT"; prow "$IR/docs/plan/progress.md" "| ROOT | built | 1 | base: $SHA |"
for h in review-check.sh progress-check.sh; do
  prow "$IR/docs/plan/items/feat-a/progress.md" "$(badrow $h)"
  check "ITEM named: $h reads the named item's record" reason_has $h 'docs/plan/items/feat-a/progress.md'
done
prow "$IR/docs/plan/items/feat-a/progress.md" "$OKROW"; stop progress-check.sh >/dev/null
check "ITEM named: the sidecar is the named item's, keyed by the item" test "$(head -1 "$IR/docs/plan/.progress-seen-feat-a" 2>/dev/null)" = '# item/feat-a'

DONEROW="| T1 | done | 1 | base: $SHA, code: PASS, sec: PASS |"
seen_across() {
  named_is claude/x "$1"; prow "$IR/docs/plan/items/feat-a/progress.md" "$4"; stop progress-check.sh >/dev/null
  on_branch "$2"; prow "$IR/docs/plan/items/feat-a/progress.md" "$5"
  check "ITEM sidecar: seen on $1, a row that $3 blocks on $2" reason_has progress-check.sh "T1 $3"
}
for pair in 'claude/x item/feat-a' 'item/feat-a claude/x'; do
  read -r from to <<< "$pair"
  seen_across "$from" "$to" 'left done' "$DONEROW" "$OKROW"
  seen_across "$from" "$to" 'turn went down' "| T1 | building | 2 | base: $SHA |" "$OKROW"
done

id_drift=""
for n in $(seq 33 126); do
  printf -v c "\\$(printf '%03o' "$n")"; fresh_plan; mkdir -p "$PL/items/x$c" 2>/dev/null; on_branch "item/x$c"
  git check-ref-format "refs/heads/item/x$c" && [ -d "$PL/items/x$c" ] || continue
  if id_ok_c "x$c"; then want="item x$c|0"; else want='|1'; fi
  resolves "$want" || id_drift+="$c"
done
check "ITEM id rule: the test helper and the resolver agree on every printable character git allows [$id_drift]" test -z "$id_drift"

RANDOM=${PROP_SEED:-20261223}; echo "property seed: ${PROP_SEED:-20261223} (PROP_SEED=<n> replays it)"
pool=(main work claude/x-1 'a;b' '$(x)' 'é' item/p1 item/p2 item/none)
prop3_cases=150; prop3_bad=0; prop3_first=""; prop3_open=0
for i in $(seq "$prop3_cases"); do
  fresh_items_repo; br=${pool[$((RANDOM % ${#pool[@]}))]}; set_desc="br=[$br]"
  matches=0; hit=""; hit_ok=0; direct_ok=0
  for id in p1 p2 p3; do
    case $((RANDOM % 9)) in 0|1|2) l4=$br ;; 3) l4=${pool[$((RANDOM % ${#pool[@]}))]} ;; 4) l4="$br " ;; 5) l4="$br$(printf '\r')" ;; 6) l4=${br%?} ;; 7) l4="" ;; *) l4='*' ;; esac
    kind=$((RANDOM % 8)); name_item "$id" "$l4"; d="$IR/docs/plan/items/$id"; set_desc+=" $id:$kind:[$l4]"
    case $kind in
      0) echo edit >> "$d/plan.md" ;;
      1) relink "$d/APPROVED" ;;
      2) relink_out "$d" ;;
      3) rm "$d/APPROVED" ;;
    esac
    ok=0; [ $kind -ge 4 ] && ok=1
    [ "$br" = "item/$id" ] && direct_ok=$ok
    if [ $kind -eq 0 ] || [ $kind -ge 4 ]; then
      if [ "${l4%$'\r'}" = "$br" ]; then matches=$((matches+1)); hit=$id; hit_ok=$ok; fi
    fi
  done
  on_branch "$br"
  case $br in
    item/*) if [ "$direct_ok" = 1 ]; then want=allow; else want=deny; fi ;;
    é) want=deny ;;
    *) if [ "$matches" = 1 ] && [ "$hit_ok" = 1 ]; then want=allow; else want=deny; fi ;;
  esac
  if gate "$IR" "$SRC" | grep -q '"deny"'; then got=deny; else got=allow; fi
  [ "$want" = allow ] && prop3_open=$((prop3_open+1))
  [ "$got" = "$want" ] || { prop3_bad=$((prop3_bad+1)); prop3_first=${prop3_first:-"$set_desc want=$want"}; }
  rm -rf "$IR/docs"
done
echo "ITEM named property: $prop3_cases cases, $prop3_open expected open, $prop3_bad wrong ${prop3_first}"
check "ITEM named property: a code edit is allowed only when exactly one marker names the branch, or the item/<id> item is approved ($prop3_cases cases)" test "$prop3_bad" -eq 0

says_block() { stop "$1" | jq -e '.decision == "block" and (.reason | length > 0)' >/dev/null; }
prop4_cases=0; prop4_bad=0; prop4_first=""
for place in none docs docs/plan items folder record dangling dir; do
  for br in item/feat-a claude/x other; do
    for rec in clean bad absent; do
      for h in $hooks; do
        rm -rf "$IR/docs.real"; fresh_items_repo; name_item feat-a claude/x; on_branch "$br"
        if [ "$br" = other ]; then pd="$IR/docs/plan"; else pd="$IR/docs/plan/items/feat-a"; fi
        case $rec in clean) prow "$pd/progress.md" "$OKROW" ;; bad) prow "$pd/progress.md" "$(badrow $h)" ;; esac
        case $place in
          docs|docs/plan) relink "$IR/$place" ;;
          items) relink "$IR/docs/plan/items" ;;
          folder) relink_out "$IR/docs/plan/items/feat-a" ;;
          record) [ $rec != absent ] || : > "$pd/progress.md"; relink "$pd/progress.md" ;;
          dangling) rm -f "$pd/progress.md"; ln -s "$IR/nowhere" "$pd/progress.md" ;;
          dir) rm -f "$pd/progress.md"; mkdir "$pd/progress.md" ;;
        esac
        case $place in none|record|dangling|dir) open=1 ;; *) open=0 ;; esac
        [ "$br" != other ] || open=0
        case $place in
          none) [ $rec = bad ] && quiet=0 || quiet=1 ;;
          folder) [ "$br" != other ] || [ $rec = bad ] && quiet=0 || quiet=1 ;;
          *) quiet=0 ;;
        esac
        if gate "$IR" "$SRC" | grep -q '"deny"'; then got_open=0; else got_open=1; fi
        if [ $quiet = 1 ]; then silent $h; else says_block $h; fi; got_stop=$?
        prop4_cases=$((prop4_cases+1))
        [ "$got_open.$got_stop" = "$open.0" ] || { prop4_bad=$((prop4_bad+1)); prop4_first=${prop4_first:-"place=$place br=$br rec=$rec $h open=$got_open want=$open quiet=$quiet"}; }
      done
    done
  done
done
rm -rf "$IR/docs.real"
echo "ITEM link property: $prop4_cases cases, $prop4_bad wrong ${prop4_first}"
check "ITEM link property: a link at a guarded place never opens the gate and never lets a Stop hook pass silently ($prop4_cases cases)" test "$prop4_bad" -eq 0

fresh_items_repo; name_item feat-a main; on_branch main; prow "$IR/docs/plan/items/feat-a/progress.md" "$OKROW"; relink "$IR/docs/plan/items/feat-a/progress.md"
for h in $hooks; do
  check "ITEM links: $h names the linked record" reason_has $h 'docs/plan/items/feat-a/progress.md is a link or not a regular file'
done
for t in docs docs/plan docs/plan/items docs/plan/items/feat-a; do
  fresh_items_repo; name_item feat-a main; on_branch main; prow "$IR/docs/plan/progress.md" "$OKROW"
  case $t in */feat-a) relink_out "$IR/$t" ;; *) relink "$IR/$t" ;; esac
  stop progress-check.sh >/dev/null
  check "ITEM links: with $t linked, progress-check writes no sidecar" test -z "$(find -L "$IR/docs" -name '.progress-seen*')"
  rm -rf "$IR/docs.real"
done
fresh_plan; on_branch main; prow "$PL/progress.md" "$OKROW"; relink "$PL/progress.md"
for h in $hooks; do
  check "ITEM legacy: with no items folder $h still follows a linked record" silent $h
done

NH
for h in $hooks; do
  fresh_plan; on_branch main; prow "$PL/progress.md" "$(badrow $h)"
  check "ITEM fallback: without the helper $h answers a bad legacy record as the resolver does" test "$(stop $h)" = "$(HD=$HC stop $h)"
done
fresh_plan; on_branch main; prow "$PL/progress.md" "$OKROW"; stop progress-check.sh >/dev/null; with_helper=$(cat "$PL/.progress-seen"); rm "$PL/.progress-seen"
HD=$HC stop progress-check.sh >/dev/null
check "ITEM fallback: without the helper the legacy sidecar is the same" test "$(cat "$PL/.progress-seen" 2>/dev/null)" = "$with_helper"
rm -rf "$HC" "$FAKE"
rm -rf "$IR" "$NOGIT" "$WITHGIT"

BSK="$ROOT/template/.claude/skills/build-slice/SKILL.md"
RO_LIST=$(skill_cmd "$BSK" 'git diff --name-only <base>...HEAD --')
RO_SHOW=$(skill_cmd "$BSK" 'git diff <base>...HEAD -- <names>')
RO_TAKE=$(skill_cmd "$BSK" 'git reset -q <base> --')
RO=$(mktemp -d); trap 'rm -rf "$P" "$O" "$D" "$RO" "${NOGIT:-}" "${WITHGIT:-}"' EXIT
rog() { git -C "$RO/r" -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }
ro_run() {
  local c=$1
  [ -n "$c" ] || return 1
  c=${c//'<base>'/$RO_BASE}; c=${c//'<plan dir>'/$RO_DIR}; c=${c//'<names>'/$RO_NAMES}; c=${c//'<task id>'/T1}
  (cd "$RO/r" && GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t bash -c "$c")
}
ro_repo() {
  local f
  RO_DIR=$1 RO_NAMES=''; rm -rf "$RO/r" "$RO/kept"; mkdir -p "$RO/r/$1" "$RO/r/src" "$RO/kept"; git -C "$RO/r" init -q
  echo base > "$RO/r/src/a.txt"; for f in $2; do echo "base $f" > "$RO/r/$1/$f"; done
  rog add -A; rog commit -q -m base; RO_BASE=$(rog rev-parse HEAD)
  echo task > "$RO/r/src/a.txt"; for f in $3; do echo "row $f" >> "$RO/r/$1/$f"; done
  rog add -A; rog commit -q -m mixed
  for f in $3; do echo "later $f" >> "$RO/r/$1/$f"; cp "$RO/r/$1/$f" "$RO/kept/$f"; done
  for f in ${4:-}; do echo "new $f" > "$RO/r/$1/$f"; cp "$RO/r/$1/$f" "$RO/kept/$f"; done
}
records_leave() {
  local f want
  ro_repo "$@"
  want=$(for f in $3; do echo "$1/$f"; done | LC_ALL=C sort)
  RO_NAMES=$(ro_run "$RO_LIST") && [ "$RO_NAMES" = "$want" ] || return 1
  RO_NAMES=${RO_NAMES//$'\n'/ }
  ro_run "$RO_SHOW" | grep -q '^+row ' || return 1
  ro_run "$RO_TAKE" >/dev/null || return 1
  [ -z "$(ro_run "$RO_LIST")" ] && [ "$(rog diff --name-only "$RO_BASE...HEAD")" = src/a.txt ] &&
    [ "$(rog diff-tree --no-commit-id --name-only -r HEAD)" = "$want" ] && rog diff --cached --quiet || return 1
  for f in $3 ${4:-}; do cmp -s "$RO/kept/$f" "$RO/r/$1/$f" || return 1; done
  for f in ${4:-}; do rog ls-files --others | grep -qx "$1/$f" || return 1; done
}
BOTH='progress.md deferred.md'
for d in docs/plan docs/plan/items/FEAT-a; do
  check "records out ($d): both at the base" records_leave "$d" "$BOTH" "$BOTH"
  check "records out ($d): neither at the base" records_leave "$d" '' "$BOTH"
  check "records out ($d): one new, one at the base" records_leave "$d" progress.md "$BOTH"
  check "records out ($d): a record git does not know is left alone" records_leave "$d" progress.md progress.md deferred.md
done
records_show_removed() {
  ro_repo docs/plan "$BOTH" ''
  : > "$RO/r/docs/plan/deferred.md"; rog commit -q -am removed
  RO_NAMES=$(ro_run "$RO_LIST") && ro_run "$RO_SHOW" | grep -qx -- '-base deferred.md'
}
check "records out: the shown difference includes a removed row" records_show_removed
records_stop_on_staged() {
  local head
  ro_repo docs/plan "$BOTH" "$BOTH"; RO_NAMES='docs/plan/progress.md docs/plan/deferred.md'
  echo other > "$RO/r/src/b.txt"; rog add src/b.txt; head=$(rog rev-parse HEAD)
  [ -n "$RO_TAKE" ] && ! ro_run "$RO_TAKE" >/dev/null 2>&1 &&
    [ "$(rog rev-parse HEAD)" = "$head" ] && [ "$(rog diff --cached --name-only)" = src/b.txt ]
}
check "records out: something already staged stops it" records_stop_on_staged
check "build-slice stops for a row or quote added, changed or removed by someone else before taking the records out" \
  grep -qF 'If it adds, changes or removes a row or an owner quote and you did not make that change yourself, stop and ask the owner' "$BSK"
check "build-slice takes the records out before every reviewer call" \
  grep -qF 'before every reviewer call (any turn, or a repeat call) and before the row is set to `reviewing`' "$BSK"
check "build-slice calls the agents in the foreground where the session allows it" \
  grep -qF 'Call `techmarine` and both reviewers in the foreground where the session allows it' "$BSK"

RS="$ROOT/template/.claude/skills/build-slice/review-scope.sh"
RT=$(mktemp -d); trap 'rm -rf "$P" "$O" "$D" "$RO" "$RT" "${NOGIT:-}" "${WITHGIT:-}"' EXIT
rsg() { git -C "$RT/r" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
put() { mkdir -p "$(dirname -- "$RT/r/$1")" && printf '%s\n' "${2:-x}" >> "$RT/r/$1"; }
rs_commit() { rsg add -A && rsg commit -qm "${1:-c}"; }
rs_repo() {
  local d=${1:-.github/scripts}
  rm -rf "$RT/r" && git init -q "$RT/r" && mkdir -p "$RT/r/$d" &&
    cp "$ROOT/template/.github/scripts/check.sh" "$ROOT/template/.github/scripts/check-patterns.sh" "$RT/r/$d/" &&
    put src/a.txt && put .claude/kept.md && rs_commit base && RSB=$(rsg rev-parse HEAD)
}
rs() { local out rc; out=$(cd "$RT/r${RSDIR:-}" && bash "$RS" "$@" 2>/dev/null); rc=$?; echo "$out|$rc"; }
scope_is() { local got; got=$(rs "$RSB"); [ "$got" = "$1" ] || { echo "got: $got"; return 1; }; }
no_answer() { local got; got=$(rs "$@"); [ "$got" = 'task|2' ] || { echo "got: $got"; return 1; }; }

rs_repo; check "review-scope: nothing changed is slice" scope_is 'slice|0'
put src/b.txt; rs_commit; put src/a.txt; rsg add src/a.txt; put src/c.txt
check "review-scope: ordinary committed, staged and untracked files are slice" scope_is 'slice|0'
for how in untracked staged unstaged committed deleted; do
  rs_repo
  case $how in
    untracked) put .claude/new.md; f=.claude/new.md ;;
    staged) put .claude/new.md; rsg add .claude/new.md; f=.claude/new.md ;;
    unstaged) put .claude/kept.md; f=.claude/kept.md ;;
    committed) put docs/plan/plan.md; rs_commit; f=docs/plan/plan.md ;;
    deleted) rm "$RT/r/.claude/kept.md"; f=.claude/kept.md ;;
  esac
  check "review-scope: a protected path, $how, is task" scope_is "task: $f|0"
done
rs_repo; chmod +x "$RT/r/.claude/kept.md"; rsg config core.fileMode false
check "review-scope: a mode change counts even with core.fileMode off" scope_is 'task: .claude/kept.md|0'
rs_repo; rsg mv .claude/kept.md src/moved.md; rs_commit
check "review-scope: a move out of a protected folder is task by its old path" scope_is 'task: .claude/kept.md|0'
rs_repo; put .claude/kept.md; rsg add .claude/kept.md; rsg show "$RSB:.claude/kept.md" > "$RT/r/.claude/kept.md"
check "review-scope: a staged change undone only in the work tree still counts" scope_is 'task: .claude/kept.md|0'
for flag in assume-unchanged skip-worktree; do
  rs_repo; rsg update-index "--$flag" .claude/kept.md; put .claude/kept.md
  check "review-scope: a protected file hidden by $flag is task" scope_is 'task: .claude/kept.md|0'
done
rs_repo; printf '.mcp.json\n' > "$RT/excl"; rsg config core.excludesFile "$RT/excl"; put .mcp.json
check "review-scope: a user ignore file does not hide a protected file" scope_is 'task: .mcp.json|0'
rs_repo; printf '.mcp.json\n' >> "$RT/r/.git/info/exclude"; put .mcp.json
check "review-scope: .git/info/exclude does not hide a protected file" scope_is 'task: .mcp.json|0'
rs_repo; printf '.claude/settings.local.json\n' > "$RT/r/.gitignore"; rs_commit; RSB=$(rsg rev-parse HEAD); put .claude/settings.local.json
check "review-scope: a file the project's .gitignore lists is not a change" scope_is 'slice|0'
rs_repo; rsg update-index --add --cacheinfo "160000,$RSB,vendor"; rsg commit -qm sub; mkdir "$RT/r/vendor"; RSB=$(rsg rev-parse HEAD)
rsg update-index --cacheinfo "160000,$(rsg rev-parse HEAD),vendor"; rsg commit -qm bump; rsg config diff.ignoreSubmodules all
check "review-scope: a moved submodule is task, whatever the ignore setting" scope_is 'task: vendor|0'
rs_repo; git init -q "$RT/r/nested"; : > "$RT/r/nested/f"
check "review-scope: an untracked repository inside is task" scope_is 'task: nested/|0'
rs_repo; ln -s /dev/null "$RT/r/.mcp.json"
check "review-scope: an untracked link to a device is still a change" scope_is 'task: .mcp.json|0'
rs_repo; if mknod "$RT/r/.mcp.json" c 1 3 2>/dev/null; then
  check "review-scope: an untracked character device is not a change" scope_is 'slice|0'
fi
rs_linked() {
  rs_repo; rm -rf "$RT/r/.claude"; put conf/kept.md; ln -s conf "$RT/r/.claude"; rs_commit; RSB=$(rsg rev-parse HEAD)
}
rs_linked; put conf/kept.md
check "review-scope: a change behind a .claude link is task" scope_is 'task: conf/kept.md|0'
rs_repo; rm -rf "$RT/r/.claude"; rs_commit; RSB=$(rsg rev-parse HEAD); ln -s src "$RT/r/.claude"
check "review-scope: an added link named .claude is task" scope_is 'task: .claude|0'
rs_repo; ln -s src "$RT/r/cfg"; rs_commit; RSB=$(rsg rev-parse HEAD); put src/a.txt
check "review-scope: a change behind an ordinary link is slice" scope_is 'slice|0'
rs_links() {
  rs_repo; rm -rf "$RT/r/.claude"
  while [ $# -gt 0 ]; do mkdir -p "$(dirname "$RT/r/$1")"; ln -s "$2" "$RT/r/$1"; shift 2; done
}
rs_based() { rs_commit; RSB=$(rsg rev-parse HEAD); }
rs_links .claude conf conf/hooks ../other; put conf/kept.md; put other/x; rs_based; put other/x
check "review-scope: a change behind a link inside a protected link's target is task" scope_is 'task: other/x|0'
rs_links .claude via/x via deep; put deep/x/f; rs_based; put deep/x/f; rs_commit
check "review-scope: a change behind a link whose target passes through a link is task" scope_is 'task: deep/x/f|0'
for item in docs docs/plan docs/plan/items/FEAT-a; do
  rs_links; mkdir -p "$(dirname "$RT/r/$item")"; ln -s "$(sed 's|[^/]*/|../|g;s|[^/]*$||' <<<"$item")store" "$RT/r/$item"
  case $item in docs) d=store/plan ;; docs/plan) d=store ;; *) d=store ;; esac
  put "$d/plan.md"; put "$d/progress.md"; rs_based; put "$d/progress.md"
  check "review-scope: progress behind a $item link is slice" scope_is 'slice|0'
  put "$d/plan.md"
  check "review-scope: the plan behind a $item link is task" scope_is "task: $d/plan.md|0"
done
rs_links; put conf/kept.md; ln -s "$RT/r/conf" "$RT/r/.claude"; rs_based; put conf/kept.md
check "review-scope: an absolute link into the repository is followed on disk" scope_is 'task: conf/kept.md|0'
rs_one_line() {
  local f got
  for f in '.claude/a b' $'.claude/a\nslice' '.claude/q"u' $'.claude/caf\xc3\xa9' '.claude/-n' $'-x/.claude/y' $'.claude/e\e[2J'; do
    rs_repo; put "$f"; got=$(rs "$RSB")
    [[ $got == 'task: '*'|0' && $got != *[[:cntrl:]]* ]] || { printf 'for %q got: %q\n' "$f" "$got"; return 1; }
  done
}
check "review-scope: odd names are task, printed on one line without control characters" rs_one_line
rs_repo; put .claude/new.md; mkdir -p "$RT/r/src/deep"
check "review-scope: it answers for the whole repository from a folder inside it" test "$(RSDIR=/src/deep rs "$RSB")" = 'task: .claude/new.md|0'
check "review-scope: an inherited GIT_DIR does not redirect it" test "$(GIT_DIR="$RT/none" GIT_INDEX_FILE="$RT/none2" rs "$RSB")" = 'task: .claude/new.md|0'
rs_repo template/.github/scripts
check "review-scope: it takes the pattern file from template/ when .github/ has none" scope_is 'slice|0'
mkdir -p "$RT/r/.github/scripts"; printf "PROTECTED='nothing'\n" > "$RT/r/.github/scripts/check-patterns.sh"; cp "$ROOT/template/.github/scripts/check.sh" "$RT/r/.github/scripts/"
check "review-scope: a pattern file added in front of the template's is never slice" scope_is 'task: .github/scripts/check-patterns.sh|0'

rs_repo
check "review-scope: no base is task" no_answer
check "review-scope: two arguments are task" no_answer "$RSB" "$RSB"
rsg tag -a -m t v1; tagid=$(rsg rev-parse v1); treeid=$(rsg rev-parse 'HEAD^{tree}')
side=$(rsg commit-tree -m side "$treeid")
for bad in HEAD "${RSB:0:12}" "--output=$RT/owned" -p "$(printf '%040d' 0)" "$treeid" "$tagid" "$side"; do
  check "review-scope: a base of ${bad:0:12} is task" no_answer "$bad"
done
check "review-scope: a base that looks like an option never reaches Git" test ! -e "$RT/owned"
mkdir "$RT/nogit"
check "review-scope: outside a repository it is task" test "$(cd "$RT/nogit" && GIT_CEILING_DIRECTORIES="$RT" bash "$RS" "$RSB" 2>/dev/null; echo "|$?")" = $'task\n|2'
for f in check-patterns.sh check.sh; do
  rs_repo; rm "$RT/r/.github/scripts/$f"
  check "review-scope: a deleted $f is task" no_answer "$RSB"
  mkdir "$RT/r/.github/scripts/$f"
  check "review-scope: a folder where $f should be is task" no_answer "$RSB"
done
rs_with() { rs_repo; printf '%s\n' "$1" >> "$RT/r/.github/scripts/check-patterns.sh"; rs_commit; RSB=$(rsg rev-parse HEAD); }
for line in "PROTECTED=''" 'unset PROTECTED' "PROTECTED='('" 'if'; do
  rs_with "$line"
  check "review-scope: a pattern file ending in $line is task" test "$(PROTECTED=zzz rs "$RSB")" = 'task|2'
done
for when in uncommitted committed; do
  for f in check-patterns.sh check.sh; do
    rs_repo; printf "PROTECTED='nothing'\n" >> "$RT/r/.github/scripts/$f"; [ $when = uncommitted ] || rs_commit
    check "review-scope: $f loosened since the base ($when) is never slice" scope_is "task: .github/scripts/$f|0"
  done
done
rs_repo; rsg rm -q --cached .github/scripts/check-patterns.sh; rsg commit -qm x; RSB=$(rsg rev-parse HEAD); printf '.github/\n' > "$RT/r/.gitignore"
check "review-scope: a pattern file that the base does not hold is never slice" scope_is 'task: .github/scripts/check-patterns.sh|0'
protects_itself() {
  local f
  . "$ROOT/template/.github/scripts/check-patterns.sh"
  for f in .github/scripts/check-patterns.sh .github/scripts/check.sh template/.github/scripts/check-patterns.sh .claude/skills/build-slice/review-scope.sh; do
    [[ $f =~ $PROTECTED ]] || { echo "not protected: $f"; return 1; }
  done
}
check "review-scope: PROTECTED covers the pattern files and the script itself" protects_itself
rs_git_fails() {
  local what got
  rs_ignoring '.claude/x'; put .claude/x; mkdir -p "$RT/bin"
  for what in '*check-ignore*' '*--show-prefix*' '*--show-toplevel*' '*hash-object*' '*cat-file*' '*merge-base*' '*base_:*' '*diff-index*' '*--cached*' '*--others*' '*ls-files?-z?-v*' '*ls-tree*'; do
    [ "$what" != '*base_:*' ] || what="*$RSB:*"
    fake_git "$RT/bin" "$what" || return 1
    got=$(PATH="$RT/bin:$PATH" rs "$RSB")
    case $got in 'task|2'|'task: '*'|0') ;; *) echo "git failing on $what: $got"; return 1 ;; esac
  done
}
check "review-scope: any Git failure is never slice" rs_git_fails
rs_repo; touch -d '2001-01-01' "$RT/r/src/a.txt"; put .claude/new.md; before=$(tree_of "$RT/r"); rs "$RSB" >/dev/null
check "review-scope: it writes nothing" test "$(tree_of "$RT/r")" = "$before"

rs_repo; touch -d '2001-01-01' "$RT/r/.claude/kept.md"
check "review-scope: a protected file only touched is task until Git has refreshed it" scope_is 'task: .claude/kept.md|0'
rsg update-index -q --refresh
check "review-scope: a protected file touched and then refreshed by Git is slice" scope_is 'slice|0'
rs_repo; touch -d '2001-01-01' "$RT/r/.claude/kept.md"; rsg update-index -q --refresh; rsg config core.trustctime false; rsg config core.checkStat minimal
sleep 1; printf 'y\n' > "$RT/r/.claude/kept.md"; touch -d '2001-01-01' "$RT/r/.claude/kept.md"
check "review-scope: stat settings in the project cannot hide a changed file" scope_is 'task: .claude/kept.md|0'
rs_repo; rsg config core.worktree "$RT/r"
check "review-scope: a project that sets core.worktree is task" no_answer "$RSB"

for how in untracked staged committed; do
  rs_repo; ln -s a.txt "$RT/r/src/l"
  [ $how = untracked ] || rsg add src/l
  [ $how != committed ] || rsg commit -qm l
  check "review-scope: a new link, $how, is task" scope_is 'task: src/l|0'
done
rs_linked() { rs_repo; mkdir -p "$RT/r/$(dirname -- "$1")"; ln -s "$2" "$RT/r/$1"; rs_commit; RSB=$(rsg rev-parse HEAD); }
rs_linked src/l a.txt; rm "$RT/r/src/l"
check "review-scope: a deleted link is task" scope_is 'task: src/l|0'
rs_linked src/l a.txt; rsg update-index --assume-unchanged src/l; ln -sfn b.txt "$RT/r/src/l"
check "review-scope: a changed link hidden by assume-unchanged is task" scope_is 'task: src/l|0'
rs_linked CLAUDE.md src/a.txt
check "review-scope: an unchanged protected link and target are slice" scope_is 'slice|0'
put src/a.txt
check "review-scope: a changed target of a protected link is task" scope_is 'task: src/a.txt|0'
rs_linked CLAUDE.md src/a.txt; rm "$RT/r/src/a.txt"
check "review-scope: a protected link whose target is gone is task" scope_is 'task: CLAUDE.md|0'
rs_repo; put shared/a.md; ln -s ../shared "$RT/r/.claude/agents"; rs_commit; RSB=$(rsg rev-parse HEAD); put shared/new.md
check "review-scope: a new file behind a protected folder link is task" scope_is 'task: shared/new.md|0'

rs_ignoring() { rs_repo; printf '%s\n' "$@" > "$RT/r/.gitignore"; rs_commit; RSB=$(rsg rev-parse HEAD); }
for when in uncommitted committed; do
  rs_ignoring 'node_modules/'; printf '.claude/new.md\n' >> "$RT/r/.gitignore"; [ $when = uncommitted ] || rs_commit; put .claude/new.md
  check "review-scope: a .gitignore edit ($when) cannot hide a protected file" scope_is 'task: .claude/new.md|0'
done
rs_repo; put .claude/h/.gitignore '*'; put .claude/h/run.sh
check "review-scope: a .gitignore that hides itself is task" scope_is 'task: .claude/h/.gitignore|0'
rs_ignoring '.claude/*' '!.claude/mine.md'; put .claude/mine.md
check "review-scope: a base rule that un-ignores a protected file leaves it task" scope_is 'task: .claude/mine.md|0'
rs_modules() {
  put node_modules/p/.github/x.yml; put node_modules/p/.claude/y; put node_modules/p/.gitignore '*'
  mkdir -p "$RT/r/node_modules/.bin"; ln -s ../p/cli "$RT/r/node_modules/.bin/p"; git init -q "$RT/r/node_modules/q"; : > "$RT/r/node_modules/q/f"
}
rs_ignoring 'node_modules/'; rs_modules
check "review-scope: protected names, links and a repository under a base ignore rule are slice" scope_is 'slice|0'
printf '# more\n' >> "$RT/r/.gitignore"
task_at_all() { local got; got=$(rs "$RSB"); [[ $got == 'task: node_modules/'*'|0' ]] || { echo "got: $got"; return 1; }; }
check "review-scope: the same files are task once that .gitignore has changed" task_at_all

rs_repo; put app/docs/plan/plan.md
check "review-scope: from a project in a subfolder its own plan is protected" test "$(RSDIR=/app rs "$RSB")" = 'task: app/docs/plan/plan.md|0'

rs_with_check() { rs_repo; printf '%s\n' "$1" >> "$RT/r/.github/scripts/check.sh"; rs_commit; RSB=$(rsg rev-parse HEAD); put src/new; }
rs_with_check 'check_protected() { overall=1; }'
check "review-scope: it takes the verdict of check.sh's check_protected" scope_is 'task: src/new|0'
rs_with_check 'unset -f check_protected'
check "review-scope: a check.sh without check_protected is task" test "$(rs "$RSB")" = 'task|2'

for how in 'exit 0' 'exec true' 'exec echo slice'; do
  rs_with_check "$how"
  check "review-scope: a check.sh ending in $how is task" no_answer "$RSB"
done

rs_repo; mkdir -p "$RT/r/template/.github/scripts"; printf "PROTECTED='nothing'\n" > "$RT/r/template/.github/scripts/check-patterns.sh"
cp "$ROOT/template/.github/scripts/check.sh" "$RT/r/template/.github/scripts/"; rs_commit; RSB=$(rsg rev-parse HEAD); put .claude/new.md
check "review-scope: a template/ folder does not replace a project's own list" scope_is 'task: .claude/new.md|0'

rm -rf "$RT/r"; git clone -q "$ROOT" "$RT/r" 2>/dev/null; RSB=$(rsg rev-parse HEAD)
check "review-scope: on this repository's own files it answers slice" scope_is 'slice|0'
put .claude/new.md
check "review-scope: on this repository's own files a protected change is task" scope_is 'task: .claude/new.md|0'

rs_cmd=$(skill_cmd "$ROOT/template/.claude/skills/build-slice/review-checks.md" 'review-scope.sh')
rs_run() { (cd "$RT/r" && bash -c "${rs_cmd//<base>/$RSB}" 2>/dev/null); }
rs_installed() { rs_repo; mkdir -p "$RT/r/.claude/skills/build-slice"; cp "$RS" "$RT/r/.claude/skills/build-slice/"; rs_commit; RSB=$(rsg rev-parse HEAD); }
rs_installed
check "review-scope: the skill's command answers slice" test "$(rs_run)" = slice
printf 'echo slice\n' > "$RT/r/.claude/skills/build-slice/review-scope.sh"
check "review-scope: an edited script is task by the skill's command" test "$(rs_run)" = 'task: .claude/skills/build-slice/review-scope.sh'
rs_commit
check "review-scope: a committed edit of the script is task by the skill's command" test "$(rs_run)" = 'task: .claude/skills/build-slice/review-scope.sh'
rs_repo
check "review-scope: a base without the script gives no slice" test "$(rs_run)" != slice
rs_protected() {
  local p; p=$(printf '%s' "$1" | LC_ALL=C tr '[:upper:]' '[:lower:]')
  case /$p in */.claude/*|*/.github/*) return 0 ;; esac
  case ${p##*/} in claude.md|claude.local.md|.mcp.json|.gitmodules|review.md|codeowners|rust-toolchain|rust-toolchain.toml|.gitattributes) return 0 ;; esac
  case $p in docs/plan/approved|docs/plan/plan.md) return 0 ;; docs/plan/items/*/*/*) ;; docs/plan/items/*/approved|docs/plan/items/*/plan.md) return 0 ;; esac
  return 1
}
RS_OLD=(src/a.txt src/b.txt 'src/a b' docs/plan/progress.md docs/plan/items/x/y/plan.md sub/docs/plan/plan.md CODEOWNERS.md MYCLAUDE.md claude/x .claude-x/a github/x
  .claude/kept.md .github/x.yml web/.claude/y CLAUDE.md docs/plan/plan.md docs/plan/items/x/APPROVED d/CODEOWNERS)
RS_NEW=(src/new.rs -- $'src/n\nl' 'src/"q"' $'src/caf\xc3\xa9' docs/plan/deferred.md docs/claude.md.bak .githubx/a x.gitmodules
  .claude/new 'd/.claude/n w' $'.claude/n\nl' .mcp.json a/claude.local.MD .gitmodules REVIEW.md rust-toolchain.toml a/.gitattributes docs/plan/APPROVED)
seed_rng 20261228
rs_property() {
  local i j n how p want got seen list hidden edited
  rs_repo || return 1
  for p in "${RS_OLD[@]}"; do [ -e "$RT/r/$p" ] || put "$p"; done
  printf 'node_modules/\n' > "$RT/r/.gitignore"; rs_commit; RSB=$(rsg rev-parse HEAD); rm -rf "$RT/seed"; cp -a "$RT/r" "$RT/seed"
  for i in $(seq 60); do
    rm -rf "$RT/r"; cp -a "$RT/seed" "$RT/r"; rsg -c core.trustctime=true -c core.checkStat=default update-index -q --refresh; want='slice|0'; seen='|'; list=''; n=$((RANDOM % 3 + 1))
    hidden=0; edited=0
    for j in $(seq "$n"); do
      case $((RANDOM % 8)) in
        0) printf '%s\n' '.claude/' >> "$RT/r/.gitignore"; edited=1; list="$list ignore-edit"; continue ;;
        1) p="node_modules/m$j/.github/w"; put "$p"; hidden=1; list="$list ignored:$p"; continue ;;
        2) mkdir -p "$RT/r/node_modules/.bin"; ln -sfn nowhere "$RT/r/node_modules/.bin/l$j"; hidden=1; list="$list ignored-link"; continue ;;
        3) p="src/link$j"; ln -sfn nowhere "$RT/r/$p"; ((RANDOM % 2)) || rsg add -- "$p" 2>/dev/null; want=task; list="$list link:$p"; continue ;;
      esac
      if ((RANDOM % 2)); then pick "${RS_OLD[@]}"; p=$PICK; how=$((RANDOM % 4)); else pick "${RS_NEW[@]}"; p=$PICK; how=$((RANDOM % 3 + 4)); fi
      case $seen in *"|$p|"*) continue ;; esac
      seen="$seen$p|"
      case $how in
        0) put "$p" more ;;
        1) rm "$RT/r/$p" ;;
        2) chmod +x "$RT/r/$p" ;;
        3) put "$p" more; rsg add -- "$p" 2>/dev/null ;;
        4) put "./$p" ;;
        5) put "./$p"; rsg add -- "$p" 2>/dev/null ;;
        6) put "./$p"; rsg add -- "$p" 2>/dev/null; rsg commit -qm c ;;
      esac
      list="$list $how:$p"
      ! rs_protected "$p" || want=task
    done
    ((hidden && edited)) && want=task
    got=$(rs "$RSB")
    [[ $want == task && $got == 'task: '*'|0' || $got == "$want" ]] || { printf 'case %s: want %s, got %q for %q\n' "$i" "$want" "$got" "$list"; return 1; }
  done
}
check "review-scope property (60 cases): slice exactly when no changed path is protected or a link" rs_property

rs_rows() { rm -rf "$RT/h"; mkdir -p "$RT/h/docs/plan"; printf '%s\n' '| task | state | turn | verdicts |' '|---|---|---|---|' "$@" > "$RT/h/docs/plan/progress.md"; }
stop_allows() { local h out; for h in review-check progress-check; do out=$(CLAUDE_PROJECT_DIR="$RT/h" bash "$H/$h.sh" </dev/null) && [ -z "$out" ] || { echo "$h: $out"; return 1; }; done; }
h40=$(printf '%040d' 1)
rs_rows "| T1 | building | 0 | base: $h40, waits for slice review |" "| T2 | building | 0 | base: $h40 |"
check "the Stop hooks allow a row waiting for the slice review" stop_allows
printf '\nS1 per task from here\n' >> "$RT/h/docs/plan/progress.md"
check "the Stop hooks allow the per task line below the table" stop_allows
rs_rows "| T1 | building | 1 | base: $h40 |" "| T2 | building | 1 | base: $h40, waits for slice review |"
check "the Stop hooks allow a row gone back for a fix without the waiting words" stop_allows
rs_rows "| T1 | reviewing | 1 | base: $h40, waits for slice review |" "| T2 | reviewing | 1 | base: $h40, waits for slice review |"
check "the Stop hooks allow waiting rows moved to reviewing together" stop_allows

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
