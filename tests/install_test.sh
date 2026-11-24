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
check "copies steward skill" "[ -f $d/.claude/skills/steward/SKILL.md ]"
check "copies STRIDE and security questions" "grep -q '^## Authentication' $d/docs/plan/security.md && grep -q '^## Authorisation' $d/docs/plan/security.md && grep -q '^## Roles' $d/docs/plan/security.md"
check "copies plan gate hook and settings" "[ -f $d/.claude/hooks/plan-gate.sh ] && [ -f $d/.claude/settings.json ]"
check "copies plan template" "[ -f $d/docs/plan/plan.md ]"
check "copies evals" "[ -f $d/docs/evals.md ]"
check "copies deferred findings table" "[ -f $d/docs/plan/deferred.md ]"
check "copies decision page template" "[ -f $d/docs/plan/decisions/decision-page.html ]"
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

# A Project section copied by hand from the installer's output counts as set up
d=$(new)
printf 'First\nBuys things\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
sed -n '/^## Project$/,$p' "$d/CLAUDE.md" > "$d/block.txt"; printf '# Mine\n\n' > "$d/CLAUDE.md"; cat "$d/block.txt" >> "$d/CLAUDE.md"; rm -f "$d/block.txt"
out=$(bash "$ROOT/install.sh" "$d" </dev/null 2>&1)
check "a Project section copied from the installer counts as set up" "printf '%s' \"\$out\" | grep -q 'Already set up' && [ ! -f $d/CLAUDE.harness.md ]"

# A plain Project heading from the user's own CLAUDE.md is not setup: the harness rules still arrive
d=$(new); printf '# Mine\n\n## Project\n- Name: Hand\n' > "$d/CLAUDE.md"
out=$(printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" 2>&1)
check "a plain Project heading is not treated as set up" "! printf '%s' \"\$out\" | grep -q 'Already set up' && [ -f $d/CLAUDE.harness.md ]"

# A Project heading only inside a code fence does not count
d=$(new); printf '# Mine\n\n```\n## Project\n- The commands above override the default\n```\n' > "$d/CLAUDE.md"
out=$(printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" 2>&1)
check "a fenced Project heading is not setup" "! printf '%s' \"\$out\" | grep -q 'Already set up'"

# CRLF CLAUDE.md is seen as set up
d=$(new)
printf 'First\nBuys things\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
sed -i 's/$/\r/' "$d/CLAUDE.md"
out=$(bash "$ROOT/install.sh" "$d" </dev/null 2>&1)
check "a CRLF CLAUDE.md is seen as set up" "printf '%s' \"\$out\" | grep -q 'Already set up' && [ ! -f $d/CLAUDE.harness.md ]"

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

# --reconfigure keeps the user's own lines inside and after the Project section, and ignores fences
d=$(new)
printf 'First\nBuys things\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
printf 'my own note\n### Extra rules\n- never deploy on friday\n\n```\n## Project\nexample\n```\nlast line\n' >> "$d/CLAUDE.md"
printf 'Fifth\nX\n\n\n\n\n' | bash "$ROOT/install.sh" --reconfigure "$d" >/dev/null 2>&1
check "--reconfigure keeps the user's own lines under Project" "grep -q 'my own note' $d/CLAUDE.md && grep -q 'never deploy on friday' $d/CLAUDE.md"
check "--reconfigure leaves a fenced Project heading and the text after it" "grep -q '^example\$' $d/CLAUDE.md && grep -q 'last line' $d/CLAUDE.md"
check "--reconfigure writes the new answers once" "[ \"\$(grep -c 'Name: Fifth' $d/CLAUDE.md)\" = 1 ] && ! grep -q 'Name: First' $d/CLAUDE.md"

# A leftover CLAUDE.harness.md does not stop --reconfigure
d=$(new)
printf 'First\nBuys things\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
echo "old" > "$d/CLAUDE.harness.md"
printf 'Sixth\nX\n\n\n\n\n' | bash "$ROOT/install.sh" --reconfigure "$d" >/dev/null 2>&1
check "a leftover CLAUDE.harness.md does not block --reconfigure" "grep -q 'Name: Sixth' $d/CLAUDE.md"

# Arguments: unknown flags and several folders are rejected, -- ends flags
d=$(new)
check "rejects an unknown flag" "! bash $ROOT/install.sh --reconfig $d </dev/null >/dev/null 2>&1"
check "rejects two folders" "! bash $ROOT/install.sh $d $d </dev/null >/dev/null 2>&1"
check "accepts -- before the folder" "printf 'A\nB\n\n\n\n\n' | bash $ROOT/install.sh -- $d >/dev/null 2>&1"

# Setup is judged on the first Project section only
d=$(new)
printf 'First\nBuys things\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
{ printf '# Mine\n\n## Project\nmy notes\n\n'; cat "$d/CLAUDE.md"; } > "$d/c.tmp" && mv "$d/c.tmp" "$d/CLAUDE.md"
out=$(printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" 2>&1)
check "a user Project heading before the installer's is not setup" "! printf '%s' \"\$out\" | grep -q 'Already set up'"

# CRLF stays CRLF after --reconfigure
d=$(new)
printf 'First\nBuys things\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
sed -i 's/$/\r/' "$d/CLAUDE.md"
printf 'Crlf\nX\n\n\n\n\n' | bash "$ROOT/install.sh" --reconfigure "$d" >/dev/null 2>&1
check "--reconfigure keeps every line CRLF" "grep -q 'Name: Crlf' $d/CLAUDE.md && [ \"\$(grep -vc \$'\\r\$' $d/CLAUDE.md)\" = 0 ]"

# Symbolic links are never written through
d=$(new); echo "# Mine" > "$d/CLAUDE.md"; echo victim > "$d/victim.txt"; ln -s victim.txt "$d/CLAUDE.harness.md"
printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "CLAUDE.harness.md that is a symlink is not written through" "[ \"\$(cat $d/victim.txt)\" = victim ]"
d=$(new); mkdir -p "$d/.claude/agents"; ln -s ../../outside.txt "$d/.claude/agents/developer.md"
printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "a dangling symlink at a template path is kept, not written through" "[ ! -e $d/outside.txt ] && [ -L $d/.claude/agents/developer.md ]"
d=$(new)
printf 'First\nBuys\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
mv "$d/CLAUDE.md" "$d/real.md"; ln -s real.md "$d/CLAUDE.md"
out=$(bash "$ROOT/install.sh" "$d" </dev/null 2>&1)
check "a symlinked CLAUDE.md that is set up is not asked again" "printf '%s' \"\$out\" | grep -q 'Already set up' && [ ! -f $d/CLAUDE.harness.md ]"
out=$(printf 'Z\nZ\n\n\n\n\n' | bash "$ROOT/install.sh" --reconfigure "$d" 2>&1); rc=$?
check "--reconfigure refuses a symlinked CLAUDE.md, and says why" "[ $rc -ne 0 ] && printf '%s' \"\$out\" | grep -q 'symbolic link' && grep -q 'Name: First' $d/real.md && [ -L $d/CLAUDE.md ]"

# --- Commit at install (BC, 24/11/2026): on yes, only the files the installer wrote ---
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
repo() { local r; r=$(new); git init -q "$r"; git -C "$r" config commit.gpgsign false; echo base > "$r/base.txt"; git -C "$r" add -A; git -C "$r" commit -qm base; printf '%s' "$r"; }
ANS='A\nB\n\n\n\n\n'

d=$(repo); echo "mine" > "$d/notes.txt"; echo "edit" >> "$d/base.txt"
BASE=$(git -C "$d" rev-parse HEAD)
printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "commits the installed files on Enter (yes)" "git -C $d ls-files | grep -q '^.claude/settings.json$' && git -C $d ls-files | grep -q '^CLAUDE.md$'"
check "does not commit the user's untracked file" "! git -C $d ls-files | grep -q '^notes.txt$' && git -C $d status --porcelain | grep -q '^?? notes.txt'"
check "does not commit the user's edit to a tracked file" "git -C $d status --porcelain | grep -q '^ M base.txt'"
check "leaves nothing of the installer uncommitted" "! git -C $d status --porcelain | grep -v 'notes.txt\\|base.txt' | grep -q ."
check "every installer commit fits the size limit" "bash $ROOT/template/.github/scripts/check-commit-size.sh $BASE HEAD >/dev/null 2>&1 || (cd $d && bash $ROOT/template/.github/scripts/check-commit-size.sh $BASE HEAD >/dev/null 2>&1)"
check "the commit message says what it is" "git -C $d log --format=%s $BASE..HEAD | grep -q 'BC Guides harness'"
check "the installer makes four commits, part N of 4" "[ \"\$(git -C $d log --format=%s $BASE..HEAD | grep -c 'part [1-4] of 4)')\" = 4 ]"
check "part 1 is the agents and .github, part 2 the skills" "git -C $d show --name-only --format= HEAD~3 | grep -q '^.claude/agents/' && ! git -C $d show --name-only --format= HEAD~3 | grep -q '^.claude/skills/' && git -C $d show --name-only --format= HEAD~3 | grep -q '^.github/' && git -C $d show --name-only --format= HEAD~2 | grep -q '^.claude/skills/steward/' && git -C $d show --name-only --format= HEAD~1 | grep -q '^.claude/hooks/'"

# The template grows (BC, 24/11/2026): the installer adds commits instead of breaking the CI size check
G2=$(new); cp "$ROOT/install.sh" "$G2/"; cp -R "$ROOT/template" "$G2/template"
for i in $(seq 1 300); do echo "line $i"; done > "$G2/template/.claude/skills/steward/big-a.md"
for i in $(seq 1 350); do echo "line $i"; done > "$G2/template/docs/big-b.md"
for i in $(seq 1 900); do echo "line $i"; done > "$G2/template/.claude/skills/security-audit/big-c.md"
for i in $(seq 1 450); do echo "line $i"; done > "$G2/template/Cargo.lock"
head -c 3000 /dev/zero > "$G2/template/docs/blob.bin"
d=$(repo); BASE=$(git -C "$d" rev-parse HEAD)
out=$(printf "${ANS}\n" | bash "$G2/install.sh" "$d" 2>&1)
check "a grown template: every commit still fits the limit" "(cd $d && bash $ROOT/template/.github/scripts/check-commit-size.sh $BASE HEAD)"
check "a grown template: more than four commits, numbered part N of M" "n=\$(git -C $d rev-list --count $BASE..HEAD); [ \$n -gt 4 ] && git -C $d log --format=%s -1 | grep -q \"part \$n of \$n)\""
check "a grown template: every file is committed, nothing left over" "[ -z \"\$(git -C $d status --porcelain)\" ] && printf '%s' \"\$out\" | grep -q '^Committed'"
check "a grown template: security-audit, a lock file and a binary add no warning" "git -C $d ls-files | grep -q 'security-audit/big-c.md' && git -C $d ls-files | grep -q '^Cargo.lock$' && ! printf '%s' \"\$out\" | grep -q 'warning:'"
for i in $(seq 1 450); do echo "line $i"; done > "$G2/template/docs/huge.md"
d=$(repo); out=$(printf "${ANS}\n" | bash "$G2/install.sh" "$d" 2>&1)
check "a single file over the limit is warned about by name" "printf '%s' \"\$out\" | grep -q 'warning: docs/huge.md is 450 lines'"

d=$(repo); printf "${ANS}n\n" | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "answer n does not commit" "[ \"\$(git -C $d rev-list --count HEAD)\" = 1 ]"
d=$(repo); printf "${ANS}" | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "no answer (end of input) does not commit" "[ \"\$(git -C $d rev-list --count HEAD)\" = 1 ]"
d=$(repo); printf "${ANS}\n" | bash "$ROOT/install.sh" --no-commit "$d" >/dev/null 2>&1
check "--no-commit does not commit and does not ask" "[ \"\$(git -C $d rev-list --count HEAD)\" = 1 ]"
d=$(repo); printf "${ANS}" | bash "$ROOT/install.sh" --commit "$d" >/dev/null 2>&1
check "--commit commits without asking" "git -C $d ls-files | grep -q '^.claude/settings.json$'"

d=$(repo); echo staged > "$d/staged.txt"; git -C "$d" add staged.txt
out=$(printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" 2>&1)
check "staged changes: no commit, staged file untouched" "[ \"\$(git -C $d rev-list --count HEAD)\" = 1 ] && git -C $d diff --cached --name-only | grep -q '^staged.txt$' && printf '%s' \"\$out\" | grep -q 'staged'"

d=$(repo)
printf 'A\nuses ghp_abcdefghijklmnopqrstuvwxyz0123456789AB\n\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "an answer that looks like a token stops the commit" "[ \"\$(git -C $d rev-list --count HEAD)\" = 1 ]"

d=$(repo); echo ".claude/" > "$d/.gitignore"; git -C "$d" add .gitignore; git -C "$d" commit -qm ignore
printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "files the user ignores are skipped, the rest still committed" "! git -C $d ls-files | grep -q '^.claude/' && git -C $d ls-files | grep -q '^CLAUDE.md$'"

d=$(repo); out=$(env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL HOME=/nonexistent GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null bash -c "printf '${ANS}\n' | bash $ROOT/install.sh $d" 2>&1)
check "a failed commit leaves nothing staged and says so" "[ -z \"\$(git -C $d diff --cached --name-only)\" ] && printf '%s' \"\$out\" | grep -qi 'could not commit'"

# A hook that refuses the commit: reported plainly, nothing staged, never bypassed
d=$(repo); printf '#!/bin/sh\necho refused >&2\nexit 1\n' > "$d/.git/hooks/pre-commit"; chmod +x "$d/.git/hooks/pre-commit"
out=$(printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" 2>&1)
check "a refusing pre-commit hook: no commit, nothing staged, says so" "[ \"\$(git -C $d rev-list --count HEAD)\" = 1 ] && [ -z \"\$(git -C $d diff --cached --name-only)\" ] && printf '%s' \"\$out\" | grep -qi 'could not commit' && ! printf '%s' \"\$out\" | grep -q '^Committed'"
check "the installed files stay in the folder after a refused commit" "[ -f $d/.claude/settings.json ] && [ -f $d/CLAUDE.md ]"

# A hook that undoes the commit afterwards (like a governance hook): detected, not reported as success
d=$(repo); printf '#!/bin/sh\ngit reset -q --soft HEAD~1\n' > "$d/.git/hooks/post-commit"; chmod +x "$d/.git/hooks/post-commit"
out=$(printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" 2>&1)
check "a commit undone by a hook is detected and not called a success" "printf '%s' \"\$out\" | grep -q 'no longer there' && ! printf '%s' \"\$out\" | grep -q '^Committed' && [ -f $d/.claude/settings.json ]"

check "the undone commit leaves nothing staged" "[ -z \"\$(git -C $d diff --cached --name-only)\" ]"

# A hook that refuses only part 3 (hooks): parts 1 and 2 stay committed and the message says so
d=$(repo); printf '#!/bin/sh\nif git diff --cached --name-only | grep -q "^.claude/hooks/"; then echo "no hooks please" >&2; exit 1; fi\n' > "$d/.git/hooks/pre-commit"; chmod +x "$d/.git/hooks/pre-commit"
out=$(printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" 2>&1)
check "a refusal on part 3 says parts 1 and 2 are committed and shows git's reason" "printf '%s' \"\$out\" | grep -q '2 of 4 commits' && printf '%s' \"\$out\" | grep -q 'no hooks please' && git -C $d ls-files | grep -q '^.claude/agents/' && git -C $d ls-files | grep -q '^.claude/skills/steward/' && [ -z \"\$(git -C $d diff --cached --name-only)\" ]"

# A hook that adds the user's other files to the commit is reported
d=$(repo); echo mine > "$d/mine.txt"; printf '#!/bin/sh\ngit add mine.txt\n' > "$d/.git/hooks/pre-commit"; chmod +x "$d/.git/hooks/pre-commit"
out=$(printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" 2>&1)
check "a hook that adds other files is reported, not called success" "printf '%s' \"\$out\" | grep -q 'A hook changed which files' && ! printf '%s' \"\$out\" | grep -q '^Committed'"

# Secret patterns for this project's own key types
d=$(repo); printf 'A\nkey sk-ant-api03-abcdefghijklmnopqrstuvwxyz0123\n\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "an Anthropic style key stops the commit" "[ \"\$(git -C $d rev-list --count HEAD)\" = 1 ]"
d=$(repo); printf 'A\nkey github_pat_abcdefghijklmnopqrstuvwxyz01\n\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "a fine-grained GitHub token stops the commit" "[ \"\$(git -C $d rev-list --count HEAD)\" = 1 ]"

# A new repo with no commits yet
d=$(new); git init -q "$d"; git -C "$d" config commit.gpgsign false
printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
out=$(printf "${ANS}\n" | bash "$ROOT/install.sh" --commit "$(d2=$(new); git init -q "$d2"; git -C "$d2" config commit.gpgsign false; printf '%s' "$d2")" 2>&1)
check "a repo with no commits yet gets the commits" "git -C $d ls-files | grep -q '^.claude/settings.json$'"
check "a fresh repo says Committed and no false hook warning" "printf '%s' \"\$out\" | grep -q '^Committed' && ! printf '%s' \"\$out\" | grep -q 'A hook changed'"

# A target below the top of the repo: no false warning, user's files untouched, glob hooks still run
r=$(repo); mkdir -p "$r/pkg/app"; echo mine > "$r/mine.txt"
out=$(printf "${ANS}\n" | bash "$ROOT/install.sh" --commit "$r/pkg/app" 2>&1)
check "a subfolder target commits cleanly with no false hook warning" "printf '%s' \"\$out\" | grep -q '^Committed' && ! printf '%s' \"\$out\" | grep -q 'A hook changed' && git -C $r ls-files | grep -q '^pkg/app/.claude/settings.json$' && ! git -C $r ls-files | grep -q '^mine.txt$'"

# Hooks must see the same environment as always: a glob pathspec in a hook still matches
d=$(repo); printf '#!/bin/sh\nif [ -n "$(git diff --cached --name-only -- "*.sh")" ]; then echo "shell scripts need review" >&2; exit 1; fi\n' > "$d/.git/hooks/pre-commit"; chmod +x "$d/.git/hooks/pre-commit"
out=$(printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" 2>&1)
check "a hook that uses a glob pathspec still refuses the commit" "printf '%s' \"\$out\" | grep -q 'shell scripts need review' && ! git -C $d ls-files | grep -q 'plan-gate.sh'"

# Ordinary words with sk- in them do not look like keys
d=$(repo); printf 'A\na risk-based-prioritisation-tool for teams\n\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "a word like risk-based-... is not taken for a key" "git -C $d ls-files | grep -q '^CLAUDE.md$'"

# A path the user deleted from a tracked file and has not committed is not rewritten or committed
d=$(repo); mkdir -p "$d/docs"; echo old > "$d/docs/evals.md"; git -C "$d" add -A; git -C "$d" commit -qm docs; rm "$d/docs/evals.md"
printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "an already tracked path is left out of the commit" "[ \"\$(git -C $d show HEAD:docs/evals.md)\" = old ] && git -C $d log --format=%s -n 3 | grep -q 'BC Guides harness'"

# A symlink that stands in for a parent folder is never written through
d=$(new); out_dir=$(new); ln -s "$out_dir" "$d/docs"
printf "${ANS}\n" | bash "$ROOT/install.sh" --no-commit "$d" >/dev/null 2>&1
check "a symlinked parent folder is skipped, nothing lands outside" "[ -z \"\$(ls -A $out_dir)\" ] && [ -f $d/.claude/settings.json ]"

# --no-commit wins over --commit
d=$(repo); printf "${ANS}\n" | bash "$ROOT/install.sh" --commit --no-commit "$d" >/dev/null 2>&1
check "--no-commit wins when both flags are given" "[ \"\$(git -C $d rev-list --count HEAD)\" = 1 ]"

d=$(new); printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "outside git nothing is committed and nothing breaks" "[ -f $d/CLAUDE.md ] && [ ! -d $d/.git ]"

# 7. Missing target dir is rejected
check "rejects missing dir" "! bash $ROOT/install.sh /nonexistent/xyz </dev/null >/dev/null 2>&1"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
