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
check "deny list protects every item's plan and marker from Edit" jqt '(["Edit(docs/plan/items/*/plan.md)","Edit(docs/plan/items/*/APPROVED)"] - .permissions.deny) | length == 0'
check "sandbox denyWrite names nothing under docs/plan/items (a missing path there would be created as a folder)" jqt '[.sandbox.filesystem.denyWrite[] | select(contains("docs/plan/items"))] | length == 0'
check "README says the item denies cover Claude's edit tools, not a shell command" grep -q 'not a shell command' "$ROOT/capabilities/autonomous/README.md"
check "deny list blocks forced add and hook-skipping commits" jqt '(["Bash(git add -f:*)","Bash(git add --force:*)","Bash(git commit --no-verify:*)","Bash(git commit -n:*)"] - .permissions.deny) | length == 0'
check "deny list blocks WebFetch, WebSearch and every MCP tool (they run outside the sandbox)" jqt '(["WebFetch","WebSearch","mcp__*"] - .permissions.deny) | length == 0'
check "deny list protects the rust toolchain files from Edit" jqt '(["Edit(rust-toolchain.toml)","Edit(rust-toolchain)"] - .permissions.deny) | length == 0'
MERGE=.claude/skills/close-feature/merge-main.sh
merge_script_denied() { [ -f "$ROOT/template/$MERGE" ] && jq -e --arg r "Bash(bash $MERGE*)" '.permissions.deny | index($r) != null' "$S" >/dev/null; }
check "deny list blocks the merge script that brings main into a branch, and the script is at that path" merge_script_denied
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

rule_matches() {
  local p=${1#Bash(} cmd=$2 head
  p=${p%)}
  case "$p" in *':*') p="${p%:\*} *" ;; esac
  head=${p% \*}
  if [ "$head" != "$p" ] && [ "${head//\*/}" = "$head" ] && [ "$cmd" = "$head" ]; then return 0; fi
  p=${p//\\/\\\\}; p=${p//\?/\\?}; p=${p//\[/\\[}
  [[ $cmd == $p ]]
}
DENIES=(); while IFS= read -r line; do DENIES+=("$line"); done < <(template_bash_denies)
denied() { local r; for r in "${DENIES[@]}"; do rule_matches "$r" "$1" && return 0; done; return 1; }
each_denied() { local c bad=0; for c in "$@"; do denied "$c" || { echo "allowed: $c" >&2; bad=1; }; done; return "$bad"; }
each_allowed() { local c bad=0; for c in "$@"; do denied "$c" && { echo "denied: $c" >&2; bad=1; }; done; return "$bad"; }
model_follows_docs() {
  rule_matches 'Bash(ls *)' 'ls' && rule_matches 'Bash(ls *)' 'ls -la' && ! rule_matches 'Bash(ls *)' 'lsof' &&
  rule_matches 'Bash(ls*)' 'lsof' && rule_matches 'Bash(ls:*)' 'ls' &&
  rule_matches 'Bash(* --help *)' 'npm --help x' && ! rule_matches 'Bash(* --help *)' 'npm --help'
}
check "model of the native matcher (not the matcher itself) follows the quoted docs" model_follows_docs
check "modelled matcher denies forced push clusters and prune pushes" each_denied \
  'git push -uf' 'git push -uf origin main' 'git push -fu origin main' 'git push origin main -uf' 'git push origin -fu main' \
  'git push --prune' 'git push --prune origin' 'git push origin --prune'
check "modelled matcher denies forced clean in any short cluster or order" each_denied \
  'git clean -dxf' 'git clean -d -f' 'git clean -n -f' 'git clean -fdx' 'git clean --force'
check "modelled matcher denies forced branch delete and forced branch move" each_denied \
  'git branch -D x' 'git branch -q -D x' 'git branch x -D' 'git branch -df x' 'git branch -fd x' 'git branch -d -f x' \
  'git branch --force x main' 'git branch --delete --force x' 'git branch -d --force x'
check "modelled matcher denies forced checkout and discarding switch" each_denied \
  'git checkout -f' 'git checkout -f main' 'git checkout --force main' 'git checkout .' 'git checkout . -q' \
  'git switch -f main' 'git switch --force main' 'git switch --discard-changes main'
check "modelled matcher leaves everyday git commands allowed" each_allowed \
  'git push' 'git push origin main' 'git push -u origin feature' 'git push origin fix-f' 'git push -u origin my--prune' \
  'git clean -n' 'git branch' 'git branch x' 'git branch -d x' 'git checkout main' 'git checkout -b topic' \
  'git checkout .github' 'git switch main' 'git switch -c topic'

random_name() {
  local first=(a f d u z 9) rest=(a f d u z 9 - - _ . / +) i len=$((RANDOM % 10))
  NAME=${first[RANDOM % ${#first[@]}]}
  for ((i = 0; i < len; i++)); do NAME+=${rest[RANDOM % ${#rest[@]}]}; done
}
PUSH_FLAGS=(--force -f --force-with-lease --force-with-lease=main --mirror --delete -d -uf -fu --prune)
push_property() {
  local i flag up
  for i in $(seq 1 60); do
    random_name
    each_allowed "git push" "git push origin $NAME" "git push -u origin $NAME" || return 1
    up=''; [ $((RANDOM % 2)) -eq 0 ] || up='-u '
    for flag in "${PUSH_FLAGS[@]}"; do
      each_denied "git push $flag ${up}origin $NAME" "git push ${up}$flag origin $NAME" \
        "git push ${up}origin $flag $NAME" "git push ${up}origin $NAME $flag" || return 1
    done
  done
}
SEED=${PROP_SEED:-$RANDOM}; RANDOM=$SEED; echo "property seed: $SEED (PROP_SEED=<n> replays it)"
check "property: 60 generated branch names, plain pushes stay allowed and each listed push flag is denied at any position" push_property

# run.sh wiring
LIB="$ROOT/capabilities/_lib/claude-run.sh"
check "run.sh passes an effective settings copy to claude_argv, which uses --settings" bash -c "grep -q 'claude_argv .* \"\\\$EFFECTIVE\"' '$RUN' && grep -q -- '--settings \"\\\$settings\"' '$LIB'"
check "claude-run.sh limits settings to the project and loads no MCP servers" bash -c "grep -q -- '--setting-sources project' '$LIB' && grep -q -- '--strict-mcp-config' '$LIB'"
check "run.sh refuses unless the settings file keeps the sandbox fail-closed" bash -c "grep -q 'failIfUnavailable' '$RUN' && grep -q 'allowUnsandboxedCommands' '$RUN'"
check "run.sh still never uses a bypass flag" bash -c "! grep -qE 'dangerously-skip|bypassPermissions|--allow-dangerously' '$RUN'"
check "README documents the allowlist, the project test commands and what is unproven" bash -c "grep -qi 'allowlist' '$ROOT/capabilities/autonomous/README.md' && grep -qi 'denyWrite' '$ROOT/capabilities/autonomous/README.md' && grep -qi 'unproven' '$ROOT/capabilities/autonomous/README.md'"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
