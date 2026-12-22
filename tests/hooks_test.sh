#!/usr/bin/env bash
# Tests for the hook scripts in template/.claude/hooks. Run: bash tests/hooks_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
H="$ROOT/template/.claude/hooks"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1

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

# Root CLAUDE.md, CLAUDE.local.md and .mcp.json: hand edits only, before and after approval, for every edit tool. Only the root files are protected. A CLAUDE.md in a subfolder is a normal file.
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

IR="$P/ir"; mkdir -p "$IR"; git -C "$IR" init -q; git -C "$IR" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
BASE0=$(git -C "$IR" rev-parse HEAD)
item_id_ok() { [[ "$1" =~ ^[A-Za-z0-9._-]+$ ]] && [ "$1" != . ] && [ "$1" != .. ]; }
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
  { printf 'plan %s\n' "$1"; [ -z "${3:-}" ] || printf '%s\n' "$3"; } > "$d/plan.md" 2>/dev/null || return 0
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

hostile_ids=('..' '.' 'a/b' '../x' 'a/../b' '' 'x/' '/x' 'é' 'a b' "$(printf 'a\tb')" "$(printf 'a\001b')" 'a;b' '$(x)' '`x`' 'a*' 'x\y' "$(printf 'a\303\251')")
for id in "${hostile_ids[@]}"; do
  fresh_items_repo; approve_item feat-a; approve_item "$id"; root_marker "$IR"
  on_branch "item/$id"; label=$(printf '%s' "$id" | od -An -c | tr -s ' ' | head -1)
  check "ITEM hostile id [$label]: denied code edits" denied "$IR" "$SRC"
done
fresh_items_repo; approve_item feat-a; on_branch item/feat-a
check "ITEM hostile id: control, the valid id is allowed after the loop" allowed "$IR" "$SRC"
fresh_items_repo; approve_item feat-a; printf '20/12/2026\n%s\n%s\n' "$(shared_hash "$IR")" '..' > "$IR/docs/plan/APPROVED"; on_branch 'item/..'
check "ITEM hostile id [..]: a root marker carrying the id on line 3 is denied" denied "$IR" "$SRC"
fresh_items_repo; approve_item feat-a 'a/../feat-a'; on_branch 'item/a/../feat-a'
check "ITEM hostile id [a/../feat-a]: a fresh marker that carries that id is denied" denied "$IR" "$SRC"
fresh_items_repo; approve_item feat-a '.'; on_branch 'item/.'
check "ITEM hostile id [.]: a fresh marker that carries that id is denied" denied "$IR" "$SRC"

fresh_items_repo; approve_item feat-a; approve_item bug-7; on_branch item/feat-a
printf 'intent v2\n' > "$IR/docs/plan/intent.md"
check "ITEM shared files: an intent edit denies code on item feat-a" denied "$IR" "$SRC"
on_branch item/bug-7
check "ITEM shared files: an intent edit denies code on item bug-7" denied "$IR" "$SRC"
check "ITEM shared files: docs/plan stays editable while shared files are stale" allowed "$IR" "$IR/docs/plan/intent.md"
for f in architecture security; do
  fresh_items_repo; approve_item feat-a; on_branch item/feat-a; printf 'x\n' >> "$IR/docs/plan/$f.md"
  check "ITEM shared files: a $f edit denies code edits" denied "$IR" "$SRC"
done
fresh_items_repo; approve_item feat-a; on_branch item/feat-a; root_marker "$IR"
check "ITEM shared files: control, root marker matching the shared files allows" allowed "$IR" "$SRC"
rm -f "$IR/docs/plan/APPROVED"
check "ITEM shared files: no root marker denies code edits" denied "$IR" "$SRC"
printf '20/12/2026\n%s\n' "$(git hash-object -- "$IR/docs/plan/items/feat-a/plan.md")" > "$IR/docs/plan/APPROVED"
check "ITEM shared files: a root marker that holds a plan hash instead is denied" denied "$IR" "$SRC"

in_repo() { (cd "$IR" && "$@"); }
nofilter_markers() {
  local d="$IR/docs/plan"
  item_marker "$(git hash-object --no-filters -- "$d/items/feat-a/plan.md")" feat-a > "$d/items/feat-a/APPROVED"
  printf '20/12/2026\n%s\n' "$(cd "$d" && git hash-object --no-filters intent.md architecture.md security.md | git hash-object --stdin)" > "$d/APPROVED"
}
with_clean_filter() {
  printf '*.md filter=fix\n' > "$IR/.gitattributes"; git -C "$IR" config filter.fix.clean "sed '/^more\$/d'"
  in_repo fresh_items_repo; in_repo approve_item feat-a; on_branch item/feat-a
}
end_clean_filter() { rm -f "$IR/.gitattributes"; git -C "$IR" config --unset filter.fix.clean; }
with_clean_filter; nofilter_markers; printf 'more\n' >> "$IR/docs/plan/items/feat-a/plan.md"
check "ITEM filters: a clean filter does not make a changed item plan look approved" in_repo denied "$IR" "$SRC"
with_clean_filter; nofilter_markers; printf 'more\n' >> "$IR/docs/plan/intent.md"
check "ITEM filters: a clean filter does not make a changed shared file look approved" in_repo denied "$IR" "$SRC"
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
  check "ITEM links: a symlinked $sf.md fails closed even when the root marker hashes it" denied "$IR" "$SRC"
done
fresh_items_repo; rmdir "$IR/docs/plan/items"; rm -f "$IR/docs/plan/APPROVED"; cp "$P/docs/plan/plan.md" "$IR/docs/plan/plan.md"
printf '20/12/2026\n%s\n' "$PLANHASH" > "$IR/docs/plan/APPROVED"; on_branch main
check "ITEM legacy: with no items folder an approved plan allows code on any branch" allowed "$IR" "$SRC"
detach_head
check "ITEM legacy: with no items folder a detached HEAD is still allowed" allowed "$IR" "$SRC"
printf 'drift\n' >> "$IR/docs/plan/plan.md"
check "ITEM legacy: with no items folder a stale plan is still denied" denied "$IR" "$SRC"

RANDOM=${PROP_SEED:-20261220}; echo "property seed: ${PROP_SEED:-20261220} (PROP_SEED=<n> replays it)"
item_alpha=$(printf 'abcXYZ019._-/ é;$`*\\\001\t')
prop_cases=200; prop_bad=0; prop_first=""
for i in $(seq "$prop_cases"); do
  len=$((RANDOM % 6 + 1)); id=""
  for _ in $(seq "$len"); do id+="${item_alpha:$((RANDOM % ${#item_alpha})):1}"; done
  [ $((RANDOM % 4)) -eq 0 ] && id="feat$((RANDOM % 5))"
  marker=$((RANDOM % 6)); shared=$((RANDOM % 3)); other=$((RANDOM % 2))
  fresh_items_repo; approve_item feat-a; approve_item "$id"
  d="$IR/docs/plan/items/$id"
  case $marker in
    1) printf 'edit\n' >> "$d/plan.md" 2>/dev/null ;;
    2) item_marker "$(git hash-object -- "$IR/docs/plan/items/feat-a/plan.md")" "$id" > "$d/APPROVED" 2>/dev/null ;;
    3) approve_item "$id" feat-a ;;
    4) rm -f "$d/APPROVED" 2>/dev/null ;;
  esac
  [ "$shared" -eq 0 ] && printf 'more\n' >> "$IR/docs/plan/security.md"
  [ "$other" -eq 1 ] && printf 'noise\n' >> "$IR/docs/plan/items/feat-a/plan.md"
  on_branch "item/$id"
  if item_id_ok "$id" && { [ "$marker" -eq 0 ] || [ "$marker" -eq 5 ]; } && [ "$shared" -ne 0 ]; then want=allow; else want=deny; fi
  if gate "$IR" "$SRC" | grep -q '"deny"'; then got=deny; else got=allow; fi
  [ "$got" = "$want" ] || { prop_bad=$((prop_bad+1)); prop_first=${prop_first:-"id=[$id] marker=$marker shared=$shared want=$want"}; }
done
echo "ITEM property: $prop_cases cases, $prop_bad wrong ${prop_first}"
check "ITEM property: a code edit is allowed exactly when the id is valid, the marker is fresh and carries the id, and the shared files are unchanged ($prop_cases cases)" test "$prop_bad" -eq 0
rm -rf "$IR" "$NOGIT" "$WITHGIT"

EM=$(mktemp -d); EP="$EM/proj"; EDB="$EP/.git/fsm.db"; EBAD=$(printf 'c%.0s' {1..40})
trap 'rm -rf "$P" "$F" "$R" "$G" "$EM"' EXIT
efsm() { FSM_DB="$EDB" bash "$EP/scripts/fsm/fsm.sh" "$@"; }
ehook() { printf '{"hook_event_name":"Stop"}' | PATH="${EPATH:-$PATH}" CLAUDE_PROJECT_DIR="$EP" bash "$H/$1"; }
eblocked() { out=$(ehook "$1"); [ $? -eq 0 ] && [ "$(printf '%s' "$out" | jq -r '.decision')" = block ]; }
esilent() { out=$(ehook "$1"); [ $? -eq 0 ] && [ -z "$out" ]; }
both_block() { eblocked review-check.sh && eblocked progress-check.sh; }
engine_project() {
  rm -rf "$EP"; git init -q "$EP"; mkdir -p "$EP/scripts" "$EP/docs/plan" "$EP/.claude/hooks"
  cp -r "$ROOT/scripts/fsm" "$EP/scripts/fsm"; cp "$ROOT/scripts/secret-patterns.txt" "$EP/scripts/"; cp -r "$ROOT/docs/machines" "$EP/docs/machines"
  cp "$H/progress-check.sh" "$H/fsm-mode.sh" "$EP/.claude/hooks/"; rm -rf "$EP/scripts/fsm/__pycache__"
  efsm init >/dev/null; efsm add task E1 >/dev/null; efsm add task E2 >/dev/null; efsm add task E3 >/dev/null
  efsm transition task E1 developer_returned --role developer --attr base=$EBAD --attr turn=1 >/dev/null
  efsm transition task E3 developer_returned --role developer --attr base=$EBAD --attr turn=1 >/dev/null
}
snapshot() { rm -rf "$EM/snap"; cp -a "$EP" "$EM/snap"; }
restore() { rm -rf "$EP"; cp -a "$EM/snap" "$EP"; }
FNS="$(declare -f ehook eblocked esilent both_block efsm); H='$H'; EDB='$EDB'; EP='$EP'"
engine_project; snapshot
check "engine mode, healthy: progress-check passes the rows the engine generated" esilent progress-check.sh
check "engine mode, healthy: review-check lists exactly the engine's built items" sh -c "$FNS; ehook review-check.sh | jq -r .reason | grep -q 'not reviewed: E1,E3\.'"
check "engine mode: a hand-added built row is never listed, the drift blocks instead" sh -c "$FNS; printf '| E2 | built | 1 | base: $EBAD |\n' >> '$EP/docs/plan/progress.md'; ehook review-check.sh | jq -r .reason | grep -q 'differs' && ! ehook review-check.sh | jq -r .reason | grep -q 'E2'"
restore
check "engine mode: a hand edit that makes progress.md drift blocks both hooks" sh -c "$FNS; printf '| E2 | done | 1 | base: $EBAD |\n' >> '$EP/docs/plan/progress.md'; both_block"
restore
check "engine mode: a failed verify (edited export) blocks both hooks" sh -c "$FNS; sed -i 's/E1/EX/' '$EP/docs/plan/fsm-history.jsonl'; both_block"
restore
check "engine mode: a missing export blocks both hooks" sh -c "$FNS; rm '$EP/docs/plan/fsm-history.jsonl'; both_block"
restore
check "engine mode: a missing database blocks both hooks" sh -c "$FNS; rm '$EDB'*; both_block"
restore
check "engine mode: a corrupt database blocks both hooks" sh -c "$FNS; printf 'not a database, just text\n' > '$EDB'; both_block"
restore
check "engine mode: a missing fsm.sh blocks both hooks" sh -c "$FNS; rm '$EP/scripts/fsm/fsm.sh'; both_block"
restore
check "engine mode: a symlinked fsm.sh blocks both hooks" sh -c "$FNS; mv '$EP/scripts/fsm/fsm.sh' '$EM/real.sh'; ln -s '$EM/real.sh' '$EP/scripts/fsm/fsm.sh'; both_block"
restore
NOPY="$EM/nopy"; mkdir -p "$NOPY"; for t in bash cat head tr sed awk paste timeout git jq dirname printf find; do p=$(command -v "$t") && ln -s "$p" "$NOPY/$t"; done
check "engine mode: no python3 blocks both hooks" sh -c "$FNS; EPATH='$NOPY'; ! PATH='$NOPY' command -v python3 >/dev/null && both_block"
efsm add slice S9 >/dev/null; efsm transition slice S9 judge_fail --role judge >/dev/null 2>&1
check "engine mode: a view pending refusal from check blocks both hooks and names it (S2-T8-sec-5)" sh -c "$FNS; efsm check 2>&1 | grep -q 'view pending' && both_block && ehook review-check.sh | jq -r .reason | grep -q 'view pending'"
restore
check "signal: only docs/machines/task.json present, engine missing, blocks both hooks" sh -c "$FNS; rm -rf '$EP/scripts' '$EP/docs/plan/fsm-history.jsonl'; both_block"
restore
check "signal: only docs/plan/fsm-history.jsonl present, engine missing, blocks both hooks" sh -c "$FNS; rm -rf '$EP/scripts' '$EP/docs/machines'; both_block"
restore
check "signal: a dangling symlink at task.json still switches engine mode on" sh -c "$FNS; rm -rf '$EP/scripts' '$EP/docs/machines' '$EP/docs/plan/fsm-history.jsonl'; mkdir '$EP/docs/machines'; ln -s '$EM/gone' '$EP/docs/machines/task.json'; both_block"
restore
check "no signal files and no engine: both hooks stay silent as before" sh -c "$FNS; rm -rf '$EP/scripts' '$EP/docs/machines' '$EP/docs/plan'; mkdir -p '$EP/docs/plan'; esilent review-check.sh && esilent progress-check.sh"
restore
check "a missing fsm-mode.sh next to a hook blocks instead of passing" sh -c "mkdir '$EM/lone'; cp '$H/review-check.sh' '$H/progress-check.sh' '$EM/lone/'; for h in review-check.sh progress-check.sh; do printf '{}' | CLAUDE_PROJECT_DIR='$EP' bash '$EM/lone/'\$h | jq -e '.decision == \"block\"' >/dev/null || exit 1; done"
ESEED=${HOOKS_SEED:-$RANDOM$RANDOM}; RANDOM=$ESEED; ebad=0; ecases=200; pool=('"' '\' "'" $'\n' $'\t' ' ' 'a' 'Z' '7' '{' '}' '$' '`' '%' 'é' '-' '_' ':')
tok=$(head -c 60 /dev/zero | tr '\0' 'x')
for ((i=0; i<ecases; i++)); do
  s=""; n=$((RANDOM%60)); for ((j=0; j<n; j++)); do s+="${pool[RANDOM%${#pool[@]}]}"; done
  out=$(root=/x; . "$H/fsm-mode.sh"; fsm_block "$s ghp_$tok") || ebad=$((ebad+1))
  printf '%s' "$out" | jq -e '.decision == "block" and (.reason | test("xxxxxxxxxxxxxxxxxxxxxxxx") | not)' >/dev/null || ebad=$((ebad+1))
done
check "property (seed $ESEED, $ecases cases): the block output is valid JSON for any engine text, and a long token-like run never appears" test "$ebad" -eq 0
HX=$(printf 'x\n' | git hash-object --stdin); HY=$(printf 'y\n' | git hash-object --stdin); HZ=$(printf 'c%.0s' {1..40})
egate() { jq -n --arg p "$EP/$1" '{hook_event_name:"PreToolUse",tool_name:"Edit",tool_input:{file_path:$p}}' | PATH="${EPATH:-$PATH}" CLAUDE_PROJECT_DIR="$EP" bash "$H/plan-gate.sh"; }
egate_code() { egate src/a.rs; }
eg_allowed() { local o; o=$(egate "$1"); [ $? -eq 0 ] && [ -z "$o" ]; }
eg_denied() { local o; o=$(egate "$1"); [ $? -eq 0 ] && [ "$(printf '%s' "$o" | jq -r '.hookSpecificOutput.permissionDecision')" = deny ]; }
eg_closed() { eg_denied src/a.rs && eg_allowed docs/plan/intent.md; }
plan_project() {
  engine_project; mkdir -p "$EP/src"; : > "$EP/src/a.rs"; printf '%s\n' "$1" > "$EP/docs/plan/plan.md"
  printf '21/12/2026 abc\n%s\n' "$3" > "$EP/docs/plan/APPROVED"
  [ "$2" = none ] || { efsm add plan-approval plan >/dev/null; efsm transition plan-approval plan approve --role owner --attr quote=yes --attr plan_hash="$2" >/dev/null; }
}
EGFNS="$(declare -f efsm egate eg_denied eg_allowed eg_closed); H='$H'; EP='$EP'; EDB='$EDB'"
plan_project x "$HX" "$HX"; snapshot
check "engine plan gate: marker, engine and plan hash agree, a code edit is allowed" eg_allowed src/a.rs
check "engine plan gate: the agreeing state still protects the marker and .claude" sh -c "$EGFNS; eg_denied docs/plan/APPROVED && eg_denied .claude/hooks/plan-gate.sh"
echo "engine plan gate timing (one code-edit call):"; ( time egate_code >/dev/null ) 2>&1 | grep real
efsm transition plan-approval plan plan_changed --role developer --attr plan_hash="$HY" >/dev/null
check "engine plan gate: a stale item closes code edits" eg_closed
restore
plan_project x none "$HX"
check "engine plan gate: a missing plan-approval item closes code edits" eg_closed
plan_project x "$HX" "$HX"; snapshot
check "engine plan gate: a missing database closes code edits" sh -c "$EGFNS; rm '$EDB'*; eg_closed"
restore
check "engine plan gate: a corrupt database closes code edits" sh -c "$EGFNS; printf 'not a database\n' > '$EDB'; eg_closed"
restore
check "engine plan gate: no python3 closes code edits" sh -c "$EGFNS; EPATH='$NOPY'; ! PATH='$NOPY' command -v python3 >/dev/null && eg_closed"
check "engine plan gate: a missing fsm.sh closes code edits" sh -c "$EGFNS; rm '$EP/scripts/fsm/fsm.sh'; eg_closed"
restore
check "engine plan gate: a symlinked fsm.sh closes code edits" sh -c "$EGFNS; mv '$EP/scripts/fsm/fsm.sh' '$EM/real.sh'; ln -s '$EM/real.sh' '$EP/scripts/fsm/fsm.sh'; eg_closed"
restore
check "engine plan gate: a failed verify (edited export) closes code edits" sh -c "$EGFNS; sed -i 's/E1/EX/' '$EP/docs/plan/fsm-history.jsonl'; eg_closed"
restore
check "engine plan gate: a missing fsm-mode.sh closes code edits" sh -c "$EGFNS; mkdir '$EM/gl'; cp '$H/plan-gate.sh' '$EM/gl/'; H='$EM/gl'; eg_closed"
check "engine plan gate: the deny reason names the engine and leaks no engine text" sh -c "$EGFNS; printf 'not a database\n' > '$EDB'; egate src/a.rs | jq -r '.hookSpecificOutput.permissionDecisionReason' | grep -q 'state machine engine' && ! egate src/a.rs | grep -q 'not a database'"
restore
check "engine plan gate: without a signal file the gate ignores the engine and allows code edits" sh -c "$EGFNS; rm -rf '$EP/docs/machines' '$EP/docs/plan/fsm-history.jsonl' '$EP/scripts'; EPATH='$NOPY'; eg_allowed src/a.rs"
restore
check "engine plan gate: a withdrawn item whose hash is unchanged closes code edits" sh -c "$EGFNS; efsm transition plan-approval plan withdraw --role owner --attr quote=yes --attr plan_hash='$HX' >/dev/null && eg_closed"
restore
check "engine plan gate: a hollowed-out fsm-mode.sh (no fsm_engine_mode) closes code edits" sh -c "$EGFNS; mkdir '$EM/hl'; cp '$H/plan-gate.sh' '$EM/hl/'; : > '$EM/hl/fsm-mode.sh'; H='$EM/hl'; eg_closed"
restore
check "engine plan gate: task.json alone with a broken engine closes code edits" sh -c "$EGFNS; rm -rf '$EP/scripts' '$EP/docs/plan/fsm-history.jsonl'; eg_closed"
restore
check "engine plan gate: fsm-history.jsonl alone with a broken engine closes code edits" sh -c "$EGFNS; rm -rf '$EP/scripts' '$EP/docs/machines'; eg_closed"
restore
items_engine_project() {
  local f
  engine_project; mkdir -p "$EP/src" "$EP/docs/plan/items"; : > "$EP/src/a.rs"
  for f in intent architecture security; do printf '%s v1\n' "$f" > "$EP/docs/plan/$f.md"; done
  root_marker "$EP"; IR="$EP" approve_item feat-a "" "${2:-}"
  git -C "$EP" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base; git -C "$EP" checkout -q -b item/feat-a
  IH=$(git hash-object "$EP/docs/plan/items/feat-a/plan.md")
  [ "${1:-}" = none ] && return 0
  efsm add plan-approval feat-a >/dev/null; efsm transition plan-approval feat-a approve --role owner --attr quote=yes --attr plan_hash="${1:-$IH}" >/dev/null
}
items_engine_project; snapshot
check "engine items gate: marker, engine item and item plan hash agree, a code edit is allowed" eg_allowed src/a.rs
check "engine items gate: the agreeing state still protects the item marker" sh -c "$EGFNS; eg_denied docs/plan/items/feat-a/APPROVED"
restore
check "engine items gate: no python3 closes code edits" sh -c "$EGFNS; EPATH='$NOPY'; ! PATH='$NOPY' command -v python3 >/dev/null && eg_closed"
check "engine items gate: a corrupt database closes code edits" sh -c "$EGFNS; printf 'not a database\n' > '$EDB'; eg_closed"
restore
check "engine items gate: a failed verify (edited export) closes code edits" sh -c "$EGFNS; sed -i 's/E1/EX/' '$EP/docs/plan/fsm-history.jsonl'; eg_closed"
restore
check "engine items gate: a missing fsm.sh closes code edits" sh -c "$EGFNS; rm '$EP/scripts/fsm/fsm.sh'; eg_closed"
restore
check "engine items gate: a withdrawn item with the same hash closes code edits" sh -c "$EGFNS; efsm transition plan-approval feat-a withdraw --role owner --attr quote=yes --attr plan_hash='$IH' >/dev/null && eg_closed"
restore
check "engine items gate: a hollowed-out fsm-mode.sh closes code edits" sh -c "$EGFNS; mkdir '$EM/hi'; cp '$H/plan-gate.sh' '$EM/hi/'; : > '$EM/hi/fsm-mode.sh'; H='$EM/hi'; eg_closed"
restore
items_engine_project "$HX"
check "engine items gate: an engine hash that differs from the item's closes code edits" eg_closed
items_engine_project none
check "engine items gate: a missing engine item closes code edits" eg_closed
egate_bad=0; egate_cases=0
for eh in "$HX" "$HY" "$HZ"; do for st in approved withdrawn; do
  plan_project x "$eh" "$HX"
  [ "$st" = approved ] || efsm transition plan-approval plan withdraw --role owner --attr quote=yes --attr plan_hash="$eh" >/dev/null
  snapshot
  for mh in "$HX" "$HY" ""; do for pt in x y; do
    restore; printf '%s\n' "$pt" > "$EP/docs/plan/plan.md"; printf '21/12/2026 abc\n%s\n' "$mh" > "$EP/docs/plan/APPROVED"
    cur=$(git hash-object "$EP/docs/plan/plan.md"); egate_cases=$((egate_cases+1))
    if [ "$st" = approved ] && [ -n "$mh" ] && [ "$mh" = "$eh" ] && [ "$eh" = "$cur" ]; then want=allow; else want=deny; fi
    if eg_allowed src/a.rs; then got=allow; else got=deny; fi
    eg_allowed docs/plan/intent.md || got=bad
    [ "$got" = "$want" ] || egate_bad=$((egate_bad+1))
  done; done
done; done
check "property: a code edit is allowed exactly when marker, engine state approved and current plan hash are equal and present ($egate_cases cases, exhaustive)" test "$egate_bad" -eq 0 -a "$egate_cases" -eq 36
OPT='Engine edits: allowed'
opt_project() { local h; h=$(printf '%s\n' "$1" | git hash-object --stdin); plan_project "$1" "$h" "$h"; }
egt() { jq -n --arg t "$1" --arg k "$2" --arg p "$EP/$3" '{hook_event_name:"PreToolUse",tool_name:$t,tool_input:{($k):$p}}' | CLAUDE_PROJECT_DIR="$EP" bash "$H/plan-gate.sh"; }
fsm_reason() { egate "$1" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' | grep -qF "$OPT"; }
fsm_all_tools() { local t k o; for t in Edit Write MultiEdit NotebookEdit; do k=file_path; [ "$t" != NotebookEdit ] || k=notebook_path; o=$(egt "$t" "$k" "$1"); if [ "$2" = deny ]; then printf '%s' "$o" | jq -e '.hookSpecificOutput.permissionDecision=="deny"' >/dev/null || return 1; else [ -z "$o" ] || return 1; fi; done; }
opt_project x
for f in scripts/fsm/fsm.py scripts/fsm/fsm.sh scripts/fsm/new.py scripts/fsm/__pycache__/x.pyc SCRIPTS/Fsm/FSM.PY scripts/./fsm//fsm.py; do
  check "engine scripts: without the line $f is denied, and the reason names the line" fsm_reason "$f"
done
check "engine scripts: without the line every edit tool is denied" fsm_all_tools scripts/fsm/fsm.py deny
check "engine scripts: without the line code outside scripts/fsm/ is still allowed" eval 'eg_allowed src/a.rs && eg_allowed scripts/fsmx/a.py && eg_allowed scripts/a.py'
ln -s ../scripts/fsm/fsm.py "$EP/src/sym.py"; ln -s ../scripts/fsm "$EP/src/eng"; ln "$EP/scripts/fsm/fsm.py" "$EP/src/hard.py"; ln "$EP/scripts/fsm/fsm.py" "$EP/docs/plan/hard.md"
check "engine scripts: a symlink to a script is denied" eg_denied src/sym.py
check "engine scripts: a new file through a symlinked folder is denied" eg_denied src/eng/new.py
check "engine scripts: a hard link to a script is denied as an engine script" fsm_reason src/hard.py
check "engine scripts: a hard link under docs/plan/ is denied too" fsm_reason docs/plan/hard.md
printf 'x\n%s\n' "$OPT" > "$EP/docs/plan/plan.md"
check "engine scripts: the line added after approval (stale hash) is denied" eg_denied scripts/fsm/fsm.py
check "engine scripts: the line added after approval does not open a docs/plan/ hard link" eg_denied docs/plan/hard.md
# A sibling folder, so the engine still finds its project root and the gate reaches its own check.
mv "$EP/scripts/fsm" "$EP/scripts/eng"; ln -s eng "$EP/scripts/fsm"; printf 'x\n' > "$EP/docs/plan/plan.md"
ln "$EP/scripts/eng/lint.py" "$EP/src/hard2.py"
check "engine scripts: the real folder behind a symlinked scripts/fsm is denied" fsm_reason scripts/eng/new.py
check "engine scripts: a hard link into a symlinked scripts/fsm is denied" fsm_reason src/hard2.py
opt_project "$(printf 'x\n%s' "$OPT")"; ln "$EP/scripts/fsm/fsm.py" "$EP/src/hard.py"
check "engine scripts: with the line in the approved plan every edit tool is allowed" fsm_all_tools scripts/fsm/fsm.py allow
check "engine scripts: with the line a hard link to a script is allowed" eg_allowed src/hard.py
check "engine scripts: the line does not open .claude" eg_denied .claude/hooks/plan-gate.sh
for l in "> $OPT" "- \`$OPT\`" "$OPT " "  $OPT" "$OPT for tests" "engine edits: allowed"; do
  opt_project "$l"
  check "engine scripts: the line only inside another line [$l] is denied" fsm_reason scripts/fsm/fsm.py
done
opt_project x; rm -rf "$EP/docs/machines" "$EP/docs/plan/fsm-history.jsonl"
check "engine scripts: without engine mode an edit under scripts/fsm/ is allowed as before" eg_allowed scripts/fsm/fsm.py
printf 'y\n' > "$EP/docs/plan/plan.md"; ln "$EP/scripts/fsm/fsm.py" "$EP/docs/plan/hard.md"
check "engine scripts: without engine mode a docs/plan/ hard link stays editable as before" eg_allowed docs/plan/hard.md
items_engine_project "" "$OPT"
check "engine scripts, items: the line in the approved item plan allows the edit" eg_allowed scripts/fsm/fsm.py
items_engine_project; printf '%s\n' "$OPT" > "$EP/docs/plan/plan.md"
check "engine scripts, items: the line in the root plan.md does not count" fsm_reason scripts/fsm/fsm.py
printf '%s\n' "$OPT" >> "$EP/docs/plan/items/feat-a/plan.md"
check "engine scripts, items: the line added to the item plan after approval is denied" eg_denied scripts/fsm/fsm.py

ESEED=${HOOKS_SEED:-$RANDOM$RANDOM}; RANDOM=$ESEED; fbad=0; fcases=0
flip_case() { local i c; FLIP=""; for ((i=0; i<${#1}; i++)); do c=${1:i:1}; ((RANDOM%2)) && c=${c^^}; FLIP+=$c; done; }
seps=(/ // /./); names=(fsm.py fsm.sh lint.py new.py .hidden 'a b.py' sub/deep.py __pycache__/m.pyc)
for plan in "$OPT" "$(printf 'a\r\n%s\r\nb\r' "$OPT")" "x $OPT" "$OPT."; do
  opt_project "$plan"; case "$plan" in "$OPT"|a*) want=allow ;; *) want=deny ;; esac
  for ((i=0; i<12; i++)); do
    flip_case scripts; a=$FLIP; flip_case fsm; b=$FLIP
    f="$a${seps[RANDOM%3]}$b${seps[RANDOM%3]}${names[RANDOM%${#names[@]}]}"; fcases=$((fcases+1))
    if eg_allowed "$f"; then got=allow; else got=deny; fi
    [ "$got" = "$want" ] || { fbad=$((fbad+1)); echo "  case $f: $got, want $want"; }
  done
done
check "property (seed $ESEED, $fcases cases): a path under scripts/fsm/ is allowed exactly when the approved plan has the whole line" test "$fbad" -eq 0
echo "engine timing (one check call):"; ( time FSM_DB="$EDB" bash "$EP/scripts/fsm/fsm.sh" check >/dev/null 2>&1 ) 2>&1 | grep real

WD="$EM/wd"; NOTO="$EM/noto"; mkdir -p "$WD" "$NOTO"
cp "$H"/review-check.sh "$H"/progress-check.sh "$H"/plan-gate.sh "$WD/"; sed 's/^FSM_LIMIT=20$/FSM_LIMIT=1/' "$H/fsm-mode.sh" > "$WD/fsm-mode.sh"
for t in bash cat head tr sed awk paste git jq dirname printf sleep python3; do p=$(command -v "$t") && ln -s "$p" "$NOTO/$t"; done
quick() { local t0=$SECONDS; "$@" && [ $((SECONDS - t0)) -lt 6 ]; }
both_block_wd() { local H="$WD" EPATH="$NOTO"; both_block; }
engine_project; printf '#!/usr/bin/env bash\nsleep 8\n' > "$EP/scripts/fsm/fsm.sh"
check "no timeout: a hanging engine is stopped at the limit and both Stop hooks block" quick both_block_wd
check "with timeout installed the same limit applies" quick eval 'H="$WD" eblocked review-check.sh'
printf '#!/usr/bin/env bash\nsleep 8 &\nexit 1\n' > "$EP/scripts/fsm/fsm.sh"
check "no timeout: an engine that leaves a process holding its output does not hang the hooks" quick both_block_wd
engine_project; efsm add task W1 >/dev/null
check "no timeout: a healthy engine still passes under the limit" eval 'H="$WD" EPATH="$NOTO" esilent progress-check.sh'

engine_project; FDB="$EM/other.db"; FSM_DB="$FDB" bash "$EP/scripts/fsm/fsm.sh" init >/dev/null
fsm_db_hook() { printf '{}' | env "$1=$2" CLAUDE_PROJECT_DIR="$EP" bash "$H/$3"; }
check "FSM_DB set in the session is ignored by the Stop hooks" eval '[ -z "$(fsm_db_hook FSM_DB "$FDB" progress-check.sh)" ] && fsm_db_hook FSM_DB "$FDB" review-check.sh | jq -r .reason | grep -q "not reviewed: E1,E3\."'
git init -q "$EM/elsewhere"
check "GIT_DIR set in the session does not move the hooks to another database" eval '[ -z "$(fsm_db_hook GIT_DIR "$EM/elsewhere/.git" progress-check.sh)" ]'
rm "$EDB"*
check "FSM_DB cannot stand in for the repository database" eval 'FSM_DB="$FDB" both_block'

engine_project
hollow_blocks() {
  local d="$EM/hollow" h; rm -rf "$d"; mkdir -p "$d"; cp "$H/review-check.sh" "$H/progress-check.sh" "$d/"; printf '%s\n' "$1" > "$d/fsm-mode.sh"
  for h in review-check.sh progress-check.sh; do printf '{}' | CLAUDE_PROJECT_DIR="$EP" bash "$d/$h" | jq -e '.decision == "block" and (.reason | test("missing or incomplete"))' >/dev/null || return 1; done
}
check "an empty fsm-mode.sh blocks both Stop hooks" hollow_blocks ''
for fn in fsm_engine_mode fsm_block fsm_engine_call fsm_stop_gate; do
  check "fsm-mode.sh without $fn blocks both Stop hooks" hollow_blocks "$(cat "$H/fsm-mode.sh"; echo "unset -f $fn")"
done

NOFIND="$EM/nofind"; mkdir -p "$NOFIND"; for t in bash cat head tr sed cut git jq dirname printf wc python3; do p=$(command -v "$t") && ln -s "$p" "$NOFIND/$t"; done
no_find() { local EPATH="$NOFIND"; eg_denied "$1" && egate "$1" | grep -q 'needs find'; }
plan_project x "$HX" "$HX"
check "plan-gate: control, with find the approved edit is allowed" eg_allowed src/a.rs
check "plan-gate: no find on PATH denies a code edit after approval" no_find src/a.rs
rm "$EP/docs/plan/APPROVED"
check "plan-gate: no find on PATH denies a docs/plan edit before approval" no_find docs/plan/intent.md
printf '#!/bin/sh\nexit 0\n' > "$NOFIND/find"; chmod +x "$NOFIND/find"
check "plan-gate: a find that cannot compare files is treated as missing" no_find docs/plan/intent.md

link_project() { opt_project x; mkdir -p "$EP/src/pkg" "$EP/docs/plan"; : > "$EP/src/pkg/m.py"; }
link_project; ln -s ../../src/a.rs "$EP/scripts/fsm/helper.py"
check "linked engine file: an edit to its target is denied, and the reason names the line" fsm_reason src/a.rs
check "linked engine file: docs/plan stays editable" eg_allowed docs/plan/intent.md
link_project; ln -s ../../src/later.py "$EP/scripts/fsm/later.py"
check "linked engine file: creating a dangling link's target is denied" eg_denied src/later.py
link_project; ln -s ../../src/pkg "$EP/scripts/fsm/pkg"
check "linked engine folder: a file in it is denied" eg_denied src/pkg/m.py
check "linked engine folder: a new file in it is denied" eg_denied src/pkg/new.py
link_project; : > "$EP/docs/plan/tool.py"; ln -s ../../docs/plan/tool.py "$EP/scripts/fsm/tool.py"
check "linked engine file: a target under docs/plan is denied" fsm_reason docs/plan/tool.py
opt_project "$(printf 'x\n%s' "$OPT")"; ln -s ../../src/a.rs "$EP/scripts/fsm/helper.py"
check "linked engine file: with the line in the approved plan the target is allowed" eg_allowed src/a.rs
link_project; ln -s ../../src/a.rs "$EP/scripts/fsm/helper.py"; rm -rf "$EP/docs/machines" "$EP/docs/plan/fsm-history.jsonl"
check "linked engine file: without engine mode nothing changes" eg_allowed src/a.rs
LSEED=${HOOKS_SEED:-$RANDOM$RANDOM}; RANDOM=$LSEED; lbad=0; dirs=(src src/pkg lib docs); lnames=(m.py 'a b.py' .h x.rs)
link_project; mkdir -p "$EP/lib" "$EP/scripts/fsm/sub"
for ((i=0; i<24; i++)); do
  t="${dirs[RANDOM%4]}/${lnames[RANDOM%4]}"; in=""; ((RANDOM%2)) && in=sub/; l="$EP/scripts/fsm/${in}l$i.py"; up=../..; [ -z "$in" ] || up=../../..
  ((RANDOM%2)) && : > "$EP/$t"; ln -s "$up/$t" "$l"
  eg_denied "$t" || { lbad=$((lbad+1)); echo "  case $t via $l: allowed"; }
  rm -f "$l" "$EP/$t"
done
check "property (seed $LSEED, 24 cases): the target of any link inside scripts/fsm/, present or not, is denied" test "$lbad" -eq 0

engine_project; printf '#!/usr/bin/env bash\nsleep 8\n' > "$EP/scripts/fsm/fsm.sh"
check "an exported SHELLOPTS=monitor does not switch the limit off" quick eval 'out=$(printf "{}" | env SHELLOPTS=monitor PATH="$NOTO" CLAUDE_PROJECT_DIR="$EP" bash "$WD/review-check.sh") && printf "%s" "$out" | jq -e ".decision == \"block\"" >/dev/null'
check "a stopped engine is reported as stopped at the limit" eval 'H="$WD" ehook review-check.sh | jq -r .reason | grep -q "stopped after the 1 second limit"'

OLDFIND="$EM/oldfind"; cp -a "$NOFIND" "$OLDFIND"; realfind=$(command -v find)
for o in -quit -iname -L; do
  printf '#!/bin/sh\nfor a in "$@"; do [ "$a" != %s ] || exit 1; done\nexec %s "$@"\n' "$o" "$realfind" > "$OLDFIND/find"; chmod +x "$OLDFIND/find"
  check "plan-gate: a find without $o is treated as missing" eval 'EPATH="$OLDFIND" eg_denied docs/plan/intent.md'
done

prot_reason() { egate "$1" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' | grep -qF 'Protected file'; }
claude_link() { link_project; ln -s "$2" "$EP/.claude/$1"; }
claude_link hooks/x.sh ../../src/a.rs
check "linked .claude file: an edit to its target is denied as protected" prot_reason src/a.rs
check "linked .claude file: other files stay editable" eval 'eg_allowed src/pkg/m.py && eg_allowed docs/plan/intent.md'
claude_link skills ../src/pkg
check "linked .claude folder: a file in it is denied" prot_reason src/pkg/m.py
check "linked .claude folder: a new file in it, at any depth, is denied" eval 'prot_reason src/pkg/new.py && prot_reason src/pkg/deep/new.py'
claude_link later.sh ../src/later.sh
why() { egate "$1" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' | grep -qF "$2"; }
check "dangling .claude link: creating its target is denied, and the reason says a link points to nothing" why src/later.sh "A link in .claude/ points to nothing"
check "dangling .claude link: the reason names no link and no file" eval '! egate src/later.sh | grep -q "later"'
check "dangling .claude link: docs/plan stays editable" eg_allowed docs/plan/intent.md
link_project; mkdir -p "$EP/.claude/worktrees/w"; ln -s gone "$EP/.claude/worktrees/w/l"
check "a dangling link in a .claude worktree does not block code edits" eg_allowed src/a.rs
link_project; : > "$EP/docs/plan/n"; mkdir "$EP/docs/plan/eng"; ln -s ../../docs/plan/eng "$EP/scripts/fsm/eng"
check "linked engine folder under docs/plan: a new file in it is denied" fsm_reason docs/plan/eng/new.py
CSEED=${HOOKS_SEED:-$RANDOM$RANDOM}; RANDOM=$CSEED; cbad=0
link_project; mkdir -p "$EP/lib" "$EP/.claude/sub"
for ((i=0; i<24; i++)); do
  d="${dirs[RANDOM%4]}/t$i"; mkdir -p "$EP/$d"; t="$d/${lnames[RANDOM%4]}"; in=""; ((RANDOM%2)) && in=sub/
  l="$EP/.claude/${in}l$i"; up=..; [ -z "$in" ] || up=../..
  case $((RANDOM%3)) in 0) : > "$EP/$t"; ln -s "$up/$t" "$l" ;; 1) ln -s "$up/$d" "$l" ;; 2) ln -s "$up/$t" "$l" ;; esac
  eg_denied "$t" || { cbad=$((cbad+1)); echo "  case $t via $l: allowed"; }
  rm -rf "$l" "$EP/$d"
done
check "property (seed $CSEED, 24 cases): the target of any link inside .claude/ (file, folder or not there yet) is denied" test "$cbad" -eq 0

wt_link() { link_project; mkdir -p "$EP/.claude/worktrees/w"; ln -s "$1" "$EP/.claude/worktrees/w/l"; }
wt_link ../../../src
check "a worktree link to a source folder leaves that source editable" eg_allowed src/a.rs
wt_link ../../..
check "a worktree link to the project root leaves code and docs/plan editable" eval 'eg_allowed src/a.rs && eg_allowed src/new.rs && eg_allowed docs/plan/intent.md'
link_project; wt="$EP/.claude/worktrees/w"
for ((i=0; i<9; i++)); do mkdir -p "$wt/p$i"; done
for ((i=0; i<9; i++)); do for ((j=0; j<9; j++)); do [ "$i" = "$j" ] || ln -s "../p$j" "$wt/p$i/l$j"; done; done
check "a worktree dense with links between sibling folders does not slow the gate down" quick eg_allowed src/a.rs
link_project; mkdir -p "$EP/.claude/worktrees/w"; : > "$EP/.claude/worktrees/w/f"; ln "$EP/.claude/worktrees/w/f" "$EP/src/hard.rs"
check "a hard link to a file in a worktree is still denied" prot_reason src/hard.rs

for up in ../.. ../../..; do
  link_project; mkdir "$EP/.claude/skills"; ln -s "$up" "$EP/.claude/skills/x"
  check ".claude link $up: a new root file and a file in a new folder are denied with their own reason" eval 'why newroot.txt "leads to the project root or above" && why newdir/sub/new.py "leads to the project root or above" && eg_denied src/a.rs'
  check ".claude link $up: docs/plan stays editable, old and new files" eval 'eg_allowed docs/plan/plan.md && eg_allowed docs/plan/new.md'
  check ".claude link $up: the markers stay protected" eval 'eg_denied docs/plan/APPROVED && eg_denied docs/plan/learnings.md'
  : > "$EP/.claude/settings.json"; ln "$EP/.claude/settings.json" "$EP/docs/plan/hard.md"
  check ".claude link $up: a docs/plan hard link to a .claude file is still denied" prot_reason docs/plan/hard.md
done

two_links() {
  link_project; mkdir -p "$EP/docs/plan/sub" "$EP/.claude/skills"; : > "$EP/docs/plan/held.md"
  [ -z "$1" ] || ln -s "$1" "$EP/.claude/skills/x"
  if [ "$2" = file ]; then ln -s ../../docs/plan/held.md "$EP/.claude/skills/y"; else ln -s ../../docs/plan/sub "$EP/.claude/skills/y"; fi
}
two_links ../.. file
check "root link plus a file link into docs/plan: the target is still protected" prot_reason docs/plan/held.md
check "root link plus a file link into docs/plan: an unlinked plan file stays editable" eg_allowed docs/plan/new.md
two_links ../.. folder
check "root link plus a folder link into docs/plan: new files in it are still protected" prot_reason docs/plan/sub/new.md
check "root link plus a folder link into docs/plan: an unlinked plan file stays editable" eg_allowed docs/plan/new.md
PSEED=${HOOKS_SEED:-$RANDOM$RANDOM}; RANDOM=$PSEED; pbad=0; ups=("" .. ../.. ../../..); kinds=(file folder)
for ((i=0; i<12; i++)); do
  up=${ups[RANDOM%4]}; k=${kinds[RANDOM%2]}; two_links "$up" "$k"
  t=docs/plan/held.md; [ "$k" = file ] || t=docs/plan/sub/n$i.md
  eg_denied "$t" && eg_allowed docs/plan/free.md || { pbad=$((pbad+1)); echo "  case root link '$up', $k link: wrong"; }
done
check "property (seed $PSEED, 12 cases): a link into docs/plan protects its target and only that, with or without a root link" test "$pbad" -eq 0

main_ep=$EP; main_edb=$EDB; outer="$EM/outer"; EP="$outer/.claude/worktrees/w"; EDB="$EP/.git/fsm.db"
for up in ../../../.. ../../../../.. ../../../../../..; do
  link_project; mkdir "$EP/.claude/skills"; ln -s "$up" "$EP/.claude/skills/x"
  check "project inside .claude/worktrees, .claude link $up: code is denied as a link above the project" eval 'why newroot.txt "leads to the project root or above" && why src/a.rs "leads to the project root or above"'
  check "project inside .claude/worktrees, .claude link $up: docs/plan stays editable" eg_allowed docs/plan/new.md
done
link_project
check "project inside .claude/worktrees with no link: code and docs/plan are editable" eval 'eg_allowed src/a.rs && eg_allowed docs/plan/new.md'
rm -rf "$outer"; EP=$main_ep; EDB=$main_edb

items_engine_project; git init -q -b zzz "$EM/otherrepo"; git -C "$EM/otherrepo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
check "GIT_DIR in the session does not move the plan gate to another branch" eval 'GIT_DIR="$EM/otherrepo/.git" eg_allowed src/a.rs'
engine_project
check "GIT_DIR in the session does not change the progress sidecar key" eval 'printf "{}" | GIT_DIR="$EM/otherrepo/.git" CLAUDE_PROJECT_DIR="$EP" bash "$H/progress-check.sh" >/dev/null; head -1 "$EP/docs/plan/.progress-seen" | grep -qxF "# $(git -C "$EP" rev-parse --abbrev-ref HEAD 2>/dev/null | head -1)"'

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
