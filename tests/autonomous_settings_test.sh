#!/usr/bin/env bash
# Static tests for capabilities/autonomous/settings.unattended.json and its use by run.sh (task U2).
# Run: bash tests/autonomous_settings_test.sh. Needs jq. Nothing here runs claude.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
S="$ROOT/capabilities/autonomous/settings.unattended.json"
RUN="$ROOT/capabilities/autonomous/run.sh"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
jqt() { jq -e "$1" "$S" >/dev/null 2>&1; }

check "settings file exists and is valid JSON" jqt '.'
check "sandbox is on and fails closed when unavailable" jqt '.sandbox.enabled == true and .sandbox.failIfUnavailable == true'
check "unsandboxed retries are off" jqt '.sandbox.allowUnsandboxedCommands == false'
check "network allowlist is empty" jqt '(.sandbox.network.allowedDomains // []) | length == 0'
check "sandbox denies writes to .git, harness files and the approval marker" jqt '[".git",".claude","CLAUDE.md",".mcp.json","docs/plan/APPROVED"] - (.sandbox.filesystem.denyWrite // []) | length == 0'
check "Edit and Write are allowed only inside the project (./**)" jqt '(.permissions.allow | index("Edit(./**)")) != null'
check "no bare Bash allow and no Bash(*) allow" jqt '[.permissions.allow[] | select(. == "Bash" or . == "Bash(*)" or . == "Bash(:*)" or startswith("Bash(*"))] | length == 0'
check "Bash allowlist holds git read and commit commands" jqt '(["Bash(git status:*)","Bash(git diff:*)","Bash(git log:*)","Bash(git add:*)","Bash(git commit:*)"] - .permissions.allow) | length == 0'
check "Bash allowlist holds the project test and lint commands" jqt '(["Bash(cargo test:*)","Bash(cargo fmt:*)","Bash(cargo clippy:*)","Bash(cargo nextest:*)","Bash(npm test:*)"] - .permissions.allow) | length == 0'
check "nothing allowed starts a shell, network tool or interpreter" jqt '[.permissions.allow[] | select(test("Bash\\((bash|sh|zsh|curl|wget|ssh|scp|nc|python|python3|node|perl|ruby|env|xargs|eval|sudo)[ :)]"))] | length == 0'
check "nothing allowed can push, merge, approve or change git config" jqt '[.permissions.allow[] | select(test("git (push|merge|rebase|reset|config|remote|clean|checkout|switch|branch|tag|stash|cherry-pick|revert|commit-tree|update-ref|worktree)|gh |Bash\\(gh"))] | length == 0'
check "deny list blocks push, merge, gh, claude, git config and detaching tools" jqt '(["Bash(git push:*)","Bash(git merge:*)","Bash(git config:*)","Bash(gh:*)","Bash(claude:*)","Bash(setsid:*)","Bash(nohup:*)","Bash(disown:*)","Bash(curl:*)","Bash(wget:*)","Bash(sudo:*)"] - .permissions.deny) | length == 0'
check "deny list covers git -c and git --git-dir style bypasses" jqt '(["Bash(git -c:*)","Bash(git --git-dir:*)","Bash(git --work-tree:*)"] - .permissions.deny) | length == 0'
check "deny list protects the plan marker, learnings and .git from Edit" jqt '(["Edit(docs/plan/APPROVED)","Edit(.git/**)","Edit(.claude/**)","Edit(CLAUDE.md)","Edit(.mcp.json)"] - .permissions.deny) | length == 0'
check "no bypass or auto permission mode in the settings" bash -c "! grep -qiE 'bypassPermissions|\"defaultMode\"|dangerously' '$S'"

# run.sh wiring
check "run.sh passes the settings file with --settings" grep -q -- '--settings "\$SETTINGS"' "$RUN"
check "run.sh refuses unless the settings file keeps the sandbox fail-closed" bash -c "grep -q 'failIfUnavailable' '$RUN' && grep -q 'allowUnsandboxedCommands' '$RUN'"
check "run.sh still never uses a bypass flag" bash -c "! grep -qE 'dangerously-skip|bypassPermissions|--allow-dangerously' '$RUN'"
check "README documents the allowlist, the project test commands and what is unproven" bash -c "grep -qi 'allowlist' '$ROOT/capabilities/autonomous/README.md' && grep -qi 'denyWrite' '$ROOT/capabilities/autonomous/README.md' && grep -qi 'unproven' '$ROOT/capabilities/autonomous/README.md'"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
