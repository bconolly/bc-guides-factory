#!/usr/bin/env bash
# Static tests for capabilities/autonomous/settings.unattended.json and its use by run.sh (task U2).
# Run: bash tests/autonomous_settings_test.sh. Needs jq. Nothing here runs claude.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
S="$ROOT/capabilities/autonomous/settings.unattended.json"
RUN="$ROOT/capabilities/autonomous/run.sh"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
jqt() { jq -e "$1" "$S" >/dev/null 2>&1; }

check "settings file exists and is valid JSON" jqt '.'
check "sandbox is on and fails closed when unavailable" jqt '.sandbox.enabled == true and .sandbox.failIfUnavailable == true'
check "unsandboxed retries are off" jqt '.sandbox.allowUnsandboxedCommands == false'
check "network allowlist is empty" jqt '(.sandbox.network.allowedDomains // []) | length == 0'
check "sandbox denies writes to .git config, commondir, hooks, info, modules, .gitattributes, harness files, toolchain files and the approval marker" jqt '[".git/config",".git/hooks",".git/info",".git/modules",".gitattributes",".claude","CLAUDE.md",".mcp.json","docs/plan/APPROVED","rust-toolchain.toml","rust-toolchain",".git/commondir",".git/config.worktree",".git/objects/info"] - (.sandbox.filesystem.denyWrite // []) | length == 0'
check "sandbox does not deny all of .git (git add and commit must still write the index and objects)" jqt '(.sandbox.filesystem.denyWrite | index(".git")) == null'
check "Edit and Write are allowed only inside the project (./**)" jqt '(.permissions.allow | index("Edit(./**)")) != null'
check "no bare Bash allow and no Bash(*) allow" jqt '[.permissions.allow[] | select(. == "Bash" or . == "Bash(*)" or . == "Bash(:*)" or startswith("Bash(*"))] | length == 0'
check "Bash allowlist holds git read and commit commands" jqt '(["Bash(git status:*)","Bash(git diff:*)","Bash(git log:*)","Bash(git add:*)","Bash(git commit:*)"] - .permissions.allow) | length == 0'
check "Bash allowlist holds the project test and lint commands" jqt '(["Bash(cargo test:*)","Bash(cargo fmt:*)","Bash(cargo clippy:*)","Bash(cargo nextest:*)","Bash(npm test:*)"] - .permissions.allow) | length == 0'
check "nothing allowed starts a shell, network tool or interpreter" jqt '[.permissions.allow[] | select(test("Bash\\((bash|sh|zsh|curl|wget|ssh|scp|nc|python|python3|node|perl|ruby|env|xargs|eval|sudo)[ :)]"))] | length == 0'
check "nothing allowed can push, merge, approve or change git config" jqt '[.permissions.allow[] | select(test("git (push|merge|rebase|reset|config|remote|clean|checkout|switch|branch|tag|stash|cherry-pick|revert|commit-tree|update-ref|worktree)|gh |Bash\\(gh"))] | length == 0'
check "deny list blocks push, merge, gh, claude, git config and detaching tools" jqt '(["Bash(git push:*)","Bash(git merge:*)","Bash(git config:*)","Bash(gh:*)","Bash(claude:*)","Bash(setsid:*)","Bash(nohup:*)","Bash(disown:*)","Bash(curl:*)","Bash(wget:*)","Bash(sudo:*)"] - .permissions.deny) | length == 0'
check "deny list covers git -c and git --git-dir style bypasses" jqt '(["Bash(git -c:*)","Bash(git --git-dir:*)","Bash(git --work-tree:*)"] - .permissions.deny) | length == 0'
check "deny list protects the plan marker, learnings and .git from Edit" jqt '(["Edit(docs/plan/APPROVED)","Edit(.git/**)","Edit(.gitattributes)","Edit(.claude/**)","Edit(CLAUDE.md)","Edit(.mcp.json)"] - .permissions.deny) | length == 0'
check "deny list blocks forced add and hook-skipping commits" jqt '(["Bash(git add -f:*)","Bash(git add --force:*)","Bash(git commit --no-verify:*)","Bash(git commit -n:*)"] - .permissions.deny) | length == 0'
check "deny list blocks WebFetch, WebSearch and every MCP tool (they run outside the sandbox)" jqt '(["WebFetch","WebSearch","mcp__*"] - .permissions.deny) | length == 0'
check "deny list protects the rust toolchain files from Edit" jqt '(["Edit(rust-toolchain.toml)","Edit(rust-toolchain)"] - .permissions.deny) | length == 0'
check "no bypass or auto permission mode in the settings" bash -c "! grep -qiE 'bypassPermissions|\"defaultMode\"|dangerously' '$S'"

T="$ROOT/template/.claude/settings.json"
bash_deny_missing() {
  jq -n -r --slurpfile t "$1" --slurpfile u "$2" '([$t[0].permissions.deny[] | select(startswith("Bash("))]) - ($u[0].permissions.deny // []) | .[]'
}
template_bash_denies() { jq -r '.permissions.deny[] | select(startswith("Bash("))' "$T"; }
has_deny() { template_bash_denies | grep -qxF -- "$1"; }
all_denied() { local e; for e in "$@"; do has_deny "$e" || { echo "missing $e" >&2; return 1; }; done; }

check "every template Bash deny is in the unattended deny list" test -z "$(bash_deny_missing "$T" "$S")"
check "template denies the throw-away-work commands" all_denied 'Bash(git reset --hard *)' 'Bash(git checkout -- *)' 'Bash(git restore *)' 'Bash(git clean -f*)' 'Bash(git stash drop *)' 'Bash(git stash clear *)' 'Bash(git branch -D *)'
check "template denies merging" all_denied 'Bash(git merge *)' 'Bash(gh pr merge *)'
check "template denies history-rewriting pushes in long, short, reordered and plus-refspec forms" all_denied 'Bash(git push --force *)' 'Bash(git push -f *)' 'Bash(git push --force-with-lease*)' 'Bash(git push --mirror *)' 'Bash(git push --delete *)' 'Bash(git push * --force*)' 'Bash(git push * -f)' 'Bash(git push * -f *)' 'Bash(git push * --mirror*)' 'Bash(git push * --delete*)' 'Bash(git push * +*)'
check "template denies publishing and deploying" all_denied 'Bash(npm publish *)' 'Bash(cargo publish *)' 'Bash(gh release create *)' 'Bash(wrangler deploy *)' 'Bash(wrangler publish *)'
check "template denies deleting data" all_denied 'Bash(wrangler d1 delete *)' 'Bash(wrangler kv namespace delete *)' 'Bash(wrangler r2 bucket delete *)' 'Bash(gh repo delete *)'
check "template leaves a plain git push allowed" bash -c "! jq -e '.permissions.deny | index(\"Bash(git push)\") // index(\"Bash(git push *)\") // index(\"Bash(git push:*)\")' '$T' >/dev/null"
check "every template Bash deny is a closed Bash(...) rule with no command: prefix" bash -c "[ -z \"\$(jq -r '.permissions.deny[] | select(startswith(\"Bash(\")) | select((endswith(\")\") and (startswith(\"Bash(command:\") | not)) | not)' '$T')\" ]"
check "bash-sandbox.md says the deny rules are prefix matches that can be dodged and the sandbox is the real fence" bash -c "grep -q 'prefix matches' '$ROOT/template/docs/bash-sandbox.md' && grep -q 'can be dodged' '$ROOT/template/docs/bash-sandbox.md' && grep -q 'real fence' '$ROOT/template/docs/bash-sandbox.md'"

drift_property() {
  local i n=0 dir pick
  dir=$(mktemp -d) || return 1
  for i in $(seq 1 60); do
    pick=$(template_bash_denies | awk -v s="$RANDOM$i" 'BEGIN { srand(s) } rand() < 0.5')
    jq -n --argjson d "$(printf '%s\n' "$pick" | jq -R . | jq -s .)" '{permissions: {deny: $d}}' > "$dir/t.json"
    jq -n --argjson d "$(printf '%s\n' "$pick" | jq -R . | jq -s .)" '{permissions: {deny: ($d + ["Edit(x)"])}}' > "$dir/u.json"
    [ -z "$(bash_deny_missing "$dir/t.json" "$dir/u.json")" ] || { rm -rf "$dir"; return 1; }
    [ -n "$pick" ] || continue
    n=$((n+1))
    jq '.permissions.deny |= .[1:]' "$dir/u.json" > "$dir/v.json"
    [ -n "$(bash_deny_missing "$dir/t.json" "$dir/v.json")" ] || { rm -rf "$dir"; return 1; }
  done
  rm -rf "$dir"; [ "$n" -gt 0 ]
}
check "property: for 60 random subsets of the template Bash denies, a list holding them has none missing and a list short of one reports it" drift_property

# run.sh wiring
LIB="$ROOT/capabilities/_lib/claude-run.sh"
check "run.sh passes an effective settings copy to claude_argv, which uses --settings" bash -c "grep -q 'claude_argv .* \"\\\$EFFECTIVE\"' '$RUN' && grep -q -- '--settings \"\\\$settings\"' '$LIB'"
check "claude-run.sh limits settings to the project and loads no MCP servers" bash -c "grep -q -- '--setting-sources project' '$LIB' && grep -q -- '--strict-mcp-config' '$LIB'"
check "run.sh refuses unless the settings file keeps the sandbox fail-closed" bash -c "grep -q 'failIfUnavailable' '$RUN' && grep -q 'allowUnsandboxedCommands' '$RUN'"
check "run.sh still never uses a bypass flag" bash -c "! grep -qE 'dangerously-skip|bypassPermissions|--allow-dangerously' '$RUN'"
check "README documents the allowlist, the project test commands and what is unproven" bash -c "grep -qi 'allowlist' '$ROOT/capabilities/autonomous/README.md' && grep -qi 'denyWrite' '$ROOT/capabilities/autonomous/README.md' && grep -qi 'unproven' '$ROOT/capabilities/autonomous/README.md'"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
