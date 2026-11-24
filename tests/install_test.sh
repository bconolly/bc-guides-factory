#!/usr/bin/env bash
# Tests for install.sh. Run: bash tests/install_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
check() { if eval "$2"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
new() { mktemp -d; }

# 1. Empty dir: copies template, defaults to Rust, writes answers into CLAUDE.md
d=$(new)
printf 'My App\nA test app\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "copies agents" "[ -f $d/.claude/agents/developer.md ]"
check "copies security skill" "[ -f $d/.claude/skills/security-audit/SKILL.md ]"
check "copies STRIDE and security questions" "grep -q '^## Authentication' $d/docs/plan/security.md && grep -q '^## Authorisation' $d/docs/plan/security.md && grep -q '^## Roles' $d/docs/plan/security.md"
check "copies plan gate hook and settings" "[ -f $d/.claude/hooks/plan-gate.sh ] && [ -f $d/.claude/settings.json ]"
check "copies plan template" "[ -f $d/docs/plan/plan.md ]"
check "copies evals" "[ -f $d/docs/evals.md ]"
check "copies rust toolchain on empty dir" "[ -f $d/rust-toolchain.toml ]"
check "writes project name" "grep -q 'Name: My App' $d/CLAUDE.md"
check "writes purpose" "grep -q 'Purpose: A test app' $d/CLAUDE.md"
check "default stack is Rust" "grep -q 'Stack: Rust' $d/CLAUDE.md"

# 2. Node project: detects Node, skips Rust-only files
d=$(new); echo '{"name":"x"}' > "$d/package.json"
printf 'Web\nSite\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "detects Node" "grep -q 'Stack: Node' $d/CLAUDE.md"
check "skips rust-toolchain for Node" "[ ! -f $d/rust-toolchain.toml ]"
check "skips ci.yml for Node" "[ ! -f $d/.github/workflows/ci.yml ]"
check "still copies agents for Node" "[ -f $d/.claude/agents/code-reviewer.md ]"

# 3. Never overwrites: existing CLAUDE.md is kept, template saved beside it
d=$(new); echo "mine" > "$d/CLAUDE.md"
printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "keeps existing CLAUDE.md" "[ \"\$(cat $d/CLAUDE.md)\" = mine ]"
check "saves template as CLAUDE.harness.md" "[ -f $d/CLAUDE.harness.md ]"

# 4. Existing agent file is not overwritten
d=$(new); mkdir -p "$d/.claude/agents"; echo "custom" > "$d/.claude/agents/developer.md"
printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "keeps existing agent file" "[ \"\$(cat $d/.claude/agents/developer.md)\" = custom ]"

# 5. Git repo: tells the user to commit the new files first; no git, no note
d=$(new); git init -q "$d"
out=$(printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" 2>&1)
check "tells a git user to commit first" "printf '%s' \"\$out\" | grep -q 'Commit the new harness files'"
d=$(new)
out=$(printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" 2>&1)
check "no commit note without git" "! printf '%s' \"\$out\" | grep -q 'Commit the new harness files'"

# A .git file (worktree or submodule) counts as a git repo
d=$(new); echo "gitdir: /elsewhere" > "$d/.git"
out=$(printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" 2>&1)
check "treats a .git file as a git repo" "printf '%s' \"\$out\" | grep -q 'Commit the new harness files'"

# 6. Second run in a set-up project: no questions, answers kept, nothing overwritten
d=$(new)
printf 'First\nBuys things\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
echo "my own note" >> "$d/CLAUDE.md"
out=$(printf 'Second\nOther\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" 2>&1)
check "second run does not ask the questions" "! printf '%s' \"\$out\" | grep -q 'A few questions'"
check "second run says setup was found" "printf '%s' \"\$out\" | grep -q 'Already set up'"
check "second run keeps the first answers" "grep -q 'Name: First' $d/CLAUDE.md && ! grep -q 'Name: Second' $d/CLAUDE.md"
check "second run leaves one Project section" "[ \"\$(grep -c '^## Project\$' $d/CLAUDE.md)\" = 1 ]"
check "second run keeps the user's own edits" "grep -q 'my own note' $d/CLAUDE.md"
check "second run does not write CLAUDE.harness.md" "[ ! -f $d/CLAUDE.harness.md ]"
check "second run with no input does not hang or fail" "bash $ROOT/install.sh $d </dev/null >/dev/null 2>&1"

# A Project section added by hand also counts as set up
d=$(new); printf '# Mine\n\n## Project\n- Name: Hand\n' > "$d/CLAUDE.md"
out=$(bash "$ROOT/install.sh" "$d" </dev/null 2>&1)
check "a hand-written Project section counts as set up" "printf '%s' \"\$out\" | grep -q 'Already set up' && [ ! -f $d/CLAUDE.harness.md ]"

# --reconfigure asks again and replaces only the Project section
d=$(new)
printf 'First\nBuys things\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
printf '\n## Later section\nkeep me\n' >> "$d/CLAUDE.md"
printf 'Third\nNew purpose\n\n\n\n\n' | bash "$ROOT/install.sh" --reconfigure "$d" >/dev/null 2>&1
check "--reconfigure replaces the answers" "grep -q 'Name: Third' $d/CLAUDE.md && ! grep -q 'Name: First' $d/CLAUDE.md"
check "--reconfigure leaves one Project section" "[ \"\$(grep -c '^## Project\$' $d/CLAUDE.md)\" = 1 ]"
check "--reconfigure keeps the sections around it" "grep -q 'keep me' $d/CLAUDE.md && grep -q '^## Always' $d/CLAUDE.md"
printf 'Fourth\nX\n\n\n\n\n' | (cd "$d" && bash "$ROOT/install.sh" --reconfigure) >/dev/null 2>&1
check "--reconfigure works with the default folder" "grep -q 'Name: Fourth' $d/CLAUDE.md"

# 7. Missing target dir is rejected
check "rejects missing dir" "! bash $ROOT/install.sh /nonexistent/xyz </dev/null >/dev/null 2>&1"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
