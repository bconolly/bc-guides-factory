#!/usr/bin/env bash
# Tests for install.sh. Run: bash tests/install_test.sh
# Needs GNU tools: the tests use GNU sed -i (on macOS install gsed, or change each sed -i to sed -i ''), and sha256sum.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
split_part ARMATURE_INSTALL_PART
. "$ROOT/tests/_seed.sh" || exit 1
. "$ROOT/tests/_lib.sh" || exit 1
check() {
  if [ $# -ne 2 ]; then fail=$((fail+1)); echo "FAIL $1: check needs exactly 2 arguments (name, expression), got $#"
  elif eval "$2"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi
}
new() { local d; d=$(mktemp -d) && [ -d "$d" ] || { echo "mktemp failed" >&2; kill -TERM $$; return 1; }; printf '%s\n' "$d"; }
repo() { local r=${1:-}; [ -n "$r" ] || r=$(new); git init -q "$r"; git -C "$r" config commit.gpgsign false; echo base > "$r/base.txt"; git -C "$r" add base.txt; git -C "$r" commit -qm base; printf '%s' "$r"; }
ANS='A\nB\n\n\n\n\n'
UPANS='Up\nApp\n\n\n\n\n'
BASEDIR=.claude/harness-base
sha() { sha256sum "$1" | cut -d' ' -f1; }
# age <dir> <rel> <text>: the file holds old template text, and the base remembers it (the template moved on since).
age() { printf '%s\n' "$3" > "$1/$2"; sed -i "s|^[0-9a-f]\{64\}  $2\$|$(sha "$1/$2")  $2|" "$1/$BASEDIR/manifest.sha256"; }
CACHE=$(new)
real_install() { printf "$UPANS" | bash "$ROOT/install.sh" --no-commit "$1" >/dev/null 2>&1; }
make_install() { mkdir "$1" && real_install "$1"; }
copy_of() {
  { [ -d "$CACHE/$1" ] || { "$2" "$CACHE/$1.new" && mv "$CACHE/$1.new" "$CACHE/$1"; }; } &&
    find "$CACHE/$1" -mindepth 1 -maxdepth 1 -exec cp -a -t "$3" {} + && return
  echo "could not make the starting project '$1'" >&2; kill -TERM $$; exit 1
}
ordinary_target() {
  local LC_ALL=C p=$1 t=${TMPDIR:-/tmp}
  t=${t%/}
  [[ $p == /* && $p =~ ^[A-Za-z0-9._/-]+$ && $p == "$t"/* ]] && [ -d "$p" ] && [ -z "$(ls -A "$p")" ] &&
    [ "$(cd -P -- "$p" && pwd)" = "$(cd -P -- "$t" && pwd)${p#"$t"}" ] || return 1
  while [ ! -e "$p/.git" ] && [ ! -L "$p/.git" ]; do [ -n "$p" ] || return 0; p=${p%/*}; done
  return 1
}
base_install() { if ordinary_target "$1"; then copy_of install make_install "$1"; else real_install "$1"; fi; }
old_install() { base_install "$1"; rm -rf "$1/.claude/harness-base"; }  # a project installed before the base record existed
up() { local t="$1"; shift; printf "${UPIN-}" | env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade "$@" "$t" 2>&1; }
setstack() { sed -i "s/^- Stack: .*/- Stack: $2/" "$1/CLAUDE.md"; }
backup_of() { ls -d "$1"/.harness-backup/*/ 2>/dev/null | head -1 | sed 's,/$,,'; }
subseq() { awk 'NR==FNR{o[++n]=$0;next} i<n && $0==o[i+1]{i++} END{exit !(i==n)}' "$1" "$2"; }
PROPLINE='- Write property tests for pure logic'
both() { sed -i "$2" "$1/CLAUDE.md" "$1/$BASEDIR/CLAUDE.md"; }  # the template moved on: the owner (never edited) and the base both lack the line
make_repo() { local r; r=$(repo) && rm "$r/base.txt" && git -C "$r" add -A && git -C "$r" commit -qm nobase && printf "$UPANS" | bash "$ROOT/install.sh" --commit "$r" >/dev/null 2>&1 && mv "$r" "$1"; }
git_default_stat() { git -C "$1" -c core.checkStat=default -c core.trustctime=true "${@:2}"; }
base_repo() { local r; r=$(new); copy_of repo make_repo "$r"; git_default_stat "$r" update-index -q --refresh; printf '%s' "$r"; }
repo_install() { local r; r=$(new); base_install "$r"; repo "$r"; }
old_repo() { local r; r=$(base_repo); git -C "$r" rm -rqf .claude/harness-base; git -C "$r" commit -qm "strip base"; printf '%s' "$r"; }
upc() { local t="$1"; shift; env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade --commit "$@" "$t" </dev/null 2>&1; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
UNSURE='PLAN GATE NOT CHECKED: jq is missing, or .claude/settings.json is not valid JSON.'
if in_part 1; then
fw=$(new); printf '#!/bin/sh\nexit 1\n' > "$fw/mktemp"; chmod +x "$fw/mktemp"
out=$(PATH="$fw:$PATH" bash -c "$(grep '^new()' "$0"); d=\$(new); echo next-ran" 2>/dev/null); rc=$?
check "new: a failing mktemp stops the whole run before the next command" "[ $rc -ne 0 ] && ! printf '%s' \"\$out\" | grep -q next-ran"
rm -rf "$fw"

meta_of() { tree_of "$1"; (cd "$1" && find . -printf '%y %m %p %l\n' | LC_ALL=C sort); }
files_meta() { meta_of "$1" | grep -vE '(^| )\./\.git(/| |$)'; }
git_facts() { git -C "$1" ls-files -s; git -C "$1" log --format=%s; git -C "$1" status --porcelain --ignored; cat "$1/.git/config" "$1/.git/info/exclude"; meta_of "$1/.git/hooks"; }
c=$(new); base_install "$c"; f=$(new); real_install "$f"
check "starting project: the copy equals a fresh install, file by file, with modes and links" "[ -f $c/CLAUDE.md ] && [ \"\$(meta_of $c)\" = \"\$(meta_of $f)\" ] && ! grep -rqF -- $CACHE $c"
echo changed >> "$c/CLAUDE.md"; c=$(new); base_install "$c"
check "starting project: a write to one copy does not reach the next" "[ \"\$(meta_of $c)\" = \"\$(meta_of $f)\" ]"
c=$(base_repo); f=$(new)/r; make_repo "$f"
check "starting project: the copied repository equals a fresh one, with its tracked files, a clean status and a fresh index" "[ -z \"\$(git_default_stat $c diff-files --name-only)\" ] && [ \"\$(files_meta $c)\" = \"\$(files_meta $f)\" ] && [ \"\$(git_facts $c)\" = \"\$(git_facts $f)\" ] && [ -n \"\$(git -C $c ls-files .claude)\" ] && [ -z \"\$(git -C $c status --porcelain)\" ] && ! grep -rqF -- $CACHE $c"
c=$(repo_install); f=$(repo); real_install "$f"
check "starting project: a repository made install first equals one installed into afterwards" "[ \"\$(files_meta $c)\" = \"\$(files_meta $f)\" ] && [ \"\$(git_facts $c)\" = \"\$(git_facts $f)\" ]"
fr=$(new); printf 'echo run >> "$0.log"; [ ! -e "$0.fail" ] || exit 1; : > "${@: -1}/made"\n' > "$fr/install.sh"
starts() { bash -c "$(declare -p UPANS); $(declare -f new real_install make_install copy_of ordinary_target base_install); ROOT=$fr; CACHE=\$(new); $1; echo next-ran" 2>/dev/null; }
out=$(starts 'for i in 1 2; do x=$(d=$(new); base_install "$d"; ls "$d"); echo "$x"; done'); rc=$?
check "starting project: the real install is made once and reused from subshells" "[ $rc -eq 0 ] && [ \"\$out\" = \$'made\\nmade\\nnext-ran' ] && [ \$(grep -c run $fr/install.sh.log) -eq 1 ]"
: > "$fr/install.sh.log"
out=$(starts 'b=$(new); n=$(printf "\nx"); mkdir -p "$b/plain" "$b/a b" "$b/a\\b" "$b/n$n" "$b/g/.git" "$b/g/in" "$b/real/in" "$b/full"; ln -s real "$b/link"; : > "$b/full/f"; for t in plain "a b" "a\\b" "n$n" g/in link/in full; do base_install "$b/$t"; done'); rc=$?
check "starting project: an unusual name, a link, a .git above or a folder with files each runs the installer" "[ $rc -eq 0 ] && [ \$(grep -c run $fr/install.sh.log) -eq 7 ]"
: > "$fr/install.sh.fail"; out=$(starts 'x=$(d=$(new); base_install "$d")'); rc=$?
check "starting project: a failing real install stops the whole run" "[ $rc -ne 0 ] && [ -z \"\$out\" ]"
rl=$(new); mkdir -p "$rl/rel/x"; (cd "$rl" && TMPDIR=rel timeout 10 bash -c "$(declare -f ordinary_target); ordinary_target rel/x"); rc=$?
check "starting project: under a relative TMPDIR no folder counts as ordinary, and the test ends" "[ $rc -eq 1 ]"

# 1. Empty dir: copies template, defaults to Rust, writes answers into CLAUDE.md
d=$(new)
printf 'My App\nA test app\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "copies agents" "[ -f $d/.claude/agents/techmarine.md ]"
check "copies security skill" "[ -f $d/.claude/skills/security-audit/SKILL.md ]"
check "copies steward skill" "[ -f $d/.claude/skills/steward/SKILL.md ]"
check "copies STRIDE and security questions" "grep -q '^## Authentication' $d/docs/plan/security.md && grep -q '^## Authorisation' $d/docs/plan/security.md && grep -q '^## Roles' $d/docs/plan/security.md"
check "copies plan gate hook and settings" "[ -f $d/.claude/hooks/plan-gate.sh ] && [ -f $d/.claude/settings.json ]"
check "copies plan template" "[ -f $d/docs/plan/plan.md ]"
check "copies evals" "[ -f $d/docs/evals.md ]"
check "copies deferred findings table" "[ -f $d/docs/plan/deferred.md ]"
check "copies decision page template" "[ -f $d/docs/plan/decisions/decision-page.html ]"
check "copies the mockup design tokens" "cmp -s $ROOT/template/docs/plan/mockups/armature.css $d/docs/plan/mockups/armature.css"
check "copies rust toolchain on empty dir" "[ -f $d/rust-toolchain.toml ]"
check "copies deny.toml for Rust" "[ -f $d/deny.toml ]"
check "writes project name" "grep -q 'Name: My App' $d/CLAUDE.md"
check "writes purpose" "grep -q 'Purpose: A test app' $d/CLAUDE.md"
check "default stack is Rust" "grep -q 'Stack: Rust' $d/CLAUDE.md"

# 2. Node project: detects Node, skips Rust-only files
d=$(new); echo '{"name":"x"}' > "$d/package.json"
printf 'Web\nSite\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "detects Node" "grep -q 'Stack: Node' $d/CLAUDE.md"
check "skips rust-toolchain for Node" "[ ! -f $d/rust-toolchain.toml ]"
check "skips deny.toml for Node" "[ ! -f $d/deny.toml ]"
check "skips ci.yml for Node" "[ ! -f $d/.github/workflows/ci.yml ]"
check "still copies agents for Node" "[ -f $d/.claude/agents/commissar.md ]"

# 3. Never overwrites: existing CLAUDE.md is kept, template saved beside it
d=$(new); echo "mine" > "$d/CLAUDE.md"
printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "keeps existing CLAUDE.md" "[ \"\$(cat $d/CLAUDE.md)\" = mine ]"
check "saves template as CLAUDE.harness.md" "[ -f $d/CLAUDE.harness.md ]"

# 4. Existing agent file is not overwritten
d=$(new); mkdir -p "$d/.claude/agents"; echo "custom" > "$d/.claude/agents/techmarine.md"
printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "keeps existing agent file" "[ \"\$(cat $d/.claude/agents/techmarine.md)\" = custom ]"

# 5. Git repo: tells the user to commit the new files first; no git, no note
d=$(new); git init -q "$d"
out=$(printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" 2>&1)
check "tells a git user to commit first" "printf '%s' \"\$out\" | grep -q 'Commit the new harness files'"
d=$(new)
out=$(printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" 2>&1)
check "no commit note without git" "! printf '%s' \"\$out\" | grep -q 'Commit the new harness files'"
if command -v bwrap >/dev/null 2>&1 && command -v socat >/dev/null 2>&1; then
  check "no sandbox warning when bubblewrap and socat are present" "! printf '%s' \"\$out\" | grep -q 'needs bubblewrap'"
fi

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
d=$(new); mkdir -p "$d/.claude/agents"; ln -s ../../outside.txt "$d/.claude/agents/techmarine.md"
printf 'A\nB\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "a dangling symlink at a template path is kept, not written through" "[ ! -e $d/outside.txt ] && [ -L $d/.claude/agents/techmarine.md ]"
d=$(new)
printf 'First\nBuys\n\n\n\n\n' | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
mv "$d/CLAUDE.md" "$d/real.md"; ln -s real.md "$d/CLAUDE.md"
out=$(bash "$ROOT/install.sh" "$d" </dev/null 2>&1)
check "a symlinked CLAUDE.md that is set up is not asked again" "printf '%s' \"\$out\" | grep -q 'Already set up' && [ ! -f $d/CLAUDE.harness.md ]"
out=$(printf 'Z\nZ\n\n\n\n\n' | bash "$ROOT/install.sh" --reconfigure "$d" 2>&1); rc=$?
check "--reconfigure refuses a symlinked CLAUDE.md, and says why" "[ $rc -ne 0 ] && printf '%s' \"\$out\" | grep -q 'symbolic link' && grep -q 'Name: First' $d/real.md && [ -L $d/CLAUDE.md ]"

# --- Commit at install (BC, 24/11/2026): on yes, only the files the installer wrote ---

d=$(repo); echo "mine" > "$d/notes.txt"; echo "edit" >> "$d/base.txt"
BASE=$(git -C "$d" rev-parse HEAD)
printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "commits the installed files on Enter (yes)" "git -C $d ls-files | grep -q '^.claude/settings.json$' && git -C $d ls-files | grep -q '^CLAUDE.md$'"
check "does not commit the user's untracked file" "! git -C $d ls-files | grep -q '^notes.txt$' && git -C $d status --porcelain | grep -q '^?? notes.txt'"
check "does not commit the user's edit to a tracked file" "git -C $d status --porcelain | grep -q '^ M base.txt'"
check "leaves nothing of the installer uncommitted" "! git -C $d status --porcelain | grep -v 'notes.txt\\|base.txt' | grep -q ."
check "every installer commit fits the size limit" "bash $ROOT/template/.github/scripts/check-commit-size.sh $BASE HEAD >/dev/null 2>&1 || (cd $d && bash $ROOT/template/.github/scripts/check-commit-size.sh $BASE HEAD >/dev/null 2>&1)"
check "the commit message says what it is" "git -C $d log --format=%s $BASE..HEAD | grep -q 'BC Guides harness'"
# The commit count may grow with the template, so the tests check the boundaries and the numbering, not an exact count.
# cidx DIR BASE first|last ERE: the oldest-first number of the first or last commit holding a file that matches the ERE.
cidx() { git -C "$1" log --reverse --format=@@%h --name-only "$2..HEAD" | PAT="$4" awk -v mode="$3" '/^@@/{n++;next} $0 ~ ENVIRON["PAT"] { if (mode=="first" && !f) {f=n} ; if (mode=="last") {f=n} } END{print f+0}'; }
SKA='^\.claude/skills/[abcdefghijklmnop]'; SKB='^\.claude/skills/[^abcdefghijklmnop]'
check "the last commit says part N of N, and N may grow with the template" "n=\$(git -C $d rev-list --count $BASE..HEAD); [ \$n -ge 5 ] && git -C $d log --format=%s -1 | grep -q \"part \$n of \$n)\""
check "part 1 is the agents and .github, with no skills" "h=\$(git -C $d log --reverse --format=%H $BASE..HEAD | head -1); git -C $d show --name-only --format= \$h | grep -q '^.claude/agents/' && git -C $d show --name-only --format= \$h | grep -q '^.github/' && ! git -C $d show --name-only --format= \$h | grep -q '^.claude/skills/'"
check "the agents and .github come before skills a to p, which come before the other skills" "[ \$(cidx $d $BASE last '^(\\.claude/agents/|\\.github/)') -lt \$(cidx $d $BASE first '$SKA') ] && [ \$(cidx $d $BASE last '$SKA') -lt \$(cidx $d $BASE first '$SKB') ]"
check "hooks and settings come after the skills and before the rest" "[ \$(cidx $d $BASE last '$SKB') -lt \$(cidx $d $BASE first '^(\\.claude/hooks/|\\.claude/settings\\.json)') ] && [ \$(cidx $d $BASE last '^(\\.claude/hooks/|\\.claude/settings\\.json)') -lt \$(cidx $d $BASE first '^(CLAUDE\\.md|docs/|rust-toolchain\\.toml)') ]"

# Skill folders at the group boundary: p, a capitalised folder (Pz), q and a loose file under .claude/skills
G3=$(new); cp "$ROOT/install.sh" "$G3/"; cp -R "$ROOT/template" "$G3/template"
for f in Pz/SKILL.md q/SKILL.md p/SKILL.md Zloose.md; do mkdir -p "$(dirname "$G3/template/.claude/skills/$f")"; echo "x" > "$G3/template/.claude/skills/$f"; done
echo x > "$G3/template/docs/two words.md"; echo x > "$G3/template/docs/star*.md"
d=$(repo); B3=$(git -C "$d" rev-parse HEAD); printf "${ANS}\n" | bash "$G3/install.sh" "$d" >/dev/null 2>&1
check "a file name with a space or a glob character is committed whole, nothing left over" "git -C $d ls-files | grep -qx 'docs/two words.md' && git -C $d ls-files | grep -qxF 'docs/star*.md' && [ -z \"\$(git -C $d status --porcelain)\" ]"
check "skills p is in the a to p group" "[ \$(cidx $d $B3 last '^\\.claude/skills/p/') -gt 0 ] && [ \$(cidx $d $B3 last '^\\.claude/skills/p/') -lt \$(cidx $d $B3 first '$SKB') ]"
check "a capitalised skill folder (Pz) is in the other skills, not a to p" "[ \$(cidx $d $B3 first '^\\.claude/skills/Pz/') -gt 0 ] && [ \$(cidx $d $B3 first '^\\.claude/skills/Pz/') -gt \$(cidx $d $B3 last '^\\.claude/skills/p/') ]"
check "skills q is in the other skills" "[ \$(cidx $d $B3 first '^\\.claude/skills/q/') -gt 0 ] && [ \$(cidx $d $B3 first '^\\.claude/skills/q/') -gt \$(cidx $d $B3 last '$SKA') ]"
check "a capitalised file directly under .claude/skills is in the other skills" "[ \$(cidx $d $B3 first '^\\.claude/skills/Zloose\\.md') -gt 0 ] && [ \$(cidx $d $B3 first '^\\.claude/skills/Zloose\\.md') -gt \$(cidx $d $B3 last '$SKA') ]"

# A template file name with a line break is never committed (it cannot be listed safely), and never drags a user file in
G4=$(new); cp "$ROOT/install.sh" "$G4/"; cp -R "$ROOT/template" "$G4/template"
echo x > "$G4/template/docs/a"$'\n'"notes.txt"
d=$(repo); echo mine > "$d/notes.txt"; out=$(printf "${ANS}\n" | bash "$G4/install.sh" "$d" 2>&1)
check "a template file name with a line break is skipped, the user's notes.txt is not committed" "! git -C $d ls-files | grep -qx 'notes.txt' && git -C $d status --porcelain | grep -q '^?? notes.txt' && printf '%s' \"\$out\" | grep -q 'line break'"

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
check "a grown template: more than five commits, numbered part N of M" "n=\$(git -C $d rev-list --count $BASE..HEAD); [ \$n -gt 5 ] && git -C $d log --format=%s -1 | grep -q \"part \$n of \$n)\""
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

# A hook that refuses the hooks commit: the commits before it stay committed and the message says so
d=$(repo); printf '#!/bin/sh\nif git diff --cached --name-only | grep -q "^.claude/hooks/"; then echo "no hooks please" >&2; exit 1; fi\n' > "$d/.git/hooks/pre-commit"; chmod +x "$d/.git/hooks/pre-commit"
out=$(printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" 2>&1)
check "a refusal on the hooks commit says the earlier commits are committed and shows git's reason" "printf '%s' \"\$out\" | grep -Eq '[0-9]+ of [0-9]+ commits' && printf '%s' \"\$out\" | grep -q 'no hooks please' && ! git -C $d ls-files | grep -q '^.claude/hooks/' && git -C $d ls-files | grep -q '^.claude/agents/' && git -C $d ls-files | grep -q '^.claude/skills/steward/' && [ -z \"\$(git -C $d diff --cached --name-only)\" ]"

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

# --- Upgrade (--upgrade): an old install is brought up to the current template ---

d=$(new); old_install "$d"
echo "old techmarine" > "$d/.claude/agents/techmarine.md"; echo "mine" > "$d/.claude/agents/my-agent.md"
echo "my hook" > "$d/.claude/hooks/my-hook.sh"
echo "my plan" >> "$d/docs/plan/plan.md"; echo "my evals" >> "$d/docs/evals.md"; echo "my deferred" >> "$d/docs/plan/deferred.md"
echo "my ignore" >> "$d/.gitignore"; rm "$d/.claude/hooks/format.sh"
cp "$d/docs/plan/plan.md" "$d/plan.keep"; cp "$d/docs/evals.md" "$d/evals.keep"; cp "$d/docs/plan/deferred.md" "$d/def.keep"; cp "$d/.gitignore" "$d/ign.keep"
out=$(up "$d"); rc=$?; b=$(backup_of "$d")
check "upgrade replaces a stale agent file" "cmp -s $ROOT/template/.claude/agents/techmarine.md $d/.claude/agents/techmarine.md"
check "upgrade keeps the old copy in a timestamped backup folder" "[ -n '$b' ] && [ \"\$(cat $b/.claude/agents/techmarine.md)\" = 'old techmarine' ]"
check "upgrade does not add a missing replace-set file when there is no base (it may be a deletion)" "[ ! -e $d/.claude/hooks/format.sh ] && ! printf '%s' \"\$out\" | grep -q '^  added .claude/hooks/format.sh' && printf '%s' \"\$out\" | grep -q '^  not added .claude/hooks/format.sh'"
check "upgrade says what it replaced and the summary" "[ $rc -eq 0 ] && printf '%s' \"\$out\" | grep -q '^  replaced .claude/agents/techmarine.md' && printf '%s' \"\$out\" | grep -q '^Upgrade: 1 replaced, 0 added, 1 not added (missing), [0-9]* unchanged\\.\$'"
check "upgrade names the backup folder and warns about the replaced file" "printf '%s' \"\$out\" | grep -qF '$b' && printf '%s' \"\$out\" | grep -q 'your copy is in'"
check "upgrade leaves the owner's own agent and hook alone" "[ \"\$(cat $d/.claude/agents/my-agent.md)\" = mine ] && [ \"\$(cat $d/.claude/hooks/my-hook.sh)\" = 'my hook' ] && [ ! -e $b/.claude/agents/my-agent.md ]"
check "upgrade notes the files in .claude that are not in the template" "printf '%s' \"\$out\" | grep -q '2 file.* in .claude/'"
check "upgrade never touches the plan, evals, deferred findings or .gitignore" "cmp -s $d/docs/plan/plan.md $d/plan.keep && cmp -s $d/docs/evals.md $d/evals.keep && cmp -s $d/docs/plan/deferred.md $d/def.keep && cmp -s $d/.gitignore $d/ign.keep"
check "upgrade ends by telling the user to start a new session" "printf '%s' \"\$out\" | tail -1 | grep -q '^Done. Upgrade finished. Start Claude Code in a new session so it picks up the new agents and hooks.\$'"
out2=$(up "$d"); n1=$(ls "$d/.harness-backup" | wc -l)
check "a second upgrade changes nothing and says so" "printf '%s' \"\$out2\" | grep -q '^Already up to date\\.\$' && printf '%s' \"\$out2\" | grep -q '^Upgrade: 0 replaced, 0 added,' && [ $n1 -eq 1 ]"
d=$(new); base_install "$d"; out=$(up "$d")
check "an up to date project gets no backup folder" "[ ! -e $d/.harness-backup ] && printf '%s' \"\$out\" | grep -q 'Already up to date'"

d=$(new); old_install "$d"; cat > "$d/.claude/hooks/plan-gate.sh" <<< "#!/bin/sh"; chmod 644 "$d/.claude/hooks/plan-gate.sh"; echo "#old" > "$d/.claude/hooks/progress-check.sh"; chmod 755 "$d/.claude/hooks/progress-check.sh"
up "$d" >/dev/null
check "a replaced hook script takes the template's mode (executable)" "[ -x $d/.claude/hooks/plan-gate.sh ]"
check "a replaced file that the template ships non-executable is not made executable" "[ ! -x $d/.claude/hooks/progress-check.sh ]"

d=$(new); old_install "$d"; echo stale > "$d/.claude/agents/techmarine.md"
out=$(env CLAUDECODE=1 bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1); rc=$?
check "upgrade refuses inside Claude Code, changes nothing" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qi 'own terminal' && [ \"\$(cat $d/.claude/agents/techmarine.md)\" = stale ] && [ ! -e $d/.harness-backup ]"
out=$(env CLAUDECODE= bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1); rc=$?
check "an empty CLAUDECODE does not block the upgrade" "[ $rc -eq 0 ] && cmp -s $ROOT/template/.claude/agents/techmarine.md $d/.claude/agents/techmarine.md"

d=$(new); out=$(up "$d"); rc=$?
check "upgrade refuses a project that is not set up" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'Not set up yet. Run the installer without --upgrade first.' && [ ! -e $d/.claude ]"
d=$(new); old_install "$d"; out=$(up "$d" --reconfigure); rc=$?
check "--upgrade with --reconfigure is an error (exit 2)" "[ $rc -eq 2 ]"

d=$(new); old_install "$d"; o=$(new); cp -R "$d/.claude/agents/." "$o/"; echo stale > "$o/techmarine.md"; rm -rf "$d/.claude/agents"; ln -s "$o" "$d/.claude/agents"
out=$(up "$d")
check "a symlinked parent folder is skipped and nothing lands outside" "[ \"\$(cat $o/techmarine.md)\" = stale ] && [ ! -e $o/justicar.md.new ] && printf '%s' \"\$out\" | grep -q 'skipped .claude/agents/techmarine.md (a parent folder is a symbolic link)' && [ ! -e $d/.harness-backup ]"
d=$(new); old_install "$d"; echo victim > "$d/victim.txt"; rm "$d/.claude/agents/justicar.md"; ln -s ../../victim.txt "$d/.claude/agents/justicar.md"
out=$(up "$d")
check "a symlinked file is skipped, not written through" "[ \"\$(cat $d/victim.txt)\" = victim ] && [ -L $d/.claude/agents/justicar.md ] && printf '%s' \"\$out\" | grep -q 'skipped .claude/agents/justicar.md (is a symbolic link)'"
d=$(new); old_install "$d"; mkdir "$d/.harness-backup-real"; echo stale > "$d/.claude/agents/techmarine.md"; mv "$d/.harness-backup-real" "$d/elsewhere"; ln -s elsewhere "$d/.harness-backup"
out=$(up "$d"); rc=$?
check "a symlinked .harness-backup stops the upgrade before anything changes" "[ $rc -eq 1 ] && [ \"\$(cat $d/.claude/agents/techmarine.md)\" = stale ] && [ -z \"\$(ls -A $d/elsewhere)\" ]"

d=$(new); echo '{"name":"x"}' > "$d/package.json"; printf 'Web\nSite\n\n\n\n\n' | bash "$ROOT/install.sh" --no-commit "$d" >/dev/null 2>&1; echo stale > "$d/.claude/agents/techmarine.md"; rm -rf "$d/.claude/harness-base"
out=$(up "$d")
check "Node stack: the agents are upgraded but ci.yml and rust-toolchain are not created" "cmp -s $ROOT/template/.claude/agents/techmarine.md $d/.claude/agents/techmarine.md && [ ! -e $d/.github/workflows/ci.yml ] && [ ! -e $d/rust-toolchain.toml ]"
mkdir -p "$d/.github/workflows"; echo "my ci" > "$d/.github/workflows/ci.yml"
up "$d" >/dev/null
check "Node stack: an existing ci.yml is not touched" "[ \"\$(cat $d/.github/workflows/ci.yml)\" = 'my ci' ]"
d=$(new); old_install "$d"; echo "old ci" > "$d/.github/workflows/ci.yml"; echo "old script" > "$d/.github/scripts/check-commit-size.sh"
up "$d" >/dev/null
check "Rust stack: ci.yml and the CI scripts are replaced" "cmp -s $ROOT/template/.github/workflows/ci.yml $d/.github/workflows/ci.yml && cmp -s $ROOT/template/.github/scripts/check-commit-size.sh $d/.github/scripts/check-commit-size.sh"

# --- Upgrade: CLAUDE.md is merged, never replaced ---
d=$(new); base_install "$d"
both "$d" "/^$PROPLINE/d"; sed -i '/^## Review loop/,/^## Project/{/^## Project/!d;}' "$d/CLAUDE.md"; sed -i '/^## Review loop/,$d' "$d/$BASEDIR/CLAUDE.md"
sed -i 's/^- Never log tokens.*/&   /' "$d/CLAUDE.md"
sed -i 's/^- Commits of 400 lines.*/&\n- my own rule about naming/' "$d/CLAUDE.md"
printf '\n## My notes\nkeep me\n\n```\n## Review loop\n```\n' >> "$d/CLAUDE.md"
cp "$d/CLAUDE.md" "$d/claude.orig"
out=$(up "$d"); rc=$?; b=$(backup_of "$d")
check "merge: the owner's Project section and own lines are kept" "[ $rc -eq 0 ] && grep -q 'Name: Up' $d/CLAUDE.md && grep -q '^- my own rule about naming\$' $d/CLAUDE.md && grep -q '^keep me\$' $d/CLAUDE.md && [ \"\$(grep -c '^## Project\$' $d/CLAUDE.md)\" = 1 ]"
check "merge: a missing rule line comes back at the end of its section" "grep -q '^$PROPLINE' $d/CLAUDE.md && [ \$(grep -n '^$PROPLINE' $d/CLAUDE.md | cut -d: -f1) -eq \$(( \$(grep -n '^## Never' $d/CLAUDE.md | cut -d: -f1) - 2 )) ]"
check "merge: a missing section is appended whole, even when a fenced heading looks like it" "grep -q '^- Any failed check goes back to the techmarine\.' $d/CLAUDE.md && [ \"\$(grep -c '^## Review loop\$' $d/CLAUDE.md)\" = 2 ] && tail -1 $d/CLAUDE.md | grep -q 'After three review turns'"
check "merge: a line that differs only in trailing space is not added again" "[ \"\$(grep -c '^- Never log tokens' $d/CLAUDE.md)\" = 1 ]"
check "merge: every owner line is still there, in order" "subseq $d/claude.orig $d/CLAUDE.md"
check "merge: tells the user which lines it added" "printf '%s' \"\$out\" | grep -q '^  added to CLAUDE.md: $PROPLINE' && printf '%s' \"\$out\" | grep -q '^  added to CLAUDE.md: ## Review loop$'"
check "merge: the original CLAUDE.md is in the backup" "cmp -s $d/claude.orig $b/CLAUDE.md"
check "merge: never writes CLAUDE.harness.md" "[ ! -e $d/CLAUDE.harness.md ]"
out2=$(up "$d"); n1=$(ls "$d/.harness-backup" | wc -l)
check "merge: a second upgrade adds nothing and makes no new backup" "printf '%s' \"\$out2\" | grep -q 'Already up to date' && [ $n1 -eq 1 ]"
d=$(new); base_install "$d"
OLDAGENTS='## Agents (see .claude/agents)
- `developer` writes all code, test first.'
sed -i '/^## Review loop/,/^## Project/{/^## Project/!d;}' "$d/CLAUDE.md"; sed -i 's/^## Project/## Agents (see .claude\/agents)\n- `developer` writes all code, test first.\n\n&/' "$d/CLAUDE.md"
sed -i '/^## Review loop/,$d' "$d/$BASEDIR/CLAUDE.md"; printf '%s\n' "$OLDAGENTS" >> "$d/$BASEDIR/CLAUDE.md"
cp "$d/CLAUDE.md" "$d/claude.orig"; up "$d" >/dev/null
check "merge: dropping the Agents section and adding the Review loop keeps every owner Never rule" "subseq $d/claude.orig $d/CLAUDE.md && grep -q '^- Never commit secrets' $d/CLAUDE.md && grep -q '^- Never log tokens' $d/CLAUDE.md && grep -q '^- Never post to a real external account' $d/CLAUDE.md && grep -q '^- Never add a dependency' $d/CLAUDE.md"

OLDBASE="$ROOT/tests/fixtures/claude-md-old-base.md"; FAILEDCHK='- Any failed check goes back to the developer.'
d=$(new); base_install "$d"; { cat "$OLDBASE"; echo '- my own agents rule'; echo; sed -n '/^## Project/,$p' "$d/CLAUDE.md"; } > "$d/c.old"; mv "$d/c.old" "$d/CLAUDE.md"; cp "$OLDBASE" "$d/$BASEDIR/CLAUDE.md"; cp "$d/CLAUDE.md" "$d/claude.orig"
out=$(up "$d"); rc=$?; out2=$(up "$d")
FAKES='^- Never post to a real external account '
OLDFAKES=$(grep -- "$FAKES" "$OLDBASE") NEWFAKES=$(grep -- "$FAKES" "$ROOT/template/CLAUDE.md") awk 'BEGIN{o=ENVIRON["OLDFAKES"]; n=ENVIRON["NEWFAKES"]} o != "" && $0 == o {$0 = n; hit++} {print} END{exit !(hit == 1 && n != "")}' "$d/claude.orig" > "$d/claude.want"; want=$?
[ "$want" -eq 0 ] || echo "no fakes line to reword in $OLDBASE, claude.orig or template/CLAUDE.md"
check "old base: every owner line is kept, in order, including the whole old Agents section and the owner's line in it" "[ $rc -eq 0 ] && [ $want -eq 0 ] && subseq $d/claude.want $d/CLAUDE.md && grep -qxF -- '## Agents (see .claude/agents)' $d/CLAUDE.md && grep -qxF -- '- my own agents rule' $d/CLAUDE.md"
check "old base: the new Review loop section is added once, and the old failed-check line stays in Agents until the owner deletes it" "[ \"\$(grep -cx '## Review loop' $d/CLAUDE.md)\" = 1 ] && [ \"\$(grep -cF -- '$FAILEDCHK' $d/CLAUDE.md)\" = 1 ] && [ \"\$(grep -cF -- '${FAILEDCHK/developer/techmarine}' $d/CLAUDE.md)\" = 1 ] && printf '%s' \"\$out\" | grep -q '^  added to CLAUDE.md: ## Review loop\$'"
check "old base: the note says your own lines are kept, and the base moves on so a second upgrade is quiet" "printf '%s' \"\$out\" | grep -q '^CLAUDE.md: your own lines are kept\.' && cmp -s $ROOT/template/CLAUDE.md $d/$BASEDIR/CLAUDE.md && printf '%s' \"\$out2\" | grep -q 'Already up to date'"
check "old base: no 'the template no longer has' note is printed for a line of the dropped Agents section" "! printf '%s' \"\$out\" | grep -q 'the template no longer has'"

d=$(new); base_install "$d"; both "$d" "/^$PROPLINE/d"; sed -i 's/$/\r/' "$d/CLAUDE.md"; cp "$d/CLAUDE.md" "$d/claude.orig"
up "$d" >/dev/null
check "merge: CRLF: every owner line is still there, in order" "subseq $d/claude.orig $d/CLAUDE.md"
check "merge: a CRLF CLAUDE.md stays CRLF, with the line restored" "grep -q '^$PROPLINE' $d/CLAUDE.md && [ \"\$(grep -vc \$'\\r\$' $d/CLAUDE.md)\" = 0 ]"
d=$(new); base_install "$d"
long=$(printf 'x%.0s' $(seq 1 150))
d2=$(new); cp -R "$ROOT/template" "$d2/template"; cp "$ROOT/install.sh" "$d2/"; sed -i "s/^- Never add a dependency.*/&\n- $long/" "$d2/template/CLAUDE.md"
cp "$d/CLAUDE.md" "$d/claude.orig"; out=$(env -u CLAUDECODE bash "$d2/install.sh" --upgrade "$d" </dev/null 2>&1)
check "merge: a long added line is added and every owner line is still there, in order" "grep -q '^- x\{150\}\$' $d/CLAUDE.md && subseq $d/claude.orig $d/CLAUDE.md"
check "merge: a long added line is cut at 100 characters in the output" "printf '%s' \"\$out\" | awk '/^  added to CLAUDE.md: - xxx/ { f = (length(\$0) < 140) } END { exit !f }'"

d=$(new); old_install "$d"; mv "$d/CLAUDE.md" "$d/real.md"; ln -s real.md "$d/CLAUDE.md"; echo stale > "$d/.claude/agents/techmarine.md"
out=$(up "$d"); rc=$?
check "a symlinked CLAUDE.md stops the upgrade, nothing changed" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qi 'symbolic link' && [ \"\$(cat $d/.claude/agents/techmarine.md)\" = stale ] && [ ! -e $d/.harness-backup ]"

# --- Upgrade in a git repo: refuses over uncommitted edits, commits only what it changed ---

d=$(old_repo); echo "stale" > "$d/.claude/agents/techmarine.md"; git -C "$d" commit -qam stale; echo "my edit" >> "$d/.claude/agents/techmarine.md"
echo "unrelated" > "$d/notes.txt"; c0=$(git -C "$d" rev-list --count HEAD)
out=$(upc "$d"); rc=$?
check "git: an uncommitted edit to a file it would replace stops the upgrade, nothing changed" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qi 'commit or stash' && printf '%s' \"\$out\" | grep -q '.claude/agents/techmarine.md' && tail -1 $d/.claude/agents/techmarine.md | grep -q 'my edit' && [ ! -e $d/.harness-backup ] && [ \"\$(git -C $d rev-list --count HEAD)\" = $c0 ]"
d=$(base_repo); both "$d" "/^$PROPLINE/d"; git -C "$d" commit -qam "template moved"; echo "mine" >> "$d/CLAUDE.md"
out=$(upc "$d"); rc=$?
check "git: an uncommitted edit to CLAUDE.md stops the upgrade when CLAUDE.md is about to change" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qi 'commit or stash' && printf '%s' \"\$out\" | grep -q 'CLAUDE.md' && ! grep -q '^$PROPLINE' $d/CLAUDE.md"
d=$(base_repo); echo "mine" >> "$d/CLAUDE.md"; c0=$(git -C "$d" rev-list --count HEAD)
out=$(upc "$d"); rc=$?
check "git: an uncommitted edit to CLAUDE.md does not block when the upgrade leaves CLAUDE.md alone" "[ $rc -eq 0 ] && printf '%s' \"\$out\" | grep -q 'Already up to date' && [ \"\$(git -C $d rev-list --count HEAD)\" = $c0 ] && tail -1 $d/CLAUDE.md | grep -q '^mine\$'"

d=$(base_repo); age "$d" .claude/agents/techmarine.md stale; both "$d" "/^$PROPLINE/d"; git -C "$d" commit -qam stale
echo "unrelated" > "$d/notes.txt"; echo "dirty" >> "$d/base.txt" 2>/dev/null; echo "wip" > "$d/docs/wip.md"
BASE=$(git -C "$d" rev-parse HEAD)
out=$(upc "$d"); rc=$?
check "git: commits the replaced files and CLAUDE.md in numbered upgrade commits" "[ $rc -eq 0 ] && git -C $d log --format=%s $BASE..HEAD | grep -c '^Upgrade BC Guides harness (part [12] of 2)\$' | grep -q 2 && git -C $d diff --name-only $BASE HEAD | grep -q '^.claude/agents/techmarine.md\$' && git -C $d diff --name-only $BASE HEAD | grep -q '^CLAUDE.md\$' && printf '%s' \"\$out\" | grep -q '^Committed [0-9]* changed files' && ! git -C $d log --format=%s $BASE..HEAD | grep -q 'Add BC Guides'"
check "git: an unrelated dirty file stays dirty and is not committed" "git -C $d status --porcelain | grep -q '^?? notes.txt\$' && git -C $d status --porcelain | grep -q '^?? docs/wip.md\$' && ! git -C $d diff --name-only $BASE HEAD | grep -q 'notes.txt'"
check "git: the backup folder is not committed and not staged" "[ -d $d/.harness-backup ] && ! git -C $d ls-files | grep -q harness-backup && [ -z \"\$(git -C $d diff --cached --name-only)\" ]"
check "git: the working tree matches the template after the commit" "cmp -s $ROOT/template/.claude/agents/techmarine.md $d/.claude/agents/techmarine.md && [ -z \"\$(git -C $d status --porcelain .claude CLAUDE.md)\" ]"
c1=$(git -C "$d" rev-list --count HEAD); out=$(upc "$d")
check "git: a second upgrade makes no commit" "printf '%s' \"\$out\" | grep -q 'Already up to date' && [ \"\$(git -C $d rev-list --count HEAD)\" = $c1 ]"

d=$(old_repo); echo "stale" > "$d/.claude/agents/techmarine.md"; git -C "$d" commit -qam stale
out=$(printf '\n' | env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade "$d" 2>&1)
check "git: asks before committing, and Enter means yes" "git -C $d log --format=%s -1 | grep -q '^Upgrade BC Guides harness'"
d=$(old_repo); echo "stale" > "$d/.claude/agents/techmarine.md"; git -C "$d" commit -qam stale; c1=$(git -C "$d" rev-list --count HEAD)
out=$(env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade --no-commit "$d" </dev/null 2>&1)
check "git: --no-commit leaves the changes uncommitted and does not print the install trailer" "[ \"\$(git -C $d rev-list --count HEAD)\" = $c1 ] && ! printf '%s' \"\$out\" | grep -q 'Commit the new harness files' && git -C $d status --porcelain | grep -q 'techmarine.md'"

# Very different old files: still packed into commits of 400 changed lines or fewer
d=$(old_repo); BASE0=$(git -C "$d" rev-parse HEAD)
for f in $(git -C "$d" ls-files .claude .github); do : > "$d/$f"; done; mine=$(new); echo '* @owner-edit' > "$mine/CODEOWNERS"; cp "$mine/CODEOWNERS" "$d/.github/CODEOWNERS"; git -C "$d" commit -qam "empty the old files"; BASE=$(git -C "$d" rev-parse HEAD)
out=$(upc "$d")
check "git: emptied old files: every commit is 400 changed lines or fewer" "(cd $d && bash $ROOT/template/.github/scripts/check-commit-size.sh $BASE HEAD >/dev/null 2>&1)"
check "git: emptied old files: several commits, numbered, nothing left over" "n=\$(git -C $d rev-list --count $BASE..HEAD); [ \$n -gt 2 ] && git -C $d log --format=%s -1 | grep -q \"^Upgrade BC Guides harness (part \$n of \$n)\$\" && [ -z \"\$(git -C $d status --porcelain | grep -v -e harness-backup -e CLAUDE.harness.md)\" ]"
check "git: emptied old files: the files match the template again" "git -C $d diff --quiet $BASE0 HEAD -- .claude .github ':!.claude/harness-base' ':!.github/new-dependency-allowlist.txt' ':!.github/CODEOWNERS'"
check "git: emptied old files: the owner's edited CODEOWNERS is kept byte for byte" "cmp -s $mine/CODEOWNERS $d/.github/CODEOWNERS"

# A small edit to a big tracked file counts as its changed lines, not its length
G3=$(new); cp "$ROOT/install.sh" "$G3/"; cp -R "$ROOT/template" "$G3/template"
for i in $(seq 1 300); do echo "line $i"; done > "$G3/template/.claude/skills/steward/big-a.md"
for i in $(seq 1 300); do echo "line $i"; done > "$G3/template/.claude/skills/ux/big-b.md"
d=$(old_repo); cp "$G3/template/.claude/skills/steward/big-a.md" "$G3/template/.claude/skills/ux/big-b.md" "$d/.claude/skills/steward/" ; mv "$d/.claude/skills/steward/big-b.md" "$d/.claude/skills/ux/big-b.md"
sed -i '5s/.*/old five/' "$d/.claude/skills/steward/big-a.md"; sed -i '7s/.*/old seven/' "$d/.claude/skills/ux/big-b.md"; git -C "$d" add -A; git -C "$d" commit -qm bigs; BASE=$(git -C "$d" rev-parse HEAD)
out=$(env -u CLAUDECODE bash "$G3/install.sh" --upgrade --commit "$d" </dev/null 2>&1)
check "git: two big files with a one line change each fit in one commit, the base record in a second (weight is the diff)" "[ \"\$(git -C $d rev-list --count $BASE..HEAD)\" = 2 ] && git -C $d log --format=%s -1 | grep -q 'part 2 of 2' && git -C $d show --name-only --format= HEAD~1 | grep -q 'big-a.md' && (cd $d && bash $ROOT/template/.github/scripts/check-commit-size.sh $BASE HEAD >/dev/null 2>&1)"


HANDLE='Reminder: .github/CODEOWNERS still holds the placeholder @your-github-handle, so those lines name nobody. Replace it with your own GitHub handle or a team.'
reminders() { printf '%s\n' "$1" | grep -cxF -- "$HANDLE"; }
d=$(new); out=$(printf "${ANS}" | bash "$ROOT/install.sh" --no-commit "$d" 2>&1)
check "codeowners: a fresh install prints the reminder once, before the Done line" "[ \"\$(reminders \"\$out\")\" = 1 ] && [ \$(printf '%s\n' \"\$out\" | grep -nxF -- \"\$HANDLE\" | cut -d: -f1) -lt \$(printf '%s\n' \"\$out\" | grep -n '^Done' | cut -d: -f1) ]"
check "codeowners: an upgrade prints it once too" "[ \"\$(reminders \"\$(up $d)\")\" = 1 ]"
sed -i '/^#/!s/@your-github-handle/@me/' "$d/.github/CODEOWNERS"
check "codeowners: no reminder once every rule line is replaced, though the header comment still names it" "grep -q '^#.*@your-github-handle' $d/.github/CODEOWNERS && [ \"\$(reminders \"\$(up $d)\")\" = 0 ] && [ \"\$(reminders \"\$(bash $ROOT/install.sh --no-commit $d </dev/null 2>&1)\")\" = 0 ]"
mv "$d/.github/CODEOWNERS" "$d/owners"; echo 'x @your-github-handle' > "$d/placeholder"; ln -s ../placeholder "$d/.github/CODEOWNERS"
check "codeowners: a symbolic link is not read, so no reminder" "[ \"\$(reminders \"\$(up $d)\")\" = 0 ]"


gate_block() { printf '%s\n' "$1" | sed -n '/^PLAN GATE/,$p'; }
gate_last() { printf '%s\n' "$1" | awk '/^PLAN GATE/ { seen = 1; if (prev !~ /^(Done|A dry run)/) bad = 1; next } seen && !/^(  |Added )/ { bad = 1 } { prev = $0 } END { exit !(seen && !bad) }'; }
gate_says() { gate_block "$out" | grep -qF -- "$1"; }
gate_run() { out=$(bash "$ROOT/install.sh" "$@" </dev/null 2>&1); rc=$?; }
OFF='PLAN GATE NOT ACTIVE: nothing stops code edits before a plan is approved.'
S=.claude/settings.json; H=.claude/settings.harness.json
NOHOOK='Missing: there is no non-empty file at .claude/hooks/plan-gate.sh.'
own_settings() { local d; d=$(new); base_install "$d"; echo '{"model":"mine"}' > "$d/$S"; printf '%s' "$d"; }
d=$(new); base_install "$d"; gate_run "$d"
check "gate: an active gate prints no warning" "[ $rc -eq 0 ] && ! grep -q 'PLAN GATE' <<<\"\$out\" && [ ! -e $d/$H ]"
d=$(repo); mkdir "$d/.claude"; echo '{"model":"mine"}' > "$d/$S"; cp "$d/$S" "$d/mine"
out=$(printf "$UPANS" | bash "$ROOT/install.sh" --commit "$d" 2>&1); rc=$?
check "gate: settings without the hook warn last, after Done, and exit 0" "[ $rc -eq 0 ] && gate_last \"\$out\" && gate_says \"\$OFF\" && gate_says 'Missing: $S does not run .claude/hooks/plan-gate.sh before edits.'"
check "gate: the owner's settings are unchanged and the template's are saved beside them, not committed" "cmp -s $d/mine $d/$S && cmp -s $ROOT/template/$S $d/$H && gate_says \"template's version is in $H\" && ! git -C $d ls-files | grep -qx $H && ! git -C $d status --porcelain | grep -q harness.json"
echo old > "$d/$H"; gate_run --commit "$d"
check "gate: an already set-up project warns again and leaves the saved file as it was" "[ $rc -eq 0 ] && gate_last \"\$out\" && grep -q 'Already set up' <<<\"\$out\" && gate_says '$H already exists, so it was left as it is.' && [ \"\$(cat $d/$H)\" = old ]"
out=$(up "$d" --commit); rc=$?
check "gate: an upgrade with nothing to change warns last and the saved file does not stop it" "[ $rc -eq 0 ] && gate_last \"\$out\" && grep -q '^Upgrade: 0 replaced, 0 added' <<<\"\$out\" && ! git -C $d ls-files | grep -qx $H"
for kind in link folder; do
  d=$(own_settings); echo victim > "$d/victim"
  if [ $kind = link ]; then ln -s ../victim "$d/$H"; else mkdir "$d/$H"; fi
  gate_run "$d"
  check "gate: a $kind named settings.harness.json is left alone" "[ $rc -eq 0 ] && gate_says 'already exists' && [ \"\$(cat $d/victim)\" = victim ] && { [ -L $d/$H ] || [ -d $d/$H ]; }"
done
d=$(own_settings); before=$(tree_of "$d"); out=$(up "$d" --dry-run); rc=$?
check "gate: a dry run says it would add the template's settings and writes nothing" "[ $rc -eq 0 ] && gate_last \"\$out\" && gate_says \"\$OFF\" && gate_says 'would add $H ' && [ \"\$before\" = \"\$(tree_of $d)\" ]"
check "gate: a dry run that would add the copy does not say no project file would change" "! grep -qE 'Nothing would change|No project file would change' <<<\"\$out\""
d=$(new); base_install "$d"; rm "$d/$S"; out=$(up "$d" --dry-run)
check "gate: a dry run whose only change is the copy does not say nothing would change" "gate_says 'would add $H ' && ! grep -q 'Nothing would change' <<<\"\$out\""
echo old > "$d/$H"; out=$(up "$d" --dry-run)
check "gate: a dry run with the copy already there still says nothing would change" "gate_says '$H already exists' && grep -q 'Nothing would change' <<<\"\$out\""
cw=$(new); printf '#!/bin/sh\ncase "$1" in */template/CLAUDE.md|*/template/.claude/settings.json) exit 1 ;; esac\nexec %s "$@"\n' "$(command -v cat)" > "$cw/cat"; chmod +x "$cw/cat"
d=$(own_settings); out=$(PATH="$cw:$PATH" bash "$ROOT/install.sh" "$d" </dev/null 2>&1); rc=$?
check "gate: a copy that cannot be written is reported as such" "[ $rc -eq 0 ] && gate_says '$H could not be written.'"
d=$(new); old_install "$d"; out=$(PATH="$cw:$PATH" up "$d")
check "no base: a CLAUDE.harness.md that cannot be written is not reported as already there" "grep -q 'CLAUDE.harness.md could not be written' <<<\"\$out\" && ! grep -q 'CLAUDE.harness.md already exists' <<<\"\$out\""
d=$(new); base_install "$d"; age "$d" "$S" '{}'; out=$(up "$d" --dry-run)
check "gate: a dry run judges what the upgrade would leave, so settings it would replace do not warn" "grep -q 'would replace $S' <<<\"\$out\" && ! grep -q 'PLAN GATE' <<<\"\$out\""
d=$(new); base_install "$d"; rm "$d/.claude/hooks/plan-gate.sh"; ln -s format.sh "$d/.claude/hooks/plan-gate.sh"; gate_run "$d"
check "gate: a hook that is not a normal file is named, and no settings copy is saved" "[ $rc -eq 0 ] && gate_last \"\$out\" && gate_says \"\$NOHOOK\" && ! gate_says 'does not run' && [ ! -e $d/$H ]"
d=$(new); base_install "$d"; : > "$d/.claude/hooks/plan-gate.sh"; gate_run "$d"
check "gate: an empty hook is named, and no settings copy is saved" "[ $rc -eq 0 ] && gate_last \"\$out\" && gate_says \"\$NOHOOK\" && [ ! -e $d/$H ]"
d=$(new); base_install "$d"; sed -i '1s/{/{"disableAllHooks": true,/' "$d/$S"; gate_run "$d"
check "gate: disableAllHooks is named" "gate_last \"\$out\" && gate_says 'Missing: \"disableAllHooks\" is true in $S, so no hook runs.' && ! gate_says 'does not run'"
for bad in '' '{"hooks":' '{} {}'; do
  d=$(new); base_install "$d"; printf '%s' "$bad" > "$d/$S"; gate_run "$d"
  check "gate: settings '$bad' are reported as not checked" "[ $rc -eq 0 ] && [ \"\$(gate_block \"\$out\")\" = \"\$UNSURE\" ] && [ ! -e $d/$H ]"
done
nj=$(new); ln -s /usr/bin/* /bin/* "$nj"/ 2>/dev/null; rm -f -- "${nj:?}/jq"
d=$(new); base_install "$d"; out=$(PATH="$nj" bash "$ROOT/install.sh" "$d" </dev/null 2>&1); rc=$?
check "gate: without jq the gate is not checked, never active" "[ $rc -eq 0 ] && gate_last \"\$out\" && [ \"\$(gate_block \"\$out\")\" = \"\$UNSURE\" ]"
rm -rf "$nj"
d=$(own_settings); printf '{"hooks":{"PreToolUse":[{"matcher":"\\u001b[31mODD","hooks":[{"type":"command","command":"ODD \\u001b]0;x"}]}]}}' > "$d/$S"; gate_run "$d"
check "gate: no text from the settings reaches the terminal" "gate_says \"\$OFF\" && ! grep -q -e ODD -e \$'\\e' <<<\"\$out\""
check "gate: the installer never says the sandbox is on" "! grep -qiE 'sandbox (is )?(on|active|enabled)' <<<\"\$out\""
d=$(new); out=$(bash "$ROOT/install.sh" --help "$d" </dev/null 2>&1); rc=$?
check "--help prints the usage, changes nothing and exits 0" "[ $rc -eq 0 ] && grep -q '^Usage: ./install.sh \\[--help' <<<\"\$out\" && [ -z \"\$(ls -A $d)\" ]"
gate_run --help "$d/not-there"
check "--help does not look at the target folder" "[ $rc -eq 0 ] && grep -q '^Usage:' <<<\"\$out\""

TPL='bash \"${CLAUDE_PROJECT_DIR}/.claude/hooks/plan-gate.sh\"'
gate_entry() { local m=""; [ "$1" = none ] || m="\"matcher\":$1,"; printf '{%s"hooks":[{"type":"command","command":"%s"%s}]}' "$m" "$2" "${3:+,$3}"; }
gate_with() { printf '{"hooks":{"PreToolUse":[%s]}}\n' "$(gate_entry "$@")" > "$d/$S"; rm -f "$d/$H"; gate_run --no-commit "$d"; }
gate_warns() { gate_with "$@"; [ $rc -eq 0 ] && gate_last "$out" && gate_says "$OFF" && [ -f "$d/$H" ]; }
gate_quiet() { gate_with "$@"; [ $rc -eq 0 ] && ! grep -q 'PLAN GATE' <<<"$out" && [ ! -e "$d/$H" ]; }
ALL='"Edit|Write"'
GOOD_CMDS=("$TPL" 'sh \"$CLAUDE_PROJECT_DIR/.claude/hooks/plan-gate.sh\"' 'bash \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/plan-gate.sh' 'bash \"${CLAUDE_PROJECT_DIR}\"/.claude/hooks/plan-gate.sh')
BAD_CMDS=('bash $CLAUDE_PROJECT_DIR/.claude/hooks/plan-gate.sh' '\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/plan-gate.sh' 'bash .claude/hooks/plan-gate.sh' '.claude/hooks/plan-gate.sh')
OTHER_CMDS=('echo .claude/hooks/plan-gate.sh' "$TPL || true" 'bash .claude/hooks/format.sh' 'bash /tmp/.claude/hooks/plan-gate.sh')
GOOD_FIELDS=('"onFailure":"block"' '"onFailure":"continue"' '"statusMessage":"checking"' '"shell":"bash"' '"timeout":10' '"async":false,"asyncRewake":false,"if":null')
BAD_FIELDS=('"async":true' '"asyncRewake":true' '"args":[]' '"shell":"powershell"' '"timeout":9' '"timeout":"600"' '"if":"Bash(git *)"' '"onFailure":"ignore"' '"once":true')
GOOD_MATCHERS=('"Edit|Write|NotebookEdit|MultiEdit"' '"Edit|Write"' '"Write|Edit"' '"Edit | Write|mcp__a__b"' '"*"' '""' '".*"' none)
BAD_MATCHERS=('"Edit"' '"Write"' '"Bash"' '"MultiEdit|NotebookEdit"' '"EditWrite"' '"Edit|Write|("' '"Edit|Write|mcp__.*"' '"Edit|Write|"' 7)
d="$(new)/a project"; mkdir "$d"; base_install "$d"; chmod 644 "$d/.claude/hooks/plan-gate.sh"
gate_expect() { local name="$1" got; shift; "$@"; got=$?; check "$name" "[ $got -eq 0 ]"; }
for c in "${GOOD_CMDS[@]}"; do gate_expect "gate: command $c is active" gate_quiet "$ALL" "$c"; done
for c in "${BAD_CMDS[@]}" "${OTHER_CMDS[@]}"; do gate_expect "gate: command $c warns" gate_warns "$ALL" "$c"; done
for f in "${GOOD_FIELDS[@]}"; do gate_expect "gate: a hook with $f is active" gate_quiet "$ALL" "$TPL" "$f"; done
for f in "${BAD_FIELDS[@]}"; do gate_expect "gate: a hook with $f warns" gate_warns "$ALL" "$TPL" "$f"; done
for m in "${GOOD_MATCHERS[@]}"; do gate_expect "gate: matcher $m is active" gate_quiet "$m" "$TPL"; done
for m in "${BAD_MATCHERS[@]}"; do gate_expect "gate: matcher $m warns" gate_warns "$m" "$TPL"; done

seed_rng 20261227
d=$(new); base_install "$d"; bad=0; on=0; off=0
for ((n = 0; n < 60; n++)); do
  pick "${GOOD_MATCHERS[@]}"; all=$PICK
  pick "${BAD_MATCHERS[@]}"; part=$PICK
  pick "${GOOD_CMDS[@]}"; good=$PICK
  pick "${BAD_CMDS[@]}" "${OTHER_CMDS[@]}"; other=$PICK
  pick '' "${GOOD_FIELDS[@]}"; fine=$PICK
  active=0; event=PreToolUse; disabled=""
  case $((RANDOM % 10)) in
    0|1) list=$(gate_entry "$all" "$good" "$fine"); active=1 ;;
    2) list="$(gate_entry '"Edit"' "$good" "$fine"),$(gate_entry '"Write"' "$good")"; active=1 ;;
    3) list=$(gate_entry "$part" "$good") ;;
    4) list=$(gate_entry "$all" "$other") ;;
    5) list=$(gate_entry "$all" "$good"); pick PostToolUse Stop; event=$PICK ;;
    6) list=$(gate_entry "$all" "$good"); disabled='"disableAllHooks":true,' ;;
    7) pick '"x"' 'null' '{}' '{"hooks":"x"}' '{"hooks":[1,null]}' '[]'; list=$PICK ;;
    8|9) pick "${BAD_FIELDS[@]}"; list=$(gate_entry "$all" "$good" "$PICK") ;;
  esac
  [ -n "$disabled" ] || { pick '' '"disableAllHooks":false,'; disabled=$PICK; }
  json="{$disabled\"hooks\":{\"$event\":[$list]}}"
  ((RANDOM % 8)) || { pick '[]' '"x"' '{"hooks":[]}' '{"hooks":"x"}' '{"hooks":{"PreToolUse":{}}}'; json=$PICK; active=0; }
  printf '%s\n' "$json" > "$d/$S"; printf '%s\n' "$json" > "$d/mine"; rm -f "$d/$H"
  gate_run --no-commit "$d"
  if [ $active = 1 ]; then on=$((on+1)); ! grep -q 'PLAN GATE' <<<"$out" && [ ! -e "$d/$H" ]
  else off=$((off+1)); gate_last "$out" && gate_says "$OFF" && [ -f "$d/$H" ]; fi && [ $rc -eq 0 ] && cmp -s "$d/mine" "$d/$S" || { bad=$((bad+1)); echo "  case $n expected active=$active: $json"; }
done
check "gate: property: the warning prints exactly when the gate is off and the settings never change (60 generated files, $on on, $off off)" "[ $bad -eq 0 ] && [ $on -gt 5 ] && [ $off -gt 5 ]"
fi
if in_part 2; then
# --- Base record: the installer notes what it wrote, so --upgrade can tell the owner's edits from old template text ---
d=$(repo); BASE=$(git -C "$d" rev-parse HEAD); printf "${ANS}\n" | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
nrep=$(cd "$ROOT/template" && find .claude .github/scripts .github/workflows/ci.yml .github/workflows/check.yml -type f | wc -l)
check "base: a fresh install writes the template CLAUDE.md and a manifest" "cmp -s $ROOT/template/CLAUDE.md $d/$BASEDIR/CLAUDE.md && [ -s $d/$BASEDIR/manifest.sha256 ]"
check "base: the manifest has one line per replace-set file, with the template hash, and not itself" "[ \"\$(wc -l < $d/$BASEDIR/manifest.sha256)\" = $nrep ] && grep -qx \"$(sha "$ROOT/template/.claude/agents/techmarine.md")  .claude/agents/techmarine.md\" $d/$BASEDIR/manifest.sha256 && grep -q '  .github/workflows/ci.yml\$' $d/$BASEDIR/manifest.sha256 && ! grep -q 'harness-base\\|  docs/' $d/$BASEDIR/manifest.sha256"
check "base: the base files are committed with the rest, nothing left over" "git -C $d ls-files | grep -q '^$BASEDIR/CLAUDE.md\$' && git -C $d ls-files | grep -q '^$BASEDIR/manifest.sha256\$' && [ -z \"\$(git -C $d status --porcelain)\" ]"
check "base: the first install makes at least five commits, each within the limit" "[ \"\$(git -C $d rev-list --count $BASE..HEAD)\" -ge 5 ] && (cd $d && bash $ROOT/template/.github/scripts/check-commit-size.sh $BASE HEAD >/dev/null 2>&1)"
d=$(new); echo '{"name":"x"}' > "$d/package.json"; mkdir -p "$d/.claude/agents"; echo custom > "$d/.claude/agents/techmarine.md"
printf 'Web\nSite\n\n\n\n\n' | bash "$ROOT/install.sh" --no-commit "$d" >/dev/null 2>&1
check "base: ci.yml is left out for Node, and a file the owner already had is not recorded" "! grep -q 'ci.yml' $d/$BASEDIR/manifest.sha256 && ! grep -q 'agents/techmarine.md' $d/$BASEDIR/manifest.sha256 && grep -q 'agents/justicar.md' $d/$BASEDIR/manifest.sha256"
d=$(new); printf "${ANS}" | bash "$ROOT/install.sh" --no-commit "$d" >/dev/null 2>&1; rm -rf "$d/$BASEDIR"
printf 'R\nR\n\n\n\n\n' | bash "$ROOT/install.sh" --reconfigure --no-commit "$d" >/dev/null 2>&1
check "base: --reconfigure alone does not write a base" "[ ! -e $d/$BASEDIR ]"
nb=$(new); for f in /usr/bin/* /bin/*; do case "${f##*/}" in sha256sum|shasum) ;; *) ln -sf "$f" "$nb/${f##*/}" ;; esac; done
d=$(new); out=$(printf "${ANS}" | PATH="$nb" /usr/bin/bash "$ROOT/install.sh" --no-commit "$d" 2>&1)
check "base: with no sha256 tool the base is skipped, the install works and says so" "[ -f $d/.claude/settings.json ] && [ ! -e $d/$BASEDIR ] && printf '%s' \"\$out\" | grep -q 'base record was not written'"
d=$(new); old_install "$d"; echo stale > "$d/.claude/agents/techmarine.md"; out=$(up "$d")
check "base: the base folder is not counted as the owner's files" "! printf '%s' \"\$out\" | grep -q '^Note:'"

# --- Upgrade reads the stack from the Project section, and falls back to file detection only without it ---
d=$(new); printf 'Py\nApp\nPython\n\n\n\n' | bash "$ROOT/install.sh" --no-commit "$d" >/dev/null 2>&1; rm -rf "$d/$BASEDIR"
sed -i 's/^## Project$/&\n```\n- Stack: Node\n```/' "$d/CLAUDE.md"
mkdir -p "$d/.github/workflows"; echo "old ci" > "$d/.github/workflows/ci.yml"; echo stale > "$d/.claude/agents/techmarine.md"
out=$(up "$d")
check "stack: a recorded Python stack (no package.json at the root) keeps ci.yml, and a fenced Stack line is ignored" "[ \"\$(cat $d/.github/workflows/ci.yml)\" = 'old ci' ] && cmp -s $ROOT/template/.claude/agents/techmarine.md $d/.claude/agents/techmarine.md && printf '%s' \"\$out\" | grep -q 'kept .github/workflows/ci.yml (Rust only, but you changed it)'"
d=$(new); old_install "$d"; echo '{"name":"x"}' > "$d/package.json"; echo "old ci" > "$d/.github/workflows/ci.yml"
up "$d" >/dev/null
check "stack: a recorded Rust stack wins over a package.json at the root" "cmp -s $ROOT/template/.github/workflows/ci.yml $d/.github/workflows/ci.yml"
d=$(new); old_install "$d"; sed -i '/^- Stack: /d' "$d/CLAUDE.md"; echo '{"name":"x"}' > "$d/package.json"; echo "old ci" > "$d/.github/workflows/ci.yml"
up "$d" >/dev/null
check "stack: with no Stack line it falls back to detection (Node, so ci.yml is kept)" "[ \"\$(cat $d/.github/workflows/ci.yml)\" = 'old ci' ]"

# --- Upgrade with a base: the owner's edits are kept, old template text is replaced ---
d=$(new); base_install "$d"
age "$d" .claude/agents/techmarine.md "old techmarine"
age "$d" .claude/agents/inquisitor.md "old reviewer"; echo "my edit" > "$d/.claude/agents/inquisitor.md"; rm "$d/.claude/agents/justicar.md"
rm "$d/.claude/agents/servitor.md"; sed -i '/  .claude\/agents\/servitor.md$/d' "$d/$BASEDIR/manifest.sha256"
echo "my evals" >> "$d/docs/evals.md"; cp "$d/docs/evals.md" "$d/evals.keep"
out=$(up "$d"); rc=$?; b=$(backup_of "$d"); inc="$b/incoming/.claude/agents/inquisitor.md"
check "base: a file the owner never edited is replaced, with a backup" "[ $rc -eq 0 ] && cmp -s $ROOT/template/.claude/agents/techmarine.md $d/.claude/agents/techmarine.md && [ \"\$(cat $b/.claude/agents/techmarine.md)\" = 'old techmarine' ]"
check "base: a file the owner edited is kept, and the new version is in backup/incoming" "[ \"\$(cat $d/.claude/agents/inquisitor.md)\" = 'my edit' ] && cmp -s $ROOT/template/.claude/agents/inquisitor.md $inc && printf '%s' \"\$out\" | grep -q 'kept .claude/agents/inquisitor.md (differs from the recorded base) ([0-9]* lines differ), new version in '"$inc""
check "base: a file the owner removed is not added back, and is reported" "[ ! -e $d/.claude/agents/justicar.md ] && printf '%s' \"\$out\" | grep -q 'left out .claude/agents/justicar.md (you removed it)'"
check "base: a file new to the template is added" "cmp -s $ROOT/template/.claude/agents/servitor.md $d/.claude/agents/servitor.md && printf '%s' \"\$out\" | grep -q '^  added .claude/agents/servitor.md'"
check "base: the summary counts replaced, added, kept and left out" "printf '%s' \"\$out\" | grep -q '^Upgrade: 1 replaced, 1 added, 1 kept (differ from the recorded base), 1 left out (you removed them), [0-9]* unchanged\\.\$'"
check "base: the manifest keeps the old lines for kept and removed files, and never the owner's hash" "grep -q '  .claude/agents/justicar.md\$' $d/$BASEDIR/manifest.sha256 && grep -qx \"$(printf 'old reviewer\n' | sha256sum | cut -d' ' -f1)  .claude/agents/inquisitor.md\" $d/$BASEDIR/manifest.sha256 && grep -qx \"$(sha "$ROOT/template/.claude/agents/techmarine.md")  .claude/agents/techmarine.md\" $d/$BASEDIR/manifest.sha256 && grep -qx \"$(sha "$ROOT/template/.claude/agents/servitor.md")  .claude/agents/servitor.md\" $d/$BASEDIR/manifest.sha256"
check "base: docs the owner edited are not touched" "cmp -s $d/docs/evals.md $d/evals.keep"
out2=$(up "$d"); rc=$?
check "base: a second upgrade still keeps the edit and leaves out the removal, exit 0" "[ $rc -eq 0 ] && [ \"\$(cat $d/.claude/agents/inquisitor.md)\" = 'my edit' ] && printf '%s' \"\$out2\" | grep -q 'kept .claude/agents/inquisitor.md' && printf '%s' \"\$out2\" | grep -q 'left out .claude/agents/justicar.md' && [ ! -e $d/.claude/agents/justicar.md ]"
d=$(new); base_install "$d"; echo "my edit" > "$d/.claude/agents/techmarine.md"; sed -i '/  .claude\/agents\/techmarine.md$/d' "$d/$BASEDIR/manifest.sha256"
out=$(up "$d")
check "base: an edited file with no manifest line is unknown, so it is kept" "[ \"\$(cat $d/.claude/agents/techmarine.md)\" = 'my edit' ] && printf '%s' \"\$out\" | grep -q 'kept .claude/agents/techmarine.md'"
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old techmarine"; echo "my edit" > "$d/.claude/agents/techmarine.md"; out=$(up "$d"); b=$(backup_of "$d")
check "base: only kept files: the backup holds the incoming copy and nothing else" "[ -n '$b' ] && [ -f $b/incoming/.claude/agents/techmarine.md ] && [ ! -e $b/.claude/agents/techmarine.md ]"
d=$(new); old_install "$d"; echo "old techmarine" > "$d/.claude/agents/techmarine.md"; echo "my edit" > "$d/.claude/agents/inquisitor.md"; rm "$d/.claude/hooks/format.sh"
out=$(up "$d"); rc=$?; b=$(backup_of "$d")
check "no base: differing files are replaced as before, with the warning, and a missing file is not added back" "[ $rc -eq 0 ] && cmp -s $ROOT/template/.claude/agents/inquisitor.md $d/.claude/agents/inquisitor.md && [ \"\$(cat $b/.claude/agents/inquisitor.md)\" = 'my edit' ] && [ ! -e $d/.claude/hooks/format.sh ] && printf '%s' \"\$out\" | grep -q 'your copy is in' && ! printf '%s' \"\$out\" | grep -q 'kept .claude'"
check "no base: a missing file is reported as not added, and the summary counts it" "printf '%s' \"\$out\" | grep -q '^  not added .claude/hooks/format.sh (missing, and with no recorded base' && printf '%s' \"\$out\" | grep -q '1 not added (missing)'"
check "no base: the missing file is recorded, so the next upgrade leaves it out instead of adding it" "grep -qx \"$(sha "$ROOT/template/.claude/hooks/format.sh")  .claude/hooks/format.sh\" $d/$BASEDIR/manifest.sha256"
out2=$(up "$d"); rc=$?
check "no base: a second upgrade still does not add the file back" "[ $rc -eq 0 ] && [ ! -e $d/.claude/hooks/format.sh ] && printf '%s' \"\$out2\" | grep -q 'left out .claude/hooks/format.sh (you removed it)'"
d=$(new); old_install "$d"; rm "$d/.claude/skills/plan-approval/check-owners.sh" "$d/.claude/hooks/format.sh"; out=$(up "$d"); b=$(backup_of "$d")
check "no base: a missing file the pre-base template never had is new, so it is added" "cmp -s $ROOT/template/.claude/skills/plan-approval/check-owners.sh $d/.claude/skills/plan-approval/check-owners.sh && printf '%s' \"\$out\" | grep -q '^  added .claude/skills/plan-approval/check-owners.sh' && ! printf '%s' \"\$out\" | grep -q 'not added .claude/skills/plan-approval/check-owners.sh'"
check "no base: the template copy of a file not added goes to the backup's incoming folder, and the message names it" "cmp -s $ROOT/template/.claude/hooks/format.sh $b/incoming/.claude/hooks/format.sh && printf '%s' \"\$out\" | grep -qF \"incoming/.claude/hooks/format.sh if you want it\""
check "no base: the first upgrade creates the base from the new template files" "cmp -s $ROOT/template/CLAUDE.md $d/$BASEDIR/CLAUDE.md && grep -qx \"$(sha "$ROOT/template/.claude/agents/techmarine.md")  .claude/agents/techmarine.md\" $d/$BASEDIR/manifest.sha256 && [ \"\$(wc -l < $d/$BASEDIR/manifest.sha256)\" = $nrep ]"
d=$(new); old_install "$d"; out=$(up "$d")
check "no base and nothing to replace: the base is still created, and it is said" "[ -f $d/$BASEDIR/manifest.sha256 ] && printf '%s' \"\$out\" | grep -q 'wrote $BASEDIR/manifest.sha256'"
d=$(new); old_install "$d"; mv "$d/.claude/agents/servitor.md" "$d/.claude/agents/reader.md"; out=$(up "$d")
check "no base: a renamed agent is added under its new name and the old file is left in place" "cmp -s $ROOT/template/.claude/agents/servitor.md $d/.claude/agents/servitor.md && [ -f $d/.claude/agents/reader.md ] && printf '%s' \"\$out\" | grep -q '^  added .claude/agents/servitor.md'"

# --- Upgrade writes are atomic, checked first, and a failure says where the old files are ---
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old techmarine"; rm -rf "$d/docs"; echo "i am a file" > "$d/docs"
out=$(up "$d"); rc=$?
check "apply: a parent folder that is a regular file stops the upgrade before any change" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'docs is a file' && [ \"\$(cat $d/.claude/agents/techmarine.md)\" = 'old techmarine' ] && [ ! -e $d/.harness-backup ]"
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old techmarine"; age "$d" .claude/agents/commissar.md "old reviewer"
w=$(new); printf '#!/bin/sh\nfor last; do :; done\ncase "$last" in *commissar.md) echo "injected failure" >&2; exit 1;; esac\nexec %s "$@"\n' "$(command -v mv)" > "$w/mv"; chmod +x "$w/mv"
out=$(env -u CLAUDECODE PATH="$w:$PATH" bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1); rc=$?; b=$(backup_of "$d")
check "apply: a write that fails says the upgrade stopped, names the backup and removes its temp files" "[ $rc -ne 0 ] && printf '%s' \"\$out\" | grep -qF 'Upgrade stopped part way. Your old files are in $b. Restore from there.' && [ -z \"\$(find $d -name '*.harness-tmp.*')\" ] && [ \"\$(cat $b/.claude/agents/commissar.md)\" = 'old reviewer' ]"
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old techmarine"; ln "$d/.claude/agents/techmarine.md" "$d/linked.txt"
up "$d" >/dev/null
check "apply: a replaced file is a new file (mv over it), not written through a hard link" "[ \"\$(cat $d/linked.txt)\" = 'old techmarine' ] && cmp -s $ROOT/template/.claude/agents/techmarine.md $d/.claude/agents/techmarine.md && [ -z \"\$(find $d -name '*.harness-tmp.*')\" ]"

# --- Upgrade: CLAUDE.md is merged line by line against the base, and never edited without one ---
GRAMLINE='- Logic lives in `crates/domain`. The Worker and API only validate and map.'
d=$(new); base_install "$d"
sed -i "s|^- Logic lives in the domain crate.*|$GRAMLINE|" "$d/CLAUDE.md"; sed -i '/^- Never post to a real external account/d' "$d/CLAUDE.md"
both "$d" "/^$PROPLINE/d"; sed -i '/^- Show proof at each step/a - an old rule only the old template had' "$d/$BASEDIR/CLAUDE.md" "$d/CLAUDE.md"; cp "$d/CLAUDE.md" "$d/claude.orig"
out=$(up "$d")
check "three-way: every owner line is still there, in order" "subseq $d/claude.orig $d/CLAUDE.md"
check "three-way: a line the owner reworded is not added again, and the new template line is" "[ \"\$(grep -c 'Logic lives' $d/CLAUDE.md)\" = 1 ] && grep -qxF -- \"\$GRAMLINE\" $d/CLAUDE.md && grep -q '^$PROPLINE' $d/CLAUDE.md && [ \"\$(printf '%s' \"\$out\" | grep -c '^  added to CLAUDE.md:')\" = 1 ]"
check "three-way: a template line the owner deleted is not put back" "! grep -q 'Never post to a real external account' $d/CLAUDE.md"
check "three-way: a line removed from the template is not removed from the owner's file" "grep -q 'an old rule only the old template had' $d/CLAUDE.md"
check "three-way: the base is now the new template, so the next upgrade is quiet" "cmp -s $ROOT/template/CLAUDE.md $d/$BASEDIR/CLAUDE.md && up $d | grep -q 'Already up to date'"
d=$(new); base_install "$d"; sed -i 's/^## Never (rules.*/## Never do/' "$d/CLAUDE.md"; cp "$d/CLAUDE.md" "$d/claude.orig"
out=$(up "$d")
check "three-way: renamed section: every owner line is still there, in order" "subseq $d/claude.orig $d/CLAUDE.md"
check "three-way: a renamed section is appended whole and the user is told" "grep -q '^## Never (rules, because' $d/CLAUDE.md && grep -q '^## Never do\$' $d/CLAUDE.md && printf '%s' \"\$out\" | grep -q '^  note: .*## Never (rules, because.*not in your CLAUDE.md'"
d=$(new); base_install "$d"; PAR='- Linter on every edit'
both "$d" '/^  `cargo fmt --all --check`/d'; cp "$d/CLAUDE.md" "$d/claude.orig"; up "$d" >/dev/null
check "three-way: indented line after its parent: every owner line is still there, in order" "subseq $d/claude.orig $d/CLAUDE.md"
check "three-way: a new indented line goes right after its unchanged parent" "[ \"\$(grep -n '^  \`cargo fmt' $d/CLAUDE.md | cut -d: -f1)\" = \"\$(( \$(grep -n '^$PAR' $d/CLAUDE.md | cut -d: -f1) + 1 ))\" ]"
d=$(new); base_install "$d"; both "$d" '/^- Linter on every edit/,/^  `cargo fmt/d'; cp "$d/CLAUDE.md" "$d/claude.orig"; up "$d" >/dev/null
check "three-way: parent and child added together: every owner line is still there, in order" "subseq $d/claude.orig $d/CLAUDE.md"
check "three-way: a new parent line and its indented line are added together, in order" "grep -A1 '^$PAR' $d/CLAUDE.md | tail -1 | grep -q '^  .cargo fmt --all --check'"
d=$(new); base_install "$d"; both "$d" '/^  `cargo fmt --all --check`/d'; sed -i 's/^- Linter on every edit/- Lint on every edit/' "$d/CLAUDE.md"; cp "$d/CLAUDE.md" "$d/claude.orig"; up "$d" >/dev/null
check "three-way: reworded parent: every owner line is still there, in order" "subseq $d/claude.orig $d/CLAUDE.md"
check "three-way: an indented line whose parent the owner reworded goes at the section end" "[ \"\$(grep -c 'cargo fmt --all --check' $d/CLAUDE.md)\" = 1 ] && [ \"\$(grep -n 'cargo fmt --all --check' $d/CLAUDE.md | cut -d: -f1)\" = \"\$(( \$(grep -n '^## Never' $d/CLAUDE.md | cut -d: -f1) - 2 ))\" ]"
d=$(new); base_install "$d"; both "$d" "/^$PROPLINE/d"; ln "$d/CLAUDE.md" "$d/claude.link"; cp "$d/CLAUDE.md" "$d/claude.orig"; up "$d" >/dev/null
check "three-way: hard link case: every owner line is still there, in order" "subseq $d/claude.orig $d/CLAUDE.md"
check "three-way: the merged CLAUDE.md is a new file (mv over it), a hard link keeps the old text" "! grep -q '^$PROPLINE' $d/claude.link && grep -q '^$PROPLINE' $d/CLAUDE.md && [ -z \"\$(find $d -name '*.harness-tmp.*')\" ]"

# No base (a project installed before the base existed): CLAUDE.md is not edited, the template is saved beside it
d=$(new); old_install "$d"; sed -i "/^$PROPLINE/d" "$d/CLAUDE.md"; cp "$d/CLAUDE.md" "$d/claude.keep"
out=$(up "$d"); rc=$?
check "no base: CLAUDE.md is untouched, the template is saved as CLAUDE.harness.md and the user is told how to compare" "[ $rc -eq 0 ] && cmp -s $d/claude.keep $d/CLAUDE.md && cmp -s $ROOT/template/CLAUDE.md $d/CLAUDE.harness.md && printf '%s' \"\$out\" | grep -qF 'CLAUDE.md has no recorded base, so it was not changed. Compare it with CLAUDE.harness.md by hand (diff CLAUDE.md CLAUDE.harness.md).'"
out=$(up "$d")
check "no base: the second run does not put back a line the base already knew about" "! grep -q '^$PROPLINE' $d/CLAUDE.md && printf '%s' \"\$out\" | grep -q 'Already up to date' && ! printf '%s' \"\$out\" | grep -q 'no recorded base'"
G4=$(new); cp "$ROOT/install.sh" "$G4/"; cp -R "$ROOT/template" "$G4/template"; sed -i 's/^- Never add a dependency.*/&\n- a rule from a newer template/' "$G4/template/CLAUDE.md"
out=$(env -u CLAUDECODE bash "$G4/install.sh" --upgrade "$d" </dev/null 2>&1)
check "no base: once the base exists, a later upgrade merges what is new in the template" "grep -q '^- a rule from a newer template\$' $d/CLAUDE.md && grep -q '^- a rule from a newer template\$' $d/$BASEDIR/CLAUDE.md"
d=$(new); old_install "$d"; echo "my own" > "$d/CLAUDE.harness.md"; out=$(up "$d")
check "no base: an existing CLAUDE.harness.md is not overwritten, and that is said" "[ \"\$(cat $d/CLAUDE.harness.md)\" = 'my own' ] && printf '%s' \"\$out\" | grep -q 'CLAUDE.harness.md already exists'"
d=$(old_repo); out=$(upc "$d")
check "no base: CLAUDE.harness.md is not committed (and is ignored through info/exclude), the base files are" "[ -f $d/CLAUDE.harness.md ] && ! git -C $d status --porcelain | grep -q CLAUDE.harness.md && ! git -C $d ls-files | grep -q CLAUDE.harness.md && git -C $d ls-files | grep -q '^$BASEDIR/manifest.sha256\$'"

# --- Upgrade: git hardening ---
d=$(base_repo); age "$d" .claude/agents/techmarine.md stale; git -C "$d" commit -qam stale; echo garbage > "$d/.git/HEAD"
out=$(upc "$d"); rc=$?
check "git: when git status itself fails the upgrade refuses and changes nothing" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qi 'could not read the git status' && [ \"\$(cat $d/.claude/agents/techmarine.md)\" = stale ] && [ ! -e $d/.harness-backup ]"
p="$(new)/$(printf 'a\033b\302\205c\342\200\256d')"; mkdir -p "$p"; git init -q "$p"; mkdir "$p/pkg"; base_install "$p/pkg"; echo garbage > "$p/.git/HEAD"
out=$(upc "$p/pkg"); rc=$?; pc=$(printf '%s' "$p/.git" | tr -d '\033' | sed -e "s/$(printf '\302\205')//" -e "s/$(printf '\342\200\256')//")
check "git: a parent folder name with ESC, C1 or bidi characters is named in the refusal message without them" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qi 'could not read the git status' && ! printf '%s' \"\$out\" | grep -i 'could not read the git status' | grep -q \"\$(printf '\\033')\" && printf '%s' \"\$out\" | grep -qF \"it has a .git at $pc but\""
r=$(repo); mkdir -p "$r/pkg"; base_install "$r/pkg"; age "$r/pkg" .claude/agents/techmarine.md stale; echo garbage > "$r/.git/HEAD"
out=$(upc "$r/pkg"); rc=$?
check "git: an upgrade in a subfolder of a repo whose .git git cannot use is refused and nothing changes" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qi 'could not read the git status' && printf '%s' \"\$out\" | grep -qF \"it has a .git at $r/.git but\" && [ \"\$(cat $r/pkg/.claude/agents/techmarine.md)\" = stale ] && [ ! -e $r/pkg/.harness-backup ]"
r=$(repo); mkdir -p "$r/pkg"; base_install "$r/pkg"; setstack "$r/pkg" Go; echo garbage > "$r/.git/HEAD"
out=$(upc "$r/pkg")
check "rust-only: the Rust-only file there is kept" "printf '%s' \"\$out\" | grep -qF 'kept rust-toolchain.toml (Rust only, uncommitted changes)' && cmp -s $ROOT/template/rust-toolchain.toml $r/pkg/rust-toolchain.toml"
d=$(new); base_install "$d"; sed -i "s/^- Stack: .*/- Stack: $(printf '\001\002\033')/" "$d/CLAUDE.md"; echo "my deny" > "$d/deny.toml"; out=$(up "$d")
check "rust-only: a Stack line made only of control characters counts as no Stack line" "! printf '%s' \"\$out\" | grep -q 'from the Project section' && ! printf '%s' \"\$out\" | grep -q 'kept .*Rust only' && [ \"\$(cat $d/deny.toml)\" = 'my deny' ]"

seed_rng 20260215; pool=('```' '## Project' '## Other' '- Stack: Go' '- Stack: Bash, Python  ' '- Stack: ' '- Stack: Rust' '- The commands above override the default Rust commands.' 'text' ''); bad=0; nset=0; nrec=0
old_set() { awk '{ sub(/\r$/, "") } /^```/ { f = !f } !f && /^## / { insec = (!seen && $0 == "## Project"); if (insec) seen = 1 } !f && insec && /^- The commands above override the default/ { m = 1 } END { exit !(seen && m) }' "$1"; }
old_stack() { awk '{ sub(/\r$/, "") } /^```/ { f = !f } !f && /^## / { insec = (!seen && $0 == "## Project"); if (insec) seen = 1; next } !f && insec && /^- Stack:/ { sub(/^- Stack:[ \t]*/, ""); sub(/[ \t]+$/, ""); print; exit }' "$1" | tr -d '\000-\011\013-\037\177'; }
for ((n=0;n<25;n++)); do
  d=$(new); cr=''; [ $((RANDOM % 2)) = 0 ] || cr=$'\r'; : > "$d/CLAUDE.md"
  for ((i=0, len=RANDOM%12; i<len; i++)); do printf '%s%s\n' "${pool[RANDOM % ${#pool[@]}]}" "$cr" >> "$d/CLAUDE.md"; done
  out=$(env -u CLAUDECODE bash "$ROOT/install.sh" --no-commit "$d" </dev/null 2>&1); want="Stack: Rust"
  if old_set "$d/CLAUDE.md"; then
    nset=$((nset+1)); printf '%s' "$out" | grep -q 'Already set up' || bad=$((bad+1)); rec=$(old_stack "$d/CLAUDE.md")
    [ -z "$rec" ] || { nrec=$((nrec+1)); want="Stack: $rec (from the Project section of CLAUDE.md)"; }
  else ! printf '%s' "$out" | grep -q 'Already set up' || bad=$((bad+1)); fi
  printf '%s\n' "$out" | grep -qxF "  $want" || bad=$((bad+1))
done
check "git: property: set-up result and recorded stack equal the old awk's output over seeded CLAUDE.md files (25 cases, $nset set up, $nrec with a stack)" "[ $bad -eq 0 ] && [ $nset -gt 0 ] && [ $nrec -gt 0 ]"

seed_rng 20260216; bad=0; nref=0
for ((n=0;n<15;n++)); do
  depth=$((RANDOM % 5)); lvl=$((RANDOM % (depth + 2))); root=$(new); t=$root; dirs=("$root")
  for ((i=0;i<depth;i++)); do t="$t/l$i"; dirs+=("$t"); done
  mkdir -p "$t"; base_install "$t"; age "$t" .claude/agents/techmarine.md stale
  if [ $lvl -le $depth ]; then if [ $((RANDOM % 2)) = 0 ]; then echo garbage > "${dirs[lvl]}/.git"; else mkdir "${dirs[lvl]}/.git"; fi; fi
  out=$(upc "$t"); rc=$?
  if [ $lvl -le $depth ]; then nref=$((nref+1)); { [ $rc -eq 1 ] && printf '%s' "$out" | grep -qi 'could not read the git status' && [ "$(cat "$t/.claude/agents/techmarine.md")" = stale ]; } || bad=$((bad+1))
  else { [ $rc -eq 0 ] && ! printf '%s' "$out" | grep -qi 'could not read the git status'; } || bad=$((bad+1)); fi
done
check "git: property: an upgrade is refused exactly when a .git sits at or above the target and git cannot use it (15 seeded cases, depth 0 to 4, $nref refused)" "[ $bad -eq 0 ] && [ $nref -gt 0 ] && [ $nref -lt 15 ]"
t="$(new)/pkg"; mkdir -p "$t"; base_install "$t"; ln -s /nonexistent-dangling-target "$t/.git"
out=$(upc "$t"); rc=$?
check "git: a dangling .git symlink at the target is refused and the message names it" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qi 'could not read the git status' && printf '%s' \"\$out\" | grep -qF \"it has a .git at $t/.git but\""
r="$(new)"; p="$r/par"$'\n'; mkdir -p "$p/pkg" "$p/.git"; base_install "$p/pkg"
out=$(upc "$p/pkg"); rc=$?
check "git: a parent folder whose name ends in a newline and holds a broken .git is refused" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qF \"it has a .git at $r/par/.git but\""
r="$(new)"; t="$r/l0"$'\n'; mkdir -p "$t"; base_install "$t"; mkdir "$t/.git"
out=$(upc "$t"); rc=$?
check "git: a target whose own name ends in a newline and holds a broken .git is refused" "[ $rc -eq 1 ] && [ -d \"\$t/.claude\" ] && [ ! -e $r/l0/.claude ] && printf '%s' \"\$out\" | grep -qF \"it has a .git at $r/l0/.git but\""
r="$(new)"; mkdir -p "$r/real/pkg" "$r/real/.git"; base_install "$r/real/pkg"; ln -s real "$r/link"
out=$(upc "$r/link/pkg"); rc=$?
check "git: a broken .git above the physical target but not above its symlinked path is refused" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qF \"it has a .git at $(cd -P "$r/real" && pwd)/.git but\""
seed_rng 20260219; bad=0; nref=0
for ((n=0;n<20;n++)); do
  depth=$((RANDOM % 5)); lvl=$((RANDOM % (depth + 2))); nl=$((RANDOM % (depth + 1))); kind=$((RANDOM % 3)); t=$(new); dirs=("$t")
  if [ $((n % 4)) = 0 ]; then depth=$((2 + RANDOM % 3)); nl=$((RANDOM % (depth - 1))); lvl=$((nl + 1)); fi
  for ((i=0;i<depth;i++)); do if [ $i = $nl ]; then t="$t/l$i"$'\n'; else t="$t/l$i"; fi; dirs+=("$t"); done
  mkdir -p "$t"; base_install "$t"
  if [ $lvl -le $depth ]; then case $kind in 0) ln -s /nonexistent-dangling-target "${dirs[lvl]}/.git" ;; 1) echo garbage > "${dirs[lvl]}/.git" ;; *) mkdir "${dirs[lvl]}/.git" ;; esac; fi
  out=$(upc "$t"); rc=$?
  if [ $lvl -le $depth ]; then nref=$((nref+1)); { [ $rc -eq 1 ] && printf '%s' "$out" | grep -qi 'could not read the git status'; } || bad=$((bad+1))
  else { [ $rc -eq 0 ] && ! printf '%s' "$out" | grep -qi 'could not read the git status'; } || bad=$((bad+1)); fi
done
check "git: property: a dangling .git symlink or a newline-ending parent name at any level is refused exactly when a .git sits at or above the target (20 seeded cases, depth 0 to 4, $nref refused)" "[ $bad -eq 0 ] && [ $nref -gt 0 ] && [ $nref -lt 20 ]"
d=$(old_repo); git -C "$d" rm -q --cached .claude/agents/techmarine.md; git -C "$d" commit -qm untrack; echo stale > "$d/.claude/agents/techmarine.md"
out=$(upc "$d"); rc=$?; b=$(backup_of "$d")
check "git: an untracked harness file does not block, it is backed up and replaced" "[ $rc -eq 0 ] && cmp -s $ROOT/template/.claude/agents/techmarine.md $d/.claude/agents/techmarine.md && [ \"\$(cat $b/.claude/agents/techmarine.md)\" = stale ]"
d=$(old_repo); echo stale > "$d/.claude/agents/techmarine.md"; git -C "$d" commit -qam stale; echo "git ignore me" > "$d/.git/info/exclude"
out=$(upc "$d"); ex=$(git -C "$d" rev-parse --git-path info/exclude); case "$ex" in /*) ;; *) ex="$d/$ex" ;; esac; out2=$(upc "$d")
check "git: .harness-backup/ goes into info/exclude once, with a .gitignore inside, and is said" "[ \"\$(grep -cx '.harness-backup/' $ex)\" = 1 ] && grep -q 'git ignore me' $ex && printf '%s' \"\$out\" | grep -q 'info/exclude' && [ \"\$(cat $d/.harness-backup/.gitignore)\" = '*' ] && ! git -C $d status --porcelain | grep -q harness-backup && [ -z \"\$(git -C $d status --porcelain | grep -v CLAUDE.harness.md)\" ]"
r=$(repo); mkdir -p "$r/pkg/app"; printf "$UPANS" | bash "$ROOT/install.sh" --commit "$r/pkg/app" >/dev/null 2>&1; git -C "$r" rm -rqf pkg/app/.claude/harness-base; git -C "$r" commit -qm strip
echo stale > "$r/pkg/app/.claude/agents/techmarine.md"; git -C "$r" commit -qam stale; echo mine > "$r/mine.txt"; BASE=$(git -C "$r" rev-parse HEAD)
out=$(upc "$r/pkg/app"); rc=$?
check "git: a target below the top of the repo upgrades and commits under its own prefix" "[ $rc -eq 0 ] && git -C $r diff --name-only $BASE HEAD | grep -q '^pkg/app/.claude/agents/techmarine.md\$' && git -C $r diff --name-only $BASE HEAD | grep -q '^pkg/app/.claude/harness-base/manifest.sha256\$' && ! git -C $r diff --name-only $BASE HEAD | grep -q mine.txt && printf '%s' \"\$out\" | grep -q '^Committed'"
d=$(old_repo); echo stale > "$d/.claude/agents/techmarine.md"; git -C "$d" commit -qam stale; c0=$(git -C "$d" rev-list --count HEAD); of=$(mktemp)
{ for i in $(seq 1 100); do grep -q '^Upgrade: ' "$of" && break; sleep 0.1; done; sleep 1; echo "token ghp_abcdefghijklmnopqrstuvwxyz0123456789AB" >> "$d/.claude/agents/techmarine.md"; echo; } | env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade "$d" > "$of" 2>&1
check "git: a file edited while the commit prompt waited is scanned again, and nothing is committed" "grep -q 'looks like it holds a secret' $of && [ \"\$(git -C $d rev-list --count HEAD)\" = $c0 ] && [ -z \"\$(git -C $d diff --cached --name-only)\" ]"

# --- Upgrade: a replaced or kept settings.json that has deny rules the template lacks ---
DENYJSON='{"permissions":{"deny":[
  "Read(.env)",
  "Bash(rm -rf *)"
]}}'
d=$(new); base_install "$d"; age "$d" .claude/settings.json "$DENYJSON"; out=$(up "$d"); b=$(backup_of "$d")
check "deny: a replaced settings.json with a deny rule the template lacks gets a warning naming the file and the backup" "printf '%s' \"\$out\" | grep -q 'Warning: .claude/settings.json has deny rules' && printf '%s' \"\$out\" | grep -qF 'Bash(rm -rf *)' && printf '%s' \"\$out\" | grep -qF '$b/.claude/settings.json' && ! printf '%s' \"\$out\" | grep -qF 'Read(.env)\"'"
d=$(new); base_install "$d"; age "$d" .claude/settings.json '{"old":1}'; printf '%s\n' "$DENYJSON" > "$d/.claude/settings.json"; out=$(up "$d"); b=$(backup_of "$d")
check "deny: a kept settings.json gets the warning too" "grep -qF 'Bash(rm -rf *)' $d/.claude/settings.json && printf '%s' \"\$out\" | grep -q 'Warning: .claude/settings.json has deny rules' && printf '%s' \"\$out\" | grep -qF '$b/incoming/.claude/settings.json'"
d=$(new); base_install "$d"; age "$d" .claude/settings.json '{"permissions":{"deny":["Read(.env)"]}}'; out=$(up "$d")
check "deny: no warning when every deny rule is in the new template" "cmp -s $ROOT/template/.claude/settings.json $d/.claude/settings.json && ! printf '%s' \"\$out\" | grep -q 'Warning: .claude/settings.json'"
MARKERJSON='{"permissions":{"deny":["Read(.env)","Edit(/docs/plan/APPROVED)"]}}'
d=$(new); base_install "$d"; age "$d" .claude/settings.json "$MARKERJSON"; out=$(up "$d"); b=$(backup_of "$d")
check "deny: an unmodified old settings.json with the marker in deny is replaced, backed up, and the warning names the marker" "cmp -s $ROOT/template/.claude/settings.json $d/.claude/settings.json && grep -qF 'Edit(/docs/plan/APPROVED)' $b/.claude/settings.json && printf '%s' \"\$out\" | grep -qF 'Edit(/docs/plan/APPROVED)' && printf '%s' \"\$out\" | grep -qF 'moved from deny to ask on purpose' && ! printf '%s' \"\$out\" | grep -qF 'still denies'"
d=$(new); base_install "$d"; age "$d" .claude/settings.json '{"old":1}'; printf '%s\n' "$MARKERJSON" > "$d/.claude/settings.json"; cp "$d/.claude/settings.json" "$d/mine.json"; out=$(up "$d"); b=$(backup_of "$d")
check "deny: an owner-modified settings.json with the marker in deny is kept, the new one is in incoming/, and the warning names the marker" "cmp -s $d/mine.json $d/.claude/settings.json && cmp -s $ROOT/template/.claude/settings.json $b/incoming/.claude/settings.json && printf '%s' \"\$out\" | grep -qF 'Edit(/docs/plan/APPROVED)' && printf '%s' \"\$out\" | grep -qF 'Your kept settings.json still denies Edit(/docs/plan/APPROVED). Move it to permissions.ask, as in '$b'/incoming/.claude/settings.json.' && ! printf '%s' \"\$out\" | grep -qF 'moved from deny to ask on purpose'"

# --- an empty or truncated base never makes the merge drop owner lines ---
d=$(new); base_install "$d"; sed -i "/^$PROPLINE/d" "$d/CLAUDE.md"; printf 'my own rule\n' >> "$d/CLAUDE.md"; : > "$d/$BASEDIR/CLAUDE.md"; cp "$d/CLAUDE.md" "$d/claude.orig"
out=$(up "$d"); rc=$?
check "empty base: counts as no base, CLAUDE.md is untouched and the owner lines are all there" "[ $rc -eq 0 ] && cmp -s $d/claude.orig $d/CLAUDE.md && printf '%s' \"\$out\" | grep -q 'no recorded base'"
check "empty base: the base is rewritten from the template, so the next upgrade merges normally" "cmp -s $ROOT/template/CLAUDE.md $d/$BASEDIR/CLAUDE.md"
d=$(new); base_install "$d"; sed -i "/^$PROPLINE/d" "$d/CLAUDE.md"; printf 'my own rule\n' >> "$d/CLAUDE.md"; head -8 "$ROOT/template/CLAUDE.md" > "$d/$BASEDIR/CLAUDE.md"; cp "$d/CLAUDE.md" "$d/claude.orig"
out=$(up "$d"); rc=$?
check "truncated base: every owner line is still there, in order, and the upgrade works" "[ $rc -eq 0 ] && subseq $d/claude.orig $d/CLAUDE.md && grep -q '^my own rule\$' $d/CLAUDE.md && grep -q '^$PROPLINE' $d/CLAUDE.md"
# A merge that would lose an owner line is refused, and CLAUDE.md stays as it was
d=$(new); base_install "$d"; both "$d" "/^$PROPLINE/d"; cp "$d/CLAUDE.md" "$d/claude.orig"
w=$(new); printf '#!/bin/sh\ncase "$*" in *bset*) /usr/bin/awk "$@" | sed 5d ;; *) exec /usr/bin/awk "$@" ;; esac\n' > "$w/awk"; chmod +x "$w/awk"
out=$(env -u CLAUDECODE PATH="$w:$PATH" bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1); rc=$?
check "a merge that would lose an owner line is refused: exit 1, CLAUDE.md as it was, and it says so" "[ $rc -eq 1 ] && cmp -s $d/claude.orig $d/CLAUDE.md && printf '%s' \"\$out\" | grep -q 'would have lost some of your lines, so CLAUDE.md was not changed' && [ ! -e $d/.harness-backup ]"

# --- a line the template reworded ---
OLDC='- Commits of 400 lines or fewer. Methods under 100 lines.'; NEWC='- Commits of 300 lines or fewer. Methods under 80 lines.'
# tmpl <sed expr>: a copy of the installer with a changed template, in $G
tmpl() { G=$(new); cp "$ROOT/install.sh" "$G/"; cp -R "$ROOT/template" "$G/template"; sed -i "$1" "$G/template/CLAUDE.md"; }
upg() { env -u CLAUDECODE bash "$G/install.sh" --upgrade "$1" </dev/null 2>&1; }
lineno() { grep -nxF -- "$2" "$1" | head -1 | cut -d: -f1; }
tmpl "s|^$OLDC\$|$NEWC|"
d=$(new); base_install "$d"; cp "$d/CLAUDE.md" "$d/claude.orig"; n0=$(lineno "$d/CLAUDE.md" "$OLDC"); grep -vxF -- "$OLDC" "$d/claude.orig" > "$d/claude.rest"
out=$(upg "$d"); rc=$?
check "reword: an unchanged line is replaced in place, not duplicated" "[ $rc -eq 0 ] && [ \"\$(lineno $d/CLAUDE.md '$NEWC')\" = $n0 ] && ! grep -qF -- '$OLDC' $d/CLAUDE.md && [ \"\$(grep -cF -- '$NEWC' $d/CLAUDE.md)\" = 1 ]"
check "reword: every other owner line is still there, in order, and the replacement is reported" "subseq $d/claude.rest $d/CLAUDE.md && printf '%s' \"\$out\" | grep -qF 'note: reworded in the template, replaced your unchanged line' && ! printf '%s' \"\$out\" | grep -q 'no longer has'"
out2=$(upg "$d")
check "reword: the base moved on, so the next upgrade is quiet" "printf '%s' \"\$out2\" | grep -q 'Already up to date' && [ \"\$(grep -cF -- '$NEWC' $d/CLAUDE.md)\" = 1 ]"
d=$(new); base_install "$d"; sed -i 's/$/\r/' "$d/CLAUDE.md"; upg "$d" >/dev/null
check "reword: a CRLF CLAUDE.md stays CRLF with the line replaced" "grep -qF -- '$NEWC' $d/CLAUDE.md && [ \"\$(grep -vc \$'\\r\$' $d/CLAUDE.md)\" = 0 ] && ! grep -qF -- '$OLDC' $d/CLAUDE.md"
d=$(new); base_install "$d"; EDC='- Commits of 250 lines or fewer. Methods under 100 lines.'; sed -i "s|^$OLDC\$|$EDC|" "$d/CLAUDE.md"; cp "$d/CLAUDE.md" "$d/claude.orig"
out=$(upg "$d"); rc=$?
check "reword: a line the owner edited is kept, the new line is added once, and the note says so" "[ $rc -eq 0 ] && subseq $d/claude.orig $d/CLAUDE.md && grep -qxF -- '$EDC' $d/CLAUDE.md && [ \"\$(grep -cxF -- '$NEWC' $d/CLAUDE.md)\" = 1 ] && printf '%s' \"\$out\" | grep -qF 'the template no longer has: $OLDC (you still have it)'"
# a reword that cannot be paired (one line gone, two new): nothing is replaced, the note is printed
tmpl "s|^$OLDC\$|$NEWC\n- a second new line|"
d=$(new); base_install "$d"; cp "$d/CLAUDE.md" "$d/claude.orig"; out=$(upg "$d")
check "reword: one line gone and two new has no safe pairing: the owner line stays, both new lines are added, note printed" "subseq $d/claude.orig $d/CLAUDE.md && grep -qxF -- '$OLDC' $d/CLAUDE.md && grep -qxF -- '$NEWC' $d/CLAUDE.md && grep -qx -- '- a second new line' $d/CLAUDE.md && printf '%s' \"\$out\" | grep -qF 'the template no longer has: $OLDC (you still have it)'"
# a line that moved to another section
MOVED='- Show proof at each step: test summaries, and screenshots for UI.'
tmpl "/^$MOVED\$/d; s|^- Never add a dependency.*|&\n$MOVED|"
d=$(new); base_install "$d"; cp "$d/CLAUDE.md" "$d/claude.orig"; out=$(upg "$d"); rc=$?
check "reword: a line moved to another section is kept where it was, added once in its new section, and noted" "[ $rc -eq 0 ] && subseq $d/claude.orig $d/CLAUDE.md && [ \"\$(grep -cxF -- '$MOVED' $d/CLAUDE.md)\" = 2 ] && printf '%s' \"\$out\" | grep -qF 'the template moved: $MOVED'"
# a dropped line that the template simply no longer has, and nothing replaces: kept with a note
tmpl "/^$OLDC\$/d"
d=$(new); base_install "$d"; cp "$d/CLAUDE.md" "$d/claude.orig"; out=$(upg "$d")
check "reword: a line the template dropped is never deleted from the owner, and the note says the template no longer has it" "cmp -s $d/claude.orig $d/CLAUDE.md && printf '%s' \"\$out\" | grep -qF 'the template no longer has: $OLDC (you still have it)'"

# --- stack matching, owner edits with an unchanged template, plain re-run ---
# A stack line that merely mentions Rust, a recorded ci.yml, or a Rust looking ci.yml all mean ci.yml is upgraded
d=$(new); printf 'Mix\nApp\nRust + TypeScript (Workers)\n\n\n\n' | bash "$ROOT/install.sh" --no-commit "$d" >/dev/null 2>&1
check "stack: a Rust + TypeScript install records ci.yml in the manifest" "grep -q '  .github/workflows/ci.yml\$' $d/$BASEDIR/manifest.sha256"
age "$d" .github/workflows/ci.yml "old ci"; out=$(up "$d")
check "stack: 'Rust + TypeScript (Workers)' upgrades ci.yml" "cmp -s $ROOT/template/.github/workflows/ci.yml $d/.github/workflows/ci.yml && ! printf '%s' \"\$out\" | grep -q 'Rust only'"
d=$(new); old_install "$d"; sed -i 's/^- Stack: .*/- Stack: Go/' "$d/CLAUDE.md"; echo "old ci" > "$d/.github/workflows/ci.yml"
out=$(up "$d")
check "stack: a Go stack with no base and a ci.yml that is not Rust leaves ci.yml alone" "[ \"\$(cat $d/.github/workflows/ci.yml)\" = 'old ci' ] && printf '%s' \"\$out\" | grep -q 'kept .github/workflows/ci.yml (Rust only, but you changed it)'"
nostack() { sed -i '/^- Stack: /d' "$1/CLAUDE.md"; echo '{}' > "$1/package.json"; }
d=$(new); base_install "$d"; nostack "$d"; age "$d" .github/workflows/ci.yml "old ci"; up "$d" >/dev/null
check "stack: with no Stack line, ci.yml in the manifest means it is upgraded" "cmp -s $ROOT/template/.github/workflows/ci.yml $d/.github/workflows/ci.yml"
d=$(new); old_install "$d"; nostack "$d"; printf 'run: cargo test\n' > "$d/.github/workflows/ci.yml"; up "$d" >/dev/null
check "stack: with no Stack line, a ci.yml that runs cargo is the Rust one, so it is upgraded" "cmp -s $ROOT/template/.github/workflows/ci.yml $d/.github/workflows/ci.yml"
d=$(new); base_install "$d"; age "$d" .github/workflows/check.yml "old check"; up "$d" >/dev/null
check "check.yml: an upgrade replaces an unedited copy" "cmp -s $ROOT/template/.github/workflows/check.yml $d/.github/workflows/check.yml && grep -q '  .github/workflows/check.yml\$' $d/$BASEDIR/manifest.sha256"
d=$(new); base_install "$d"; age "$d" .github/workflows/check.yml "old check"; echo "my check" > "$d/.github/workflows/check.yml"; out=$(up "$d"); b=$(backup_of "$d")
check "check.yml: an upgrade keeps an edited copy and saves the new one in incoming" "[ \"\$(cat $d/.github/workflows/check.yml)\" = 'my check' ] && cmp -s $ROOT/template/.github/workflows/check.yml $b/incoming/.github/workflows/check.yml && printf '%s' \"\$out\" | grep -qF 'kept .github/workflows/check.yml'"
d=$(new); base_install "$d"; setstack "$d" Go; age "$d" .github/workflows/check.yml "old check"; up "$d" >/dev/null
check "check.yml: a Go stack still gets the new copy, it is not Rust only" "cmp -s $ROOT/template/.github/workflows/check.yml $d/.github/workflows/check.yml"
d=$(new); base_install "$d"; setstack "$d" Go; age "$d" .github/workflows/ci.yml "old ci"; echo "my ci" > "$d/.github/workflows/ci.yml"; out=$(up "$d")
check "rust-only: a Go stack whose base records ci.yml is not Rust, so the changed ci.yml is kept and named" "[ \"\$(cat $d/.github/workflows/ci.yml)\" = 'my ci' ] && printf '%s' \"\$out\" | grep -qF 'kept .github/workflows/ci.yml (Rust only, but you changed it)'"
d=$(new); old_install "$d"; setstack "$d" Go; printf 'run: cargo test\n' > "$d/.github/workflows/ci.yml"; out=$(up "$d")
check "rust-only: a Go stack beats a ci.yml that runs cargo" "[ \"\$(cat $d/.github/workflows/ci.yml)\" = 'run: cargo test' ]"
d=$(new); base_install "$d"; setstack "$d" Go; echo "my deny" > "$d/deny.toml"; out=$(up "$d")
check "rust-only: a changed deny.toml is kept, named and untouched" "[ \"\$(cat $d/deny.toml)\" = 'my deny' ] && printf '%s' \"\$out\" | grep -qF 'kept deny.toml (Rust only, but you changed it)'"
d=$(new); base_install "$d"; setstack "$d" Go; rm "$d/.github/workflows/ci.yml"; ln -s deny.toml "$d/.github/workflows/ci.yml"; out=$(up "$d")
check "rust-only: a link at ci.yml is kept and reported" "[ -L $d/.github/workflows/ci.yml ] && printf '%s' \"\$out\" | grep -qF 'kept .github/workflows/ci.yml (Rust only, but it is a symbolic link)'"
d=$(new); base_install "$d"; setstack "$d" Go; echo old > "$d/rust-toolchain.toml"; git init -q "$d"; git -C "$d" config commit.gpgsign false; git -C "$d" add -A >/dev/null; git -C "$d" commit -qm base; cp "$ROOT/template/rust-toolchain.toml" "$d/rust-toolchain.toml"
out=$(up "$d" --no-commit)
check "rust-only: a tracked unchanged file with uncommitted changes is kept, named, and the upgrade finishes" "printf '%s' \"\$out\" | grep -qF 'kept rust-toolchain.toml (Rust only, uncommitted changes)' && printf '%s' \"\$out\" | grep -q 'Upgrade:\|Already up to date'"
FB=$(new); printf '#!/bin/sh\nfor a in "$@"; do [ "$a" != status ] || exit 1; done\nexec %s "$@"\n' "$(command -v git)" > "$FB/git"; chmod +x "$FB/git"
git -C "$d" commit -qm clean -- rust-toolchain.toml; out=$(up "$d" --no-commit)
check "rust-only: with a clean tree and a working git the unchanged file is skipped, not kept" "printf '%s' \"\$out\" | grep -qF 'skipped rust-toolchain.toml (Rust only)'"
out=$(PATH="$FB:$PATH" up "$d" --no-commit)
check "rust-only: a git status failure keeps an unchanged file as uncommitted" "printf '%s' \"\$out\" | grep -qF 'kept rust-toolchain.toml (Rust only, uncommitted changes)'"
d=$(new); old_install "$d"; nostack "$d"; echo "old ci" > "$d/.github/workflows/ci.yml"; echo "my deny" > "$d/deny.toml"; out=$(up "$d")
check "rust-only: with no Stack line there is no classification and no offer" "! printf '%s' \"\$out\" | grep -q 'kept deny.toml' && printf '%s' \"\$out\" | grep -qF 'skipped deny.toml (Rust only)' && ! printf '%s' \"\$out\" | grep -q 'kept .*Rust only' && [ \"\$(cat $d/deny.toml)\" = 'my deny' ]"
d=$(new); base_install "$d"; setstack "$d" Go; mv "$d/.github/workflows" "$d/wf-real"; ln -s wf-real "$d/.github/workflows"; out=$(up "$d")
check "rust-only: a symlinked parent folder keeps ci.yml as a link, never read through" "[ -L $d/.github/workflows ] && printf '%s' \"\$out\" | grep -qF 'kept .github/workflows/ci.yml (Rust only, but it is a symbolic link)'"
# An owner edited file whose template side has not moved is not a change: no copy, no backup folder
d=$(new); base_install "$d"; echo "my edit" > "$d/.claude/agents/techmarine.md"
o1=$(up "$d"); o2=$(up "$d"); o3=$(up "$d")
check "unchanged template: three upgrades in a row make no backup folder and the last says Already up to date" "[ ! -e $d/.harness-backup ] && printf '%s' \"\$o1\" | grep -q 'Already up to date' && printf '%s' \"\$o3\" | grep -q 'Already up to date' && ! printf '%s' \"\$o3\" | grep -q 'kept' && [ \"\$(cat $d/.claude/agents/techmarine.md)\" = 'my edit' ]"
age "$d" .claude/agents/servitor.md "old reader"; echo "my reader" > "$d/.claude/agents/servitor.md"; o4=$(up "$d")
check "unchanged template: once the template does move, the edited file is kept and the incoming copy is saved" "printf '%s' \"\$o4\" | grep -q 'kept .claude/agents/servitor.md' && [ -f $(backup_of "$d")/incoming/.claude/agents/servitor.md ] && [ \"\$(cat $d/.claude/agents/techmarine.md)\" = 'my edit' ]"
# A plain re-run in a set-up project records the template files it adds, so a later --upgrade replaces them
G=$(new); cp "$ROOT/install.sh" "$G/"; cp -R "$ROOT/template" "$G/template"; echo "extra v1" > "$G/template/.claude/agents/extra.md"
d=$(new); base_install "$d"; cp "$d/$BASEDIR/CLAUDE.md" "$d/base.keep"; echo "my agent" > "$d/.claude/agents/mine.md"; echo "my edit" > "$d/.claude/agents/techmarine.md"
sed -i 's/^- Never add a dependency.*/&\n- a rule from a newer template/' "$G/template/CLAUDE.md"
bash "$G/install.sh" --no-commit "$d" </dev/null >/dev/null 2>&1
check "plain re-run: the new template file is copied and recorded, nothing the owner edited is recorded as the template's" "[ \"\$(cat $d/.claude/agents/extra.md)\" = 'extra v1' ] && grep -qx \"$(sha "$d/.claude/agents/extra.md")  .claude/agents/extra.md\" $d/$BASEDIR/manifest.sha256 && grep -qx \"$(sha "$ROOT/template/.claude/agents/techmarine.md")  .claude/agents/techmarine.md\" $d/$BASEDIR/manifest.sha256 && ! grep -q 'mine.md' $d/$BASEDIR/manifest.sha256"
check "plain re-run: the base CLAUDE.md is not advanced, so a later upgrade still adds the new rule" "cmp -s $d/base.keep $d/$BASEDIR/CLAUDE.md"
echo "extra v2" > "$G/template/.claude/agents/extra.md"; out=$(upg "$d")
check "plain re-run: the template later changes the new file, and --upgrade replaces it instead of keeping it" "[ \"\$(cat $d/.claude/agents/extra.md)\" = 'extra v2' ] && printf '%s' \"\$out\" | grep -q '^  replaced .claude/agents/extra.md' && ! printf '%s' \"\$out\" | grep -q 'kept .claude/agents/extra.md' && grep -q '^- a rule from a newer template\$' $d/CLAUDE.md"
d=$(new); old_install "$d"; bash "$ROOT/install.sh" --no-commit "$d" </dev/null >/dev/null 2>&1
check "plain re-run: a project with no base does not get one" "[ ! -e $d/$BASEDIR ]"

# --- staged changes, and the checks that run just before each write ---
# Staged changes stop an upgrade that would commit, before anything is written
d=$(old_repo); echo "stale" > "$d/.claude/agents/techmarine.md"; git -C "$d" commit -qam stale; echo staged > "$d/staged.txt"; git -C "$d" add staged.txt; c0=$(git -C "$d" rev-list --count HEAD)
out=$(upc "$d"); rc=$?
check "git: staged changes stop the upgrade before anything is written, in the installer's words" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'you have staged changes, and the installer leaves them alone. Commit or unstage them first' && [ \"\$(cat $d/.claude/agents/techmarine.md)\" = stale ] && [ ! -e $d/.harness-backup ] && [ \"\$(git -C $d rev-list --count HEAD)\" = $c0 ] && git -C $d diff --cached --name-only | grep -q '^staged.txt\$'"
out=$(env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade --no-commit "$d" </dev/null 2>&1); rc=$?
check "git: with --no-commit staged changes do not matter" "[ $rc -eq 0 ] && cmp -s $ROOT/template/.claude/agents/techmarine.md $d/.claude/agents/techmarine.md"
# temp files: random name, exclusive create, the template's mode, mv -f; CLAUDE.md keeps its own mode
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old techmarine"; age "$d" .claude/hooks/plan-gate.sh "old gate"; both "$d" "/^$PROPLINE/d"; chmod 640 "$d/CLAUDE.md"
w=$(new); printf '#!/bin/sh\necho "$2" >> %s/log\nexec %s "$@"\n' "$w" "$(command -v mv)" > "$w/mv"; chmod +x "$w/mv"
env -u CLAUDECODE PATH="$w:$PATH" bash "$ROOT/install.sh" --upgrade "$d" </dev/null >/dev/null 2>&1
check "temp files: every temp name (mktemp, beside the target) has 8 random characters" "[ \"\$(grep -c 'harness-tmp\\.[A-Za-z0-9]\\{8\\}\$' $w/log)\" -ge 3 ] && ! grep -q 'harness-tmp\\.[A-Za-z0-9]\\{0,7\\}\$' $w/log"
check "temp files: a replaced hook has the template's mode and CLAUDE.md keeps its own" "[ \"\$(stat -c %a $d/.claude/hooks/plan-gate.sh)\" = \"\$(stat -c %a $ROOT/template/.claude/hooks/plan-gate.sh)\" ] && [ \"\$(stat -c %a $d/CLAUDE.md)\" = 640 ] && grep -q '^$PROPLINE' $d/CLAUDE.md"
# CLAUDE.md changed after the merge was computed: refused, not overwritten
d=$(new); base_install "$d"; both "$d" "/^$PROPLINE/d"
w=$(new); printf '#!/bin/sh\ncase "$*" in *CLAUDE.md.harness-tmp*) echo "edited meanwhile" >> %s/CLAUDE.md ;; esac\nexec %s "$@"\n' "$d" "$(command -v chmod)" > "$w/chmod"; chmod +x "$w/chmod"
out=$(env -u CLAUDECODE PATH="$w:$PATH" bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1); rc=$?
check "CLAUDE.md edited after the merge was computed: refused, the edit is kept, no temp file is left" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'CLAUDE.md changed while the upgrade ran' && tail -1 $d/CLAUDE.md | grep -q 'edited meanwhile' && ! grep -q '^$PROPLINE' $d/CLAUDE.md && [ -z \"\$(find $d -name '*.harness-tmp.*')\" ]"
# a manifest with CRLF line ends still matches
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old techmarine"; sed -i 's/$/\r/' "$d/$BASEDIR/manifest.sha256"
out=$(up "$d")
check "manifest with CRLF line ends: the hash still matches, so the unedited file is replaced, not kept" "cmp -s $ROOT/template/.claude/agents/techmarine.md $d/.claude/agents/techmarine.md && ! printf '%s' \"\$out\" | grep -q 'kept'"

# --- backup safety: links, exclude files, control characters, git ignore ---
ESC=$(printf '\033')
# the backup step looks again just before each copy, and copies a link as a link
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old techmarine"; echo secret > "$d/victim.txt"
w=$(new); printf '#!/bin/sh\nrm -f %s/.claude/agents/techmarine.md; ln -s %s/victim.txt %s/.claude/agents/techmarine.md\nexec %s "$@"\n' "$d" "$d" "$d" "$(command -v date)" > "$w/date"; chmod +x "$w/date"
out=$(env -u CLAUDECODE PATH="$w:$PATH" bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1); rc=$?
check "backup: a source that became a link before its copy stops the upgrade, nothing is written through it" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'changed while the upgrade ran' && [ -L $d/.claude/agents/techmarine.md ] && [ \"\$(cat $d/victim.txt)\" = secret ]"
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old techmarine"; echo secret > "$d/victim.txt"
w=$(new); printf '#!/bin/sh\ncase "$*" in *agents/techmarine.md*) rm -f %s/.claude/agents/techmarine.md; ln -s %s/victim.txt %s/.claude/agents/techmarine.md ;; esac\nexec %s "$@"\n' "$d" "$d" "$d" "$(command -v cp)" > "$w/cp"; chmod +x "$w/cp"
out=$(env -u CLAUDECODE PATH="$w:$PATH" bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1); rc=$?; b=$(backup_of "$d")
check "backup: a link swapped in during the copy is copied as a link (cp -P), never as the file it points at, and stops the upgrade" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'changed while the upgrade ran' && [ -L $d/.claude/agents/techmarine.md ] && [ \"\$(cat $d/victim.txt)\" = secret ] && { [ ! -e $b/.claude/agents/techmarine.md ] || [ -L $b/.claude/agents/techmarine.md ]; }"
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old techmarine"
w=$(new); printf '#!/bin/sh\n%s "$@" || exit $?\ncase "$*" in *.harness-backup/2*) mv %s/.harness-backup %s/hb-real; ln -s hb-real %s/.harness-backup ;; esac\n' "$(command -v mkdir)" "$d" "$d" "$d" > "$w/mkdir"; chmod +x "$w/mkdir"
out=$(env -u CLAUDECODE PATH="$w:$PATH" bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1); rc=$?
check "backup: .harness-backup turned into a link after the timestamped folder was made: refused, nothing replaced" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'symbolic link' && [ \"\$(cat $d/.claude/agents/techmarine.md)\" = 'old techmarine' ]"
# the exclude file and the .gitignore inside the backup are never followed
d=$(old_repo); echo stale > "$d/.claude/agents/techmarine.md"; git -C "$d" commit -qam stale; echo keep > "$d/outside.txt"; rm -f "$d/.git/info/exclude"; ln -s ../../outside.txt "$d/.git/info/exclude"
mkdir "$d/.harness-backup"; echo victim > "$d/gi.txt"; ln -s ../gi.txt "$d/.harness-backup/.gitignore"
out=$(upc "$d"); rc=$?
check "exclude: a symlinked info/exclude and a symlinked backup .gitignore are not written through" "[ $rc -eq 0 ] && [ \"\$(cat $d/outside.txt)\" = keep ] && [ \"\$(cat $d/gi.txt)\" = victim ] && printf '%s' \"\$out\" | grep -q 'not committed'"
# text taken from files is printed without control characters
d=$(new); base_install "$d"; age "$d" .claude/settings.json '{"permissions":{"deny":["Bash(\u001b[31mevil)"]}}'; out=$(up "$d")
check "deny: a control character in a deny entry (JSON escape, jq) is not printed" "printf '%s' \"\$out\" | grep -q 'Warning: .claude/settings.json has deny rules' && ! printf '%s' \"\$out\" | grep -q \"$ESC\""
d=$(new); base_install "$d"; printf '{"permissions":{"deny":[\n  "Bash(%s[31mraw)"\n]}}\n' "$ESC" > "$d/.claude/settings.json"; age "$d" .claude/settings.json "old"; printf '{"permissions":{"deny":[\n  "Bash(%s[31mraw)"\n]}}\n' "$ESC" > "$d/.claude/settings.json"
out=$(up "$d")
check "deny: a raw control character (invalid JSON, so the awk fallback) is not printed" "printf '%s' \"\$out\" | grep -q 'has deny rules' && printf '%s' \"\$out\" | grep -qF 'Bash([31mraw)' && ! printf '%s' \"\$out\" | grep -q \"$ESC\""
nj=$(new); for f in /usr/bin/* /bin/*; do case "${f##*/}" in jq) ;; *) ln -sf "$f" "$nj/${f##*/}" ;; esac; done
d=$(new); base_install "$d"; age "$d" .claude/settings.json "$DENYJSON"; out=$(env -u CLAUDECODE PATH="$nj" /usr/bin/bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1)
check "deny: without jq the awk fallback still names the extra rule" "printf '%s' \"\$out\" | grep -qF 'Bash(rm -rf *)' && ! printf '%s' \"\$out\" | grep -qF 'Read(.env)\\\"'"
G=$(new); cp "$ROOT/install.sh" "$G/"; cp -R "$ROOT/template" "$G/template"; sed -i "s/^- Never add a dependency.*/&\n- bell and escape $ESC[31m here/" "$G/template/CLAUDE.md"
d=$(new); base_install "$d"; out=$(upg "$d")
check "CLAUDE.md lines in the added list are printed without control characters" "printf '%s' \"\$out\" | grep -q 'added to CLAUDE.md: - bell and escape' && ! printf '%s' \"\$out\" | grep -q \"$ESC\""
# CLAUDE.harness.md is kept out of git next to .harness-backup/
d=$(old_repo); out=$(upc "$d"); ex=$(git -C "$d" rev-parse --git-path info/exclude); case "$ex" in /*) ;; *) ex="$d/$ex" ;; esac
check "exclude: CLAUDE.harness.md goes into info/exclude when it is written, once" "[ \"\$(grep -cx '/CLAUDE.harness.md' $ex)\" = 1 ] && [ -f $d/CLAUDE.harness.md ] && [ -z \"\$(git -C $d status --porcelain)\" ]"

# --- the kept-file wording and the size of the difference for files that run or grant things ---
d=$(new); base_install "$d"; age "$d" .claude/hooks/plan-gate.sh "old gate"; printf 'my gate\nline two\n' > "$d/.claude/hooks/plan-gate.sh"
age "$d" .claude/settings.json "old settings"; printf '{"mine": true}\n' > "$d/.claude/settings.json"
age "$d" .github/scripts/check-commit-size.sh "old size"; printf 'my size\n' > "$d/.github/scripts/check-commit-size.sh"
age "$d" .claude/agents/techmarine.md "old techmarine"; printf 'my techmarine\n' > "$d/.claude/agents/techmarine.md"
out=$(up "$d"); b=$(backup_of "$d")
nh=$(diff "$d/.claude/hooks/plan-gate.sh" "$ROOT/template/.claude/hooks/plan-gate.sh" | grep -c '^[<>]'); ns=$(diff "$d/.claude/settings.json" "$ROOT/template/.claude/settings.json" | grep -c '^[<>]'); na=$(diff "$d/.claude/agents/techmarine.md" "$ROOT/template/.claude/agents/techmarine.md" | grep -c '^[<>]')
check "kept: the line says differs from the recorded base, not that the owner changed it" "printf '%s' \"\$out\" | grep -qF 'kept .claude/hooks/plan-gate.sh (differs from the recorded base)' && ! printf '%s' \"\$out\" | grep -q 'you changed'"
check "kept: a hook, settings.json and an agent also say how many lines differ" "printf '%s' \"\$out\" | grep -qF 'kept .claude/hooks/plan-gate.sh (differs from the recorded base) ($nh lines differ), new version in $b/incoming/.claude/hooks/plan-gate.sh' && printf '%s' \"\$out\" | grep -qF 'kept .claude/settings.json (differs from the recorded base) ($ns lines differ)' && printf '%s' \"\$out\" | grep -qF 'kept .claude/agents/techmarine.md (differs from the recorded base) ($na lines differ)'"
check "kept: another file gets no line count" "printf '%s' \"\$out\" | grep -qF 'kept .github/scripts/check-commit-size.sh (differs from the recorded base), new version in' && [ \"\$(printf '%s' \"\$out\" | grep -c 'lines differ')\" = 3 ]"
check "kept: the closing note says they differ from the recorded base" "printf '%s' \"\$out\" | grep -q '^Kept because they differ from the recorded base' && ! printf '%s' \"\$out\" | grep -q 'Kept because you changed'"

# --- reworded lines: pairing keys, fences, base checks, stack word match ---
tmpl "s|^$OLDC\$|$NEWC|"
# an owner line with trailing spaces is still the unchanged copy: replaced in place, once, with a note
d=$(new); base_install "$d"; sed -i "s|^$OLDC\$|$OLDC  |" "$d/CLAUDE.md"; n0=$(grep -nF -- "$OLDC" "$d/CLAUDE.md" | head -1 | cut -d: -f1)
out=$(upg "$d"); rc=$?
check "reword: an owner line with trailing spaces is replaced in place by the reworded line, nothing duplicated, note printed" "[ $rc -eq 0 ] && [ \"\$(lineno $d/CLAUDE.md '$NEWC')\" = $n0 ] && ! grep -qF -- '$OLDC' $d/CLAUDE.md && [ \"\$(grep -cF -- '$NEWC' $d/CLAUDE.md)\" = 1 ] && printf '%s' \"\$out\" | grep -qF 'replaced your unchanged line'"
# the owner moved the old rule to another section: still noted, with the section
d=$(new); base_install "$d"; grep -vxF -- "$OLDC" "$d/CLAUDE.md" | sed 's|^- Never add a dependency.*|&\n'"$OLDC"'|' > "$d/c.new"; cp "$d/c.new" "$d/CLAUDE.md"; cp "$d/CLAUDE.md" "$d/claude.orig"
out=$(upg "$d"); rc=$?
check "reword: an old rule the owner moved to another section is noted with that section, and kept" "[ $rc -eq 0 ] && subseq $d/claude.orig $d/CLAUDE.md && printf '%s' \"\$out\" | grep -qF 'the template no longer has: $OLDC (you still have it in ## Never' && [ \"\$(grep -cxF -- '$NEWC' $d/CLAUDE.md)\" = 1 ]"
# a quoted copy inside a code fence is not the owner's rule: fence untouched, new rule added outside
d=$(new); base_install "$d"; sed -i "s|^$OLDC\$|\`\`\`\n$OLDC\n\`\`\`|" "$d/CLAUDE.md"; cp "$d/CLAUDE.md" "$d/claude.orig"
out=$(upg "$d"); rc=$?
nf=$(awk -v o="$OLDC" '/^```/ { f = !f; next } f && $0 == o { c++ } END { print c + 0 }' "$d/CLAUDE.md"); nn=$(awk -v o="$NEWC" '/^```/ { f = !f; next } !f && $0 == o { c++ } END { print c + 0 }' "$d/CLAUDE.md")
check "reword: a line quoted in a code fence is never rewritten, and the new rule is added outside the fence" "[ $rc -eq 0 ] && subseq $d/claude.orig $d/CLAUDE.md && [ $nf = 1 ] && [ $nn = 1 ] && [ \"\$(grep -cF -- '$NEWC' $d/CLAUDE.md)\" = 1 ]"
# a base with no heading outside a fence counts as no base
d=$(new); base_install "$d"; cp "$d/CLAUDE.md" "$d/claude.orig"; printf '  \n\t\n' > "$d/$BASEDIR/CLAUDE.md"; out=$(up "$d"); rc=$?
check "base: a whitespace-only base CLAUDE.md counts as no base: CLAUDE.md untouched, template saved beside it" "[ $rc -eq 0 ] && cmp -s $d/claude.orig $d/CLAUDE.md && printf '%s' \"\$out\" | grep -q 'has no recorded base' && [ -f $d/CLAUDE.harness.md ]"
d=$(new); base_install "$d"; printf 'no headings here\n```\n## only in a fence\n```\n' > "$d/$BASEDIR/CLAUDE.md"; out=$(up "$d")
check "base: a base with no ## line outside a fence counts as no base" "printf '%s' \"\$out\" | grep -q 'has no recorded base' && [ -f $d/CLAUDE.harness.md ]"
# the no-base wording says what the new base means
d=$(new); old_install "$d"; out=$(up "$d")
check "no base: the base-recorded note is printed once, saying unmerged lines count as removed" "[ \"\$(printf '%s' \"\$out\" | grep -c 'recorded from the new template')\" = 1 ] && [ \"\$(printf '%s' \"\$out\" | grep -c 'count as removed')\" = 1 ] && printf '%s' \"\$out\" | grep '^The base is now recorded' | grep -q 'count as removed by you'"
# Stack Rust detection matches the word
d=$(new); old_install "$d"; sed -i 's/^- Stack: .*/- Stack: Trustless Go/' "$d/CLAUDE.md"; echo "old ci" > "$d/.github/workflows/ci.yml"; out=$(up "$d")
check "stack: a word that merely contains rust (Trustless) is not Rust" "[ \"\$(cat $d/.github/workflows/ci.yml)\" = 'old ci' ] && printf '%s' \"\$out\" | grep -q 'kept .github/workflows/ci.yml (Rust only, but you changed it)'"
d=$(new); old_install "$d"; sed -i 's/^- Stack: .*/- Stack: rust\/Workers/' "$d/CLAUDE.md"; echo "old ci" > "$d/.github/workflows/ci.yml"; up "$d" >/dev/null
check "stack: rust as a word (lower case, next to a slash) is Rust" "cmp -s $ROOT/template/.github/workflows/ci.yml $d/.github/workflows/ci.yml"
# the temp file is made by mktemp beside the target and must be a plain file
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old techmarine"; echo secret > "$d/victim.txt"
w=$(new); printf '#!/bin/sh\ncase "$1" in *.harness-tmp.*) t="${1%%XXXXXXXX}swapped"; ln -s %s/victim.txt "$t"; echo "$t" ;; *) exec %s "$@" ;; esac\n' "$d" "$(command -v mktemp)" > "$w/mktemp"; chmod +x "$w/mktemp"
out=$(env -u CLAUDECODE PATH="$w:$PATH" bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1); rc=$?
check "temp: a link where mktemp's file should be is refused, and nothing is written through it" "[ $rc -eq 1 ] && [ \"\$(cat $d/victim.txt)\" = secret ] && [ \"\$(cat $d/.claude/agents/techmarine.md)\" = 'old techmarine' ]"
# a path with a backslash (awk -v would mangle it) still gets the owner-line check
d="$(new)/a\\tb"; mkdir -p "$d"; base_install "$d"; both "$d" "/^$PROPLINE/d"; cp "$d/CLAUDE.md" "$d/claude.orig"
w=$(new); printf '#!/bin/sh\ncase "$*" in *bset*) /usr/bin/awk "$@" | sed 5d ;; *) exec /usr/bin/awk "$@" ;; esac\n' > "$w/awk"; chmod +x "$w/awk"
out=$(env -u CLAUDECODE PATH="$w:$PATH" bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1); rc=$?
check "owner_kept: the file paths are not mangled (backslash in the folder name): a lossy merge is still refused" "[ $rc -eq 1 ] && cmp -s '$d/claude.orig' '$d/CLAUDE.md' && printf '%s' \"\$out\" | grep -q 'would have lost some of your lines'"
# the Stack value is printed without control characters
d=$(new); base_install "$d"; sed -i "s/^- Stack: .*/- Stack: Go${ESC}[31mred/" "$d/CLAUDE.md"; out=$(up "$d")
check "stack: a control character in the recorded Stack line is not printed" "printf '%s' \"\$out\" | grep -q 'Stack: Go' && ! printf '%s' \"\$out\" | grep -q \"$ESC\""
# in a git repo only a committed base is trusted
d=$(base_repo); echo "- edited" >> "$d/$BASEDIR/CLAUDE.md"; out=$(upc "$d"); rc=$?
check "git: a base that differs from HEAD stops the upgrade and the message names the folder" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qF '$BASEDIR' && printf '%s' \"\$out\" | grep -q 'Nothing was changed' && [ ! -e $d/.harness-backup ]"
d=$(repo); printf "$UPANS" | bash "$ROOT/install.sh" --no-commit "$d" >/dev/null 2>&1; echo stale > "$d/.claude/agents/techmarine.md"
out=$(up "$d"); rc=$?
check "git: an untracked base stops the upgrade the same way" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qF '$BASEDIR' && [ \"\$(cat $d/.claude/agents/techmarine.md)\" = stale ]"
# an untracked base that git ignores is trusted (it cannot arrive by pull or PR); one that is not ignored still stops the upgrade
d=$(repo); echo ".claude/" > "$d/.gitignore"; git -C "$d" add .gitignore; git -C "$d" commit -qm ignore; printf "$UPANS" | bash "$ROOT/install.sh" --no-commit "$d" >/dev/null 2>&1
echo stale > "$d/.claude/agents/techmarine.md"; out=$(up "$d"); rc=$?
check "git: an untracked base that is ignored does not stop the upgrade" "[ $rc -eq 0 ] && printf '%s' \"\$out\" | grep -q '^Upgrade: ' && ! printf '%s' \"\$out\" | grep -q 'not committed'"
d=$(repo); echo ".claude/harness-base/" > "$d/.gitignore"; git -C "$d" add .gitignore; git -C "$d" commit -qm ignore; printf "$UPANS" | bash "$ROOT/install.sh" --no-commit "$d" >/dev/null 2>&1
git -C "$d" add -f .claude/agents; git -C "$d" commit -qm agents; echo stale > "$d/.claude/agents/techmarine.md"; git -C "$d" commit -qam stale; out=$(up "$d"); rc=$?
check "git: an ignored base folder alone is trusted the same way" "[ $rc -eq 0 ] && printf '%s' \"\$out\" | grep -q '^Upgrade: '"

if [ "$(uname -s)" = Linux ] && ! grep -qi microsoft /proc/version 2>/dev/null; then
  nb=$(new); ln -s /usr/bin/* /bin/* "$nb"/ 2>/dev/null; rm -f "$nb/bwrap" "$nb/socat"
  d=$(new); out=$(printf "${ANS}" | PATH="$nb" /usr/bin/bash "$ROOT/install.sh" --no-commit "$d" 2>&1)
  check "warns when the Bash sandbox's bubblewrap and socat are missing" "printf '%s' \"\$out\" | grep -q 'needs bubblewrap and socat (missing: bwrap socat)'"
fi

fi
if in_part 3; then
eval "$(grep -E '^(CI_REL|RUST_ONLY_RELS)=' "$ROOT/install.sh")"
RO="${RUST_ONLY_RELS[*]}"
none_of() { local x; for x in $RO; do [ ! -e "$1/$x" ] || return 1; done; }
all_of() { local x; for x in $RO; do [ -f "$1/$x" ] || return 1; done; }
ans() { printf 'x\ny\n%s\n\n\n\n' "$1"; }
stk() { d=$(new) || exit 1; out=$(ans "$1" | bash "$ROOT/install.sh" --no-commit "$d" 2>&1); }
stk "Bash, Python, jq"; check "rust-only: a non-Rust stack writes none of the three files" "none_of $d"
stk "Rust"; check "rust-only: a Rust stack writes all three files" "all_of $d"
stk "Rust + TypeScript"; check "rust-only: Rust + TypeScript writes all three files" "all_of $d"
stk "rust"; check "rust-only: a lower-case rust stack writes all three files" "all_of $d"
stk "Trustless Go"; check "rust-only: Trustless Go is not Rust" "none_of $d"
stk Go
check "rust-only: the question header comes before Copied N files" "[ \$(printf '%s\n' \"\$out\" | grep -n 'A few questions' | head -1 | cut -d: -f1) -lt \$(printf '%s\n' \"\$out\" | grep -n '^Copied ' | head -1 | cut -d: -f1) ]"
for x in $RO; do rm -rf "$d/$x"; done
out=$(bash "$ROOT/install.sh" --no-commit "$d" </dev/null 2>&1)
check "rust-only: a plain re-run of a Go project does not add the three files" "none_of $d"
echo "[package]" > "$d/Cargo.toml"; bash "$ROOT/install.sh" --no-commit "$d" </dev/null >/dev/null 2>&1
check "rust-only: a recorded Go stack wins over a Cargo.toml on a plain re-run" "none_of $d"
sed -i "s/^- Stack: Go/- Stack: Go$(printf '\033')[31m/" "$d/CLAUDE.md"; out=$(bash "$ROOT/install.sh" --no-commit "$d" </dev/null 2>&1)
check "rust-only: a control character in the recorded stack is not printed on a plain re-run" "printf '%s' \"\$out\" | grep -q 'Stack: Go' && ! printf '%s' \"\$out\" | grep -q \"\$(printf '\\033')\""
stk "Rust"; rm -f "$d/deny.toml"; bash "$ROOT/install.sh" --no-commit "$d" </dev/null >/dev/null 2>&1
check "rust-only: a plain re-run of a Rust project restores a missing file" "[ -f $d/deny.toml ]"
stk "Rust"; for x in $RO; do rm -rf "$d/$x"; done
ans Go | bash "$ROOT/install.sh" --no-commit --reconfigure "$d" >/dev/null 2>&1
check "rust-only: reconfigure answering Go does not copy them" "none_of $d"
check "rust-only: reconfigure answering Go records Go" "grep -q '^- Stack: Go' $d/CLAUDE.md"

eval "$(grep -E '^(in_list|is_rust_(stack|only))\(\)' "$ROOT/install.sh")"
seed_rng 20260101
edges=("" a Z 7 _ " " / + - "(" "." ", " " no ")
oracle() { local l="${1,,}"; [[ "$l" =~ (^|[^a-z0-9_])rust($|[^a-z0-9_]) ]]; }
mkcase() {
  local w="" i c r=rust
  for ((i=0;i<4;i++)); do c=${r:i:1}; if (( RANDOM % 2 )); then c=${c^^}; fi; w+=$c; done
  [ $((RANDOM % 5)) -ne 0 ] || w=${w:0:$((RANDOM % 3 + 1))}x${w:2}
  REPLY="${edges[RANDOM % ${#edges[@]}]}$w${edges[RANDOM % ${#edges[@]}]}"
}
bad=0; nrust=0; n=0
for ((n=0;n<200;n++)); do
  mkcase; s=$REPLY
  if is_rust_stack "$s"; then got=1; else got=0; fi
  if oracle "$s"; then want=1; else want=0; fi
  [ "$got" = "$want" ] || { bad=$((bad+1)); echo "  mismatch: [$s] got=$got want=$want"; }
  [ "$want" = 0 ] || nrust=$((nrust+1))
done
check "rust-only: the Rust stack check agrees with the whole-word any-case rule on 200 seeded cases" "[ $bad -eq 0 ] && [ $nrust -gt 20 ] && [ $nrust -lt 180 ]"
true_n=0; for x in $RO; do is_rust_only "$x" && true_n=$((true_n+1)); done
for x in Deny.toml ./deny.toml deny.toml/ "deny.toml " .github/workflows/ci.yaml github/workflows/ci.yml ""; do ! is_rust_only "$x" || true_n=$((true_n+10)); done
check "rust-only: the Rust-only path check is true for exactly the three paths" "[ $true_n -eq 3 ]"
bad=0
for ((n=0;n<12;n++)); do
  mkcase; s=${REPLY//[$'\n\r']/}; stk "$s"
  if oracle "$s"; then all_of "$d" || bad=$((bad+1)); else none_of "$d" || bad=$((bad+1)); fi
done
check "rust-only: the copy writes a Rust-only path only when the stack is Rust, on 12 generated stacks" "[ $bad -eq 0 ]"
check "rust-only: the installer uses no newer-shell-only syntax" "! grep -qE ',,\}|\^\^\}' \"\$ROOT/install.sh\""

eval "$(sed -n '/^rust_only_class() {/,/^}/p' "$ROOT/install.sh")"
eval "$(grep -E '^(hash_of|mf_hash)\(\)' "$ROOT/install.sh")"
eval "$(sed -n '/^parents_of() {/,/^}/p;/^parent_is_link() {/,/^}/p' "$ROOT/install.sh")"
seed_rng 20260102; hasher=sha256sum; base_rel=.claude/harness-base; base_present=1
TARGET=$(new); SRC=$(new); mkdir -p "$TARGET/$base_rel"; bad=0; nun=0; nch=0
mkdir "$TARGET/real" "$SRC/sub"; ln -s real "$TARGET/sub"
for ((n=0;n<60;n++)); do
  head -c $((RANDOM % 40 + 1)) /dev/urandom | od -An -tx1 | tr -d ' \n' > "$SRC/f"; cp "$SRC/f" "$TARGET/f"
  printf '%s  f\n' "$(hash_of "$SRC/f")" > "$TARGET/$base_rel/manifest.sha256"
  [ "$(rust_only_class f)" = unchanged ] || bad=$((bad+1))
  printf '%s  f\n' "$(printf '%064d' "$n")" > "$TARGET/$base_rel/manifest.sha256"
  [ "$(rust_only_class f)" = unchanged ] || bad=$((bad+1))
  printf '%s  f\n' "$(hash_of "$SRC/f")" > "$TARGET/$base_rel/manifest.sha256"
  case $((RANDOM % 3)) in
    0) printf 'x' >> "$TARGET/f";;
    1) echo "new template" > "$SRC/f"; [ "$(rust_only_class f)" = unchanged ] || bad=$((bad+1)); printf 'y' >> "$TARGET/f";;
    2) sz=$(wc -c < "$TARGET/f"); sz=$((sz-1)); head -c "$sz" "$SRC/f" > "$TARGET/f";;
  esac
  [ "$(rust_only_class f)" = changed ] && nch=$((nch+1)) || bad=$((bad+1))
  printf '%s  f\n' "$(hash_of "$TARGET/f")" > "$TARGET/$base_rel/manifest.sha256"
  [ "$(rust_only_class f)" = unchanged ] && nun=$((nun+1)) || bad=$((bad+1))
  rm -f "$TARGET/f"; ln -s "$SRC/f" "$TARGET/f"; [ "$(rust_only_class f)" = link ] || bad=$((bad+1)); rm -f "$TARGET/f"
  cp "$SRC/f" "$SRC/sub/f"; cp "$SRC/f" "$TARGET/real/f"; [ "$(rust_only_class sub/f)" = link ] || bad=$((bad+1))
done
check "rust-only: property: unchanged only on the template hash or the base hash, any one-byte change is changed, a link is never read (60 seeded cases)" "[ $bad -eq 0 ] && [ $nch -eq 60 ] && [ $nun -eq 60 ]"

gostack() { d=$(new); base_install "$d"; setstack "$d" Go; }
bk() { ls -d "$1"/.harness-backup/*/ 2>/dev/null | head -1; }
three_gone() { [ ! -e "$1/rust-toolchain.toml" ] && [ ! -e "$1/deny.toml" ] && [ ! -e "$1/.github/workflows/ci.yml" ]; }
three_here() { [ -f "$1/rust-toolchain.toml" ] && [ -f "$1/deny.toml" ] && [ -f "$1/.github/workflows/ci.yml" ]; }
gostack; out=$(UPIN='y\n' up "$d" --no-commit)
check "rust-only: the three unchanged files are listed by path before the single question" "[ \$(printf '%s\n' \"\$out\" | grep -c 'Remove these 3 Rust-only files? They are unchanged from the template and this is not a Rust project (Stack: Go). Copies go to the backup. \[y/N\]: ') -eq 1 ] && [ \$(printf '%s\n' \"\$out\" | grep -n '^  rust-toolchain.toml\$' | head -1 | cut -d: -f1) -lt \$(printf '%s\n' \"\$out\" | grep -n 'Remove these 3' | cut -d: -f1) ] && printf '%s\n' \"\$out\" | grep -q '^  deny.toml\$' && printf '%s\n' \"\$out\" | grep -q '^ci.yml holds the CI checks.\$'"
B=$(bk "$d")
check "rust-only: y removes all three and each has a byte-equal copy in the backup" "three_gone $d && cmp -s $ROOT/template/deny.toml $B/deny.toml && cmp -s $ROOT/template/rust-toolchain.toml $B/rust-toolchain.toml && cmp -s $ROOT/template/.github/workflows/ci.yml $B/.github/workflows/ci.yml && printf '%s' \"\$out\" | grep -qF \"removed deny.toml (copy in \$B\" && printf '%s' \"\$out\" | grep -qF '3 removed (Rust only, unchanged)'"
for a in ' YES \n' 'y'; do
  gostack; out=$(UPIN="$a" up "$d" --no-commit)
  check "rust-only: the answer [$a] removes all three" "three_gone $d"
done
for a in 'n\n' ''; do
  gostack; out=$(UPIN="$a" up "$d" --no-commit)
  check "rust-only: the answer [$a] keeps all three and names each" "three_here $d && [ \$(printf '%s\n' \"\$out\" | grep -c '(you answered no)') -eq 3 ] && printf '%s' \"\$out\" | grep -qF 'kept .github/workflows/ci.yml (you answered no)'"
done
gostack; echo "my deny" > "$d/deny.toml"; out=$(UPIN='y\n' up "$d" --no-commit)
check "rust-only: a changed file is not listed and is kept, the unchanged ones are removed" "[ \"\$(cat $d/deny.toml)\" = 'my deny' ] && [ ! -e $d/rust-toolchain.toml ] && [ ! -e $d/.github/workflows/ci.yml ] && printf '%s\n' \"\$out\" | grep -q 'Remove these 2' && ! printf '%s\n' \"\$out\" | grep -q '^  deny.toml\$'"
gostack; out=$(up "$d")
check "rust-only: with no answer the files are kept and each is named" "three_here $d && printf '%s' \"\$out\" | grep -qF 'kept deny.toml (you answered no)'"
d=$(new); base_install "$d"; setstack "$d" Rust; out=$(UPIN='y\n' up "$d" --no-commit)
check "rust-only: a Rust stack gets no offer" "three_here $d && ! printf '%s' \"\$out\" | grep -q 'Remove these'"
swap_run() {
  gostack; : > "$d/out.txt"
  ( n=0; while ! grep -q 'Remove these' "$d/out.txt" && [ $n -lt 100 ]; do sleep 0.1; n=$((n+1)); done; eval "$1"; echo y ) | env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade --no-commit "$d" > "$d/out.txt" 2>&1
}
swap_run 'cd "$d" && rm deny.toml && ln -s rust-toolchain.toml deny.toml'
check "rust-only: a file swapped for a link after the question is kept while the others are removed" "[ -L $d/deny.toml ] && [ ! -e $d/.github/workflows/ci.yml ] && [ ! -e $d/rust-toolchain.toml ]"
check "rust-only: the swapped file is reported as a symbolic link" "grep -qF 'kept deny.toml (Rust only, but it is a symbolic link)' $d/out.txt && grep -qF 'removed .github/workflows/ci.yml' $d/out.txt"
BS=$(new); printf '#!/bin/bash\ncase "$1" in .github/workflows/ci.yml) if [ ! -L "$SWAPD/.github/workflows" ]; then mv "$SWAPD/.github/workflows" "$SWAPD/wf-real"; mkdir "$SWAPD/decoy"; cp "$SWAPD/wf-real/ci.yml" "$SWAPD/decoy/ci.yml"; ln -s "$SWAPD/decoy" "$SWAPD/.github/workflows"; fi;; esac\nexec /usr/bin/basename "$@"\n' > "$BS/basename"; chmod +x "$BS/basename"
gostack; out=$(SWAPD="$d" UPIN='y\n' PATH="$BS:$PATH" up "$d" --no-commit)
check "rust-only: a parent folder swapped for a link just before the removal keeps the file and leaves the link target alone" "[ -L $d/.github/workflows ] && cmp -s $ROOT/template/.github/workflows/ci.yml $d/decoy/ci.yml && printf '%s' \"\$out\" | grep -qF 'kept .github/workflows/ci.yml (Rust only, no matching backup copy)' && [ ! -e $d/deny.toml ]"
CS=$(new); printf '#!/bin/bash\n/bin/cp "$@"\nlast="${@: -1}"; prev="${@: -2:1}"\ncase "$last" in */.harness-backup/*/deny.toml) printf x >> "$prev";; esac\n' > "$CS/cp"; chmod +x "$CS/cp"
gostack; out=$(UPIN='y\n' PATH="$CS:$PATH" up "$d" --no-commit)
check "rust-only: a file that changes after its backup copy is kept and reported while the others are removed" "[ -f $d/deny.toml ] && [ ! -e $d/rust-toolchain.toml ] && [ ! -e $d/.github/workflows/ci.yml ] && printf '%s' \"\$out\" | grep -qF 'kept deny.toml (Rust only, but you changed it)'"
CB=$(new); printf '#!/bin/bash\n/bin/cp "$@"\nlast="${@: -1}"\ncase "$last" in */.harness-backup/*/deny.toml) printf x >> "$last";; esac\n' > "$CB/cp"; chmod +x "$CB/cp"
gostack; out=$(UPIN='y\n' PATH="$CB:$PATH" up "$d" --no-commit)
check "rust-only: a backup copy that differs from the file keeps it and says no matching backup copy" "[ -f $d/deny.toml ] && [ ! -e $d/rust-toolchain.toml ] && [ ! -e $d/.github/workflows/ci.yml ] && printf '%s' \"\$out\" | grep -qF 'kept deny.toml (Rust only, no matching backup copy)'"
RMSHIM=$(new) || exit 1; printf '#!/bin/bash\nfor a in "$@"; do case "$a" in deny.toml) echo "rm: simulated failure" >&2; exit 1;; esac; done\nexec /bin/rm "$@"\n' > "$RMSHIM/rm"; chmod +x "$RMSHIM/rm"
gostack; out=$(UPIN='y\n' PATH="$RMSHIM:$PATH" up "$d" --no-commit); B=$(bk "$d")
check "rust-only: a failing removal stops the upgrade, says where the backup is and lists nothing removed that still exists" "! printf '%s' \"\$out\" | grep -q 'removed deny.toml' && printf '%s' \"\$out\" | grep -qF 'Could not remove deny.toml.' && printf '%s' \"\$out\" | grep -qF \"Upgrade stopped part way. Your old files are in \${B%/}\""
d=$(repo_install); setstack "$d" Go; age "$d" .claude/agents/techmarine.md "old dev"; git -C "$d" add -A >/dev/null; git -C "$d" commit -qm installed
n0=$(git -C "$d" rev-list --count HEAD); out=$(UPIN='n\ny\n' up "$d")
check "rust-only: exactly one answer is read for the offer, the next reaches the commit question" "three_here $d && [ \$(git -C $d rev-list --count HEAD) -gt $n0 ] && git -C $d log -1 --format=%s | grep -q Upgrade"
d=$(repo_install); setstack "$d" Go; git -C "$d" add -A >/dev/null; git -C "$d" commit -qm installed; mv "$d/.git" "$d/.git-away"; mkdir "$d/.git"; echo "gitdir: /nonexistent" > "$d/.git/HEAD"
out=$(UPIN='y\n' up "$d" --no-commit)
check "rust-only: a .git that git cannot use keeps the file as uncommitted" "! printf '%s' \"\$out\" | grep -q 'removed' && [ -f $d/deny.toml ]"
gitgo() { d=$(repo_install); setstack "$d" Go; age "$d" .claude/agents/techmarine.md "old dev"; git -C "$d" add -A >/dev/null; git -C "$d" commit -qm installed; n0=$(git -C "$d" rev-parse HEAD); }
RMSET=$'.github/workflows/ci.yml\ndeny.toml\nrust-toolchain.toml'
gitgo; out=$(UPIN='y\ny\n' up "$d")
check "rust-only: y then y commits the removal, so HEAD lacks the three files" "three_gone $d && ! git -C $d cat-file -e HEAD:deny.toml 2>/dev/null && ! git -C $d cat-file -e HEAD:rust-toolchain.toml 2>/dev/null && ! git -C $d cat-file -e HEAD:.github/workflows/ci.yml 2>/dev/null && printf '%s' \"\$out\" | grep -q '^Committed '"
check "rust-only: the commits delete exactly the three removed paths and change only the two other upgraded paths" "[ \"\$(git -C $d diff --name-only --diff-filter=D $n0 HEAD | sort)\" = \"\$RMSET\" ] && [ \"\$(git -C $d diff --name-only --diff-filter=M $n0 HEAD)\" = \"\$(printf '%s\\n%s' .claude/agents/techmarine.md .claude/harness-base/manifest.sha256)\" ]"
check "rust-only: nothing is left staged and only untracked files remain after the commit" "git -C $d diff --cached --quiet && [ -z \"\$(git -C $d status --porcelain --untracked-files=no)\" ]"
gitgo; git -C "$d" rm -q --cached deny.toml; git -C "$d" commit -qm untrack; n0=$(git -C "$d" rev-parse HEAD); out=$(UPIN='y\ny\n' up "$d")
check "rust-only: removing an untracked file does not break the commit and the file stays out of it" "[ ! -e $d/deny.toml ] && printf '%s' \"\$out\" | grep -q '^Committed ' && [ \"\$(git -C $d diff --name-only --diff-filter=D $n0 HEAD | sort)\" = \"\$(printf '%s\n%s' .github/workflows/ci.yml rust-toolchain.toml)\" ] && ! git -C $d diff --name-only $n0 HEAD | grep -qx deny.toml"
gitgo; out=$(UPIN='y\n' up "$d" --no-commit)
check "rust-only: with no-commit the removal happens and nothing is staged or committed" "three_gone $d && [ \"\$(git -C $d rev-parse HEAD)\" = $n0 ] && git -C $d diff --cached --quiet"
gitgo; mkdir -p "$d/.git/hooks"; printf '#!/bin/sh\n[ "$(git rev-list --count HEAD)" -gt 3 ] && [ ! -e "$(git rev-parse --git-path ran)" ] || exit 0\n: > "$(git rev-parse --git-path ran)"\ngit checkout -q HEAD~1 -- deny.toml && git commit -q --amend --no-edit\nexit 0\n' > "$d/.git/hooks/post-commit"; chmod +x "$d/.git/hooks/post-commit"; out=$(UPIN='y\ny\n' up "$d")
check "rust-only: a hook that brings a removed file back into HEAD is reported, not claimed as done" "printf '%s' \"\$out\" | grep -q 'no longer there' && printf '%s' \"\$out\" | grep -q 'The removed files are only in the backup, ' && ! printf '%s' \"\$out\" | grep -q '^Committed '"
SH=$(new); printf '#!/bin/sh\ncase " $* " in *" ls-files "*) [ -e "$2/deny.toml" ] || printf "k = ghp_abcdefghijklmnopqrstuvwxyz0123456789AB\\n" > "$2/deny.toml" ;; esac\nexec "$REAL_GIT" "$@"\n' > "$SH/git"; chmod +x "$SH/git"
gitgo; out=$(REAL_GIT=$(command -v git) PATH="$SH:$PATH" UPIN='y\ny\n' up "$d")
check "rust-only: a removed path that reappears with a secret before the commit is caught by the secret check" "printf '%s' \"\$out\" | grep -q 'deny.toml looks like it holds a secret' && ! printf '%s' \"\$out\" | grep -q '^Committed ' && [ \"\$(git -C $d rev-parse HEAD)\" = $n0 ]"
gitgo; mv "$d" "$d&x"; d="$d&x"; mkdir -p "$d/.git/hooks"; printf '#!/bin/sh\n[ "$(git rev-list --count HEAD)" -gt 3 ] && [ ! -e "$(git rev-parse --git-path ran)" ] || exit 0\n: > "$(git rev-parse --git-path ran)"\ngit checkout -q HEAD~1 -- deny.toml && git commit -q --amend --no-edit\nexit 0\n' > "$d/.git/hooks/post-commit"; chmod +x "$d/.git/hooks/post-commit"; out=$(UPIN='y\ny\n' up "$d")
check "rust-only: an ampersand in the target path is printed as written in the hook message" "printf '%s' \"\$out\" | grep -qF 'only in the backup, $d/.harness-backup/'"
RS=$(new); printf '#!/bin/bash\nfor a in "$@"; do p="$(pwd -P)/$a"; case "$a" in /*) p="$a";; esac; for r in $RMRELS; do case "$p" in */"$r") b=$(echo "${p%%/$r}"/.harness-backup/*/"$r"); { [ -f "$b" ] && cmp -s "$p" "$b"; } || echo "$p" >> "$RMLOG";; esac; done; done\nexec /bin/rm "$@"\n' > "$RS/rm"; chmod +x "$RS/rm"
seed_rng 20260112; answers=('y' 'yes' 'YES' ' Y ' 'n' 'no' '' 'maybe' 'y es' 'yess'); yesn=(1 1 1 1 0 0 0 0 0 0); files=("${RUST_ONLY_RELS[@]}")
bad=0; viol=0; nyes=0; nno=0
for ((n=0;n<30;n++)); do
  gostack; ai=$((RANDOM % ${#answers[@]})); st=(); orig=()
  for f in "${files[@]}"; do
    cp "$d/$f" "$d/$f.orig"; orig+=("$d/$f.orig")
    case $((RANDOM % 4)) in
      0) st+=(unchanged);;
      1) st+=(changed); echo "mine $RANDOM" > "$d/$f"; cp "$d/$f" "$d/$f.orig";;
      2) st+=(link); rm "$d/$f"; ln -s /etc/hostname "$d/$f";;
      3) st+=(missing); rm "$d/$f";;
    esac
  done
  : > "$d/rmlog"
  out=$(printf '%s\n' "${answers[$ai]}" | RMRELS="${RUST_ONLY_RELS[*]}" RMLOG="$d/rmlog" PATH="$RS:$PATH" env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade --no-commit "$d" 2>&1); B=$(bk "$d")
  [ -s "$d/rmlog" ] && viol=$((viol+1))
  [ "${yesn[$ai]}" = 1 ] && nyes=$((nyes+1)) || nno=$((nno+1))
  for i in 0 1 2; do
    f="${files[$i]}"
    if [ "${yesn[$ai]}" = 1 ] && [ "${st[$i]}" = unchanged ]; then
      { [ ! -e "$d/$f" ] && [ ! -L "$d/$f" ] && cmp -s "${orig[$i]}" "$B/$f"; } || bad=$((bad+1))
    else
      case "${st[$i]}" in
        link) [ -L "$d/$f" ] || bad=$((bad+1));;
        missing) [ ! -e "$d/$f" ] && [ ! -L "$d/$f" ] || bad=$((bad+1));;
        *) cmp -s "${orig[$i]}" "$d/$f" || bad=$((bad+1));;
      esac
    fi
  done
done
check "rust-only: property: no removal without a yes, a yes removes exactly the unchanged files, changed and link files stay, each removed file is byte-equal in the backup (30 seeded cases)" "[ $bad -eq 0 ] && [ $nyes -gt 5 ] && [ $nno -gt 5 ]"
check "rust-only: property: a removal happens only after its backup copy exists and equals it (30 seeded cases)" "[ $viol -eq 0 ]"
seed_rng 20260113; bad=0; ncommit=0; ntracked=0
for ((n=0;n<12;n++)); do
  gitgo; want=$'.claude/agents/techmarine.md\n.claude/harness-base/manifest.sha256'; any_tr=0
  for f in "${RUST_ONLY_RELS[@]}"; do
    tr=$((RANDOM % 2)); pr=$((RANDOM % 2))
    [ $tr = 0 ] && git -C "$d" rm -q --cached "$f"
    [ $pr = 0 ] && rm "$d/$f"
    [ $tr = 0 ] && git -C "$d" commit -qm "untrack $f"
    [ $tr = 1 ] && [ $pr = 1 ] && { want+=$'\n'"$f"; any_tr=1; }
  done
  n0=$(git -C "$d" rev-parse HEAD); UPIN='y\ny\n' up "$d" >/dev/null
  got=$(git -C "$d" diff --name-only "$n0" HEAD | sort); exp=$(printf '%s\n' "$want" | sort)
  [ "$got" = "$exp" ] && git -C "$d" diff --cached --quiet || bad=$((bad+1))
  ncommit=$((ncommit+1)); ntracked=$((ntracked+any_tr))
done
check "rust-only: property: the commits hold exactly the written paths plus the tracked removed paths and nothing is left staged (12 seeded cases)" "[ $bad -eq 0 ] && [ $ncommit -eq 12 ] && [ $ntracked -gt 3 ]"

FX=$(new) || exit 1; git -C "$ROOT" archive HEAD | tar -x -C "$FX"
FX2=$(new) || exit 1; git -C "$ROOT" archive HEAD | tar -x -C "$FX2"
fxrun() { (cd "$1" && shift && env -u CLAUDECODE bash install.sh --no-commit "$@" 2>&1); }
rm -rf "$FX/CLAUDE.md" "$FX/.claude" "$FX/.github/scripts"
out=$(ans "Bash, Python, jq" | fxrun "$FX")
check "factory copy: a fresh install with the stack Bash, Python, jq writes none of the three Rust-only files" "grep -q '^- Stack: Bash, Python, jq' $FX/CLAUDE.md && none_of $FX"
out=$(fxrun "$FX2" </dev/null)
check "factory copy: a plain re-run of the copy as committed writes none of the three Rust-only files and uses its recorded stack" "none_of $FX2 && printf '%s' \"\$out\" | grep -q 'Stack: Bash, Python, jq'"
SKIP_PHRASE='skips `rust-toolchain.toml`, `deny.toml` and `ci.yml`'
has_phrase() { grep -qF -- "$2" "$1"; }
RM_COPY=$(new)/README.md; sed 's/ and `ci.yml`//' "$ROOT/README.md" > "$RM_COPY"
check "readme: the non-Rust line names all three Rust-only files" 'has_phrase "$ROOT/README.md" "$SKIP_PHRASE"'
check "installer.md: the non-Rust line names all three Rust-only files" 'has_phrase "$ROOT/docs/installer.md" "$SKIP_PHRASE"'
check "readme: the skip phrase check fails on a copy with ci.yml dropped from it" '! has_phrase "$RM_COPY" "$SKIP_PHRASE"'
check "readme: edit ci.yml is scoped to a Rust stack" 'has_phrase "$ROOT/README.md" "only for a Rust stack"'
check "installer.md: edit ci.yml is scoped to a Rust stack" 'has_phrase "$ROOT/docs/installer.md" "only for a Rust stack"'
check "installer.md: the answer ignores case and surrounding spaces" 'has_phrase "$ROOT/docs/installer.md" "case and surrounding spaces are ignored"'
check "installer.md: the Windows kept line is for each unchanged Rust-only file when a Stack line is recorded" 'has_phrase "$ROOT/docs/installer.md" "for each unchanged Rust-only file when a Stack line is recorded"'
check "readme: the answer rule is described once, in installer.md" '! has_phrase "$ROOT/README.md" "case and surrounding spaces"'
LP=$(mktemp -d); mkdir -p "$LP/.github/scripts"
seed_rng 20260301; pool=(a b Z 9 . - _ '*' '?' '[' ']' ':' '/'); bad=0; nplain=0; nglob=0
for ((n=0;n<40;n++)); do
  name=x; for ((k=RANDOM%5;k>=0;k--)); do name+=${pool[RANDOM % ${#pool[@]}]}; done; name+=z
  printf '%s\n' "$name" > "$LP/.github/scripts/lock-files.txt"
  case "$name" in *[*?\[\]:/]*) want=0; nglob=$((nglob+1));; *) want=1; nplain=$((nplain+1));; esac
  echo line > "$LP/${name##*/}"
  got=$( SRC="$LP"; TARGET="$LP"; prefix=x; eval "$(grep -E '^(g|in_head)\(\)' "$ROOT/install.sh")"; eval "$(sed -n '/^weight() {/,/^}/p' "$ROOT/install.sh")"; weight "${name##*/}" 2>&1 )
  [ "$got" = "$((1-want))" ] || bad=$((bad+1))
done
rm -rf "$LP"
check "git: property: install.sh skips a file named by a lock-files.txt entry exactly when the entry is a plain file name (40 seeded cases, $nplain plain, $nglob with * ? [ ] : or /)" "[ $bad -eq 0 ] && [ $nplain -gt 0 ] && [ $nglob -gt 0 ]"
d=$(new); base_install "$d"; e=$(new); base_install "$e"; echo "my review rules" > "$e/REVIEW.md"; up "$e" >/dev/null
check "REVIEW.md is copied to a new project and an upgrade keeps an edited one" "cmp -s $ROOT/template/REVIEW.md $d/REVIEW.md && [ \"\$(cat $e/REVIEW.md)\" = 'my review rules' ]"
d=$(new); base_install "$d"
check "parallel items: a new install gets the guide and no docs/plan/items folder, so the gate stays in single-plan mode" "cmp -s $ROOT/template/docs/parallel-items.md $d/docs/parallel-items.md && [ ! -e $d/docs/plan/items ]"
d=$(new); old_install "$d"; echo "my plan" >> "$d/docs/plan/plan.md"; printf '2026-01-01\nabc\n' > "$d/docs/plan/APPROVED"; cp "$d/docs/plan/plan.md" "$d/plan.keep"; cp "$d/docs/plan/APPROVED" "$d/marker.keep"
up "$d" >/dev/null
check "parallel items: an upgrade adds the guide, creates no items folder and leaves the plan and marker untouched (AC-18)" "[ -f $d/docs/parallel-items.md ] && [ ! -e $d/docs/plan/items ] && cmp -s $d/docs/plan/plan.md $d/plan.keep && cmp -s $d/docs/plan/APPROVED $d/marker.keep"

AF=$(new)/answers
answers() { printf 'name=%s\npurpose=%s\nstack=%s\ntest=%s\nlint=%s\ndeploy=%s\n' "$@" > "$AF"; }
ans_run() { env -u CLAUDECODE timeout 60 bash "$ROOT/install.sh" --answers "$AF" "$@" 2>&1; }
answers 'My App' 'A test app' Go 'go test ./...' 'go vet ./...' 'a server'
d=$(repo); out=$(printf 'y\nsentinel\n' | { ans_run "$d"; echo "left:$(cat | tr '\n' ,)"; })
check "answers: all six are recorded" "grep -qx -- '- Name: My App' $d/CLAUDE.md && grep -qx -- '- Purpose: A test app' $d/CLAUDE.md && grep -qx -- '- Stack: Go' $d/CLAUDE.md && grep -qx -- '- Test command: go test ./...' $d/CLAUDE.md && grep -qx -- '- Lint command: go vet ./...' $d/CLAUDE.md && grep -qx -- '- Deploy: a server' $d/CLAUDE.md"
check "answers: the file's stack decides the Rust-only files" "[ ! -e $d/deny.toml ] && [ -f $d/.claude/settings.json ]"
check "answers: nothing is asked or read from standard input, so nothing is committed" "printf '%s' \"\$out\" | grep -q '^left:y,sentinel,' && ! printf '%s' \"\$out\" | grep -q 'A few questions' && [ \"\$(git -C $d rev-list --count HEAD)\" = 1 ]"
d=$(repo); ans_run --commit "$d" >/dev/null
check "answers: --commit still commits" "[ \"\$(git -C $d rev-list --count HEAD)\" -gt 1 ]"
out=$(ans_run "$d"); rc=$?
check "answers: a set-up project keeps its answers and says the file was not used" "[ $rc -eq 0 ] && printf '%s' \"\$out\" | grep -q 'The answers file was not used'"
w=$(new); printf '#!/bin/sh\nexec %s "$@"\n' "$(command -v git)" > "$w/git"; printf '#!/bin/sh\ncat > %s/hook-input\n' "$w" > "$w/hook"; chmod +x "$w/git" "$w/hook"
d=$(repo); cp "$w/hook" "$d/.git/hooks/pre-commit"; echo typed | ans_run --commit "$d" >/dev/null
check "answers: a git hook gets no input either" "[ -f $w/hook-input ] && [ ! -s $w/hook-input ]"

d=$(new); x=$(new); hostile="\$(touch $x/a) \`touch $x/b\`; touch $x/c \${HOME} * \\n %s &"
answers "$hostile" "$hostile" Go "$hostile" "$hostile" "$hostile"
ans_run "$d" >/dev/null
check "answers: shell syntax is recorded as text and never run" "[ -z \"\$(ls -A $x)\" ] && [ \$(grep -cF -- \"\$hostile\" $d/CLAUDE.md) -eq 5 ]"
printf 'deploy=d\r\nlint= l \r\n\r\ntest=a=b\r\nstack=Go\r\npurpose=p\r\nname=n' > "$AF"; d=$(new); ans_run "$d" >/dev/null
check "answers: any order, CRLF, blank lines, no last newline, = and outer spaces in a value" "grep -qx -- '- Name: n' $d/CLAUDE.md && grep -qx -- '- Test command: a=b' $d/CLAUDE.md && grep -qx -- '- Lint command:  l ' $d/CLAUDE.md && grep -qx -- '- Deploy: d' $d/CLAUDE.md"

HIDDEN=()
for cp in $(seq 128 159); do printf -v c '\\302\\%03o' "$cp"; printf -v c "$c"; HIDDEN+=("$c"); done
for t in '\200\252' '\200\253' '\200\254' '\200\255' '\200\256' '\201\246' '\201\247' '\201\250' '\201\251'; do printf -v c "\\342$t"; HIDDEN+=("$c"); done
printf '%s\n' "${HIDDEN[@]}" > "$CACHE/hidden"
no_hidden() { ! LC_ALL=C grep -aqF -f "$CACHE/hidden" "$@"; }
without_hidden() {
  local LC_ALL=C s=$1 was='' h
  while [ "$s" != "$was" ]; do was=$s; for h in "${HIDDEN[@]}"; do s=${s//"$h"/}; done; done
  printf '%s' "$s"
}
d=$(new); answers n p Go t l d; ans_run "$d" >/dev/null
seed_rng 20260421; bad=0; dirtied=0
gen_bytes() {
  local i c n=$((RANDOM % 12)); BYTES="x"
  for ((i = 0; i < n; i++)); do
    c=$((RANDOM % 255 + 1)); [ "$c" != 10 ] || c=13
    printf -v c '%03o' "$c"; printf -v c "\\$c"
    ((RANDOM % 8)) || { pick "${HIDDEN[@]}"; c=$PICK; }
    if ((RANDOM % 2)); then BYTES="$BYTES$c"; else BYTES="$c$BYTES"; fi
  done
}
for ((n = 0; n < 100; n++)); do
  vals=(); for k in 0 1 2 3 4 5; do gen_bytes; vals+=("$BYTES"); done
  answers "${vals[@]}"; ans_run --reconfigure "$d" >/dev/null
  i=0; for label in Name Purpose Stack 'Test command' 'Lint command' Deploy; do
    t=$(printf '%s' "${vals[$i]}" | LC_ALL=C tr -d '[:cntrl:]'); [ "$(without_hidden "$t")" = "$t" ] || dirtied=$((dirtied+1))
    want="- $label: $(without_hidden "$t")"; i=$((i+1))
    LC_ALL=C grep -aqxF -- "$want" "$d/CLAUDE.md" || bad=$((bad+1))
  done
done
check "answers: property: any answer text reaches CLAUDE.md unchanged apart from control characters and bidi overrides (100 seeded cases, $dirtied values with one)" "[ $bad -eq 0 ] && [ $dirtied -gt 0 ]"

d=$(new); echo '{}' > "$d/package.json"; before=$(tree_of "$d")
refused_with() { out=$(echo typed | ans_run "${@:2}" "$d"); rc=$?; [ $rc -ne 0 ] && [ $rc -ne 124 ] && printf '%s' "$out" | grep -qF -- "$1" && [ "$(tree_of "$d")" = "$before" ]; }
good() { answers n p Go t l d; }
good; sed -i '/^lint=/d' "$AF"; check "answers: a missing answer is refused" "refused_with 'no answer for lint'"
good; echo 'name=again' >> "$AF"; check "answers: a repeated answer is refused" "refused_with 'line 7: name is given twice'"
good; echo 'nmae=typo' >> "$AF"; check "answers: an unknown key is refused" "refused_with 'line 7: unknown answer'"
good; echo 'just text' >> "$AF"; check "answers: a line with no = is refused" "refused_with 'line 7: unknown answer'"
good; sed -i "s/^stack=.*/stack=$(printf '\t ')/" "$AF"; check "answers: a blank answer is refused, never defaulted" "refused_with 'line 3: no answer for stack'"
good; rm "$AF"; check "answers: a missing file is refused" "refused_with 'answers file'"
mkfifo "$AF"; check "answers: a named pipe is refused without waiting on it" "refused_with 'answers file'"
rm "$AF"; mkdir "$AF"; check "answers: a folder is refused" "refused_with 'answers file'"
rmdir "$AF"; ln -s /dev/null "$AF"; check "answers: a device is refused" "refused_with 'answers file'"
rm "$AF"; good
check "answers: not used with --upgrade" "refused_with '--upgrade keeps the recorded answers' --upgrade"
check "answers: given twice is refused" "refused_with 'only be given once' --answers $AF"
out=$(ans_run "$d" --answers </dev/null); rc=$?
check "answers: --answers with no file name is refused" "[ $rc -eq 2 ] && [ \"\$(tree_of $d)\" = \"\$before\" ]"
W=$(new); cp -R "$ROOT/install.sh" "$ROOT/prebase-files.txt" "$ROOT/template" "$W/"; chmod -R a+rX "$W"; chmod a+rx "$(dirname "$AF")"
as_user() { env -u CLAUDECODE ${UNPRIV[@]+"${UNPRIV[@]}"} bash "$W/install.sh" "$@" 2>&1; }
good; chmod 000 "$AF"; u=$(new); hand_over "$u"; ub=$(tree_of "$u"); out=$(as_user --answers "$AF" "$u"); rc=$?
check "answers: an unreadable file is refused" "[ $rc -ne 0 ] && printf '%s' \"\$out\" | grep -qF 'answers file' && [ \"\$(tree_of $u)\" = \"\$ub\" ]"
chmod 644 "$AF"

bad=0; seed_rng 20260422
for ((n = 0; n < 40; n++)); do
  good; k=$((RANDOM % 6 + 1))
  case $((RANDOM % 4)) in
    0) sed -i "${k}d" "$AF" ;; 1) sed -n "${k}p" "$AF" > "$AF.l"; cat "$AF.l" >> "$AF" ;;
    2) sed -i "${k}s/^/x/" "$AF" ;; 3) sed -i "${k}s/=.*/=/" "$AF" ;;
  esac
  refused_with 'Nothing was changed' || bad=$((bad+1))
done
check "answers: property: a refused run changes no file (40 seeded broken files)" "[ $bad -eq 0 ]"

good; d=$(new); ans_run "$d" >/dev/null
check "write check: a successful install leaves no probe behind" "[ \"\$(cd $d && find . -type f -o -type d -empty | grep -v '^./.claude/harness-base/' | sed 's,^\./,,' | LC_ALL=C sort)\" = \"\$(cd $ROOT/template && find . -type f ! -name rust-toolchain.toml ! -name deny.toml ! -path ./.github/workflows/ci.yml | sed 's,^\./,,' | LC_ALL=C sort)\" ]"

w=$(new); for c in mkdir mktemp; do printf '#!/bin/sh\ncase "$*" in */.claude*) exit 1 ;; esac\nexec %s "$@"\n' "$(command -v $c)" > "$w/$c"; chmod +x "$w/$c"; done
d=$(new); before=$(tree_of "$d"); out=$(PATH="$w:$PATH" ans_run "$d"); rc=$?
check "write check: a refused folder stops a first install before anything is written" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'Cannot write to .*\.claude.*nothing was changed' && [ \"\$(tree_of $d)\" = \"\$before\" ]"
cmd=$(printf '%s\n' "$out" | sed -n 's/^  bash /bash /p'); eval "$cmd" </dev/null >/dev/null 2>&1
check "write check: the command it prints installs from a terminal" "grep -qx -- '- Name: n' $d/CLAUDE.md && [ -f $d/.claude/settings.json ]"
d="$(new)/a b'c"; mkdir "$d"; out=$(cd "$(dirname "$AF")" && printf '' | env -u CLAUDECODE PATH="$w:$PATH" bash "$ROOT/install.sh" --no-commit --answers "$(basename "$AF")" "$d" 2>&1)
cmd=$(printf '%s\n' "$out" | sed -n 's/^  bash /bash /p'); (cd / && eval "$cmd" </dev/null >/dev/null 2>&1)
check "write check: the command keeps the flags and quotes odd paths, with the answers file made absolute" "printf '%s' \"\$cmd\" | grep -q -- '--no-commit --answers /' && grep -qx -- '- Name: n' \"$d/CLAUDE.md\""

d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old techmarine"; before=$(tree_of "$d")
out=$(env -u CLAUDECODE PATH="$w:$PATH" bash "$ROOT/install.sh" --upgrade "$d" </dev/null 2>&1); rc=$?
check "write check: an upgrade stops before the backup when a folder refuses writes" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'Cannot write to .*nothing was changed' && printf '%s' \"\$out\" | grep -q -- '  bash .*install.sh --upgrade ' && [ \"\$(tree_of $d)\" = \"\$before\" ]"

unwritable() {
  u=$(new); case "${4-}" in --upgrade|--reconfigure) base_install "$u"; age "$u" .claude/agents/techmarine.md "old techmarine" ;; esac
  chmod 755 "$u"; (cd "$u" && eval "$2"); hand_over "$u"; ub=$(tree_of "$u"); out=$(as_user "${@:4}" "$u" </dev/null); rc=$?
  check "write check: $1" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qF -- \"Cannot write to $u/$3\" && [ \"\$(tree_of $u)\" = \"\$ub\" ]"
}
unwritable "a first install into a read-only folder" 'chmod 555 .' "" --answers "$AF"
unwritable "a first install with a read-only .claude" 'mkdir .claude; chmod 555 .claude' .claude --answers "$AF"
unwritable "an upgrade with a read-only file to replace" 'chmod 444 .claude/agents/techmarine.md' .claude/agents/techmarine.md --upgrade
unwritable "an upgrade with a read-only agents folder" 'chmod 555 .claude/agents' .claude/agents --upgrade
unwritable "an upgrade with a read-only base record" 'chmod 444 .claude/harness-base/manifest.sha256' .claude/harness-base/manifest.sha256 --upgrade
unwritable "--reconfigure with a read-only CLAUDE.md" 'chmod 444 CLAUDE.md' CLAUDE.md --reconfigure --answers "$AF"
unwritable "an upgrade with a file where the backup folder goes" 'echo x > .harness-backup' .harness-backup --upgrade

eval "$(sed -n -e '/^strip_hidden() {$/,/^}$/p' -e '/^clean() /p' -e '/^clean_answer() /p' -e '/^shown_path() /p' "$ROOT/install.sh")"
SAFE=(a ' ' $'\n' $'\303\251' $'\303\200' $'\360\237\230\200' $'\342\200\224' $'\342\200\251' $'\342\200\257' $'\342\201\245' $'\342\201\252' $'\302\240' $'\304\200' $'\200' $'\237' $'\377' '\' '%' '*' x)
same_bytes() { printf '%s' "$1" > "$CACHE/want"; printf '%s' "$2" | "$3" > "$CACHE/got" && cmp -s "$CACHE/want" "$CACHE/got"; }
all="$(printf '%s' "${HIDDEN[@]}")"
for f in clean clean_answer; do
  check "hidden: $f removes every listed character" "same_bytes ab 'a${all}b' $f"
  check "hidden: $f removes a character that appears only once another is taken out" "same_bytes ab \$'a\\302\\302\\302\\233\\233\\233b' $f && same_bytes ab \$'a\\342\\200\\302\\205\\256b' $f && same_bytes ab \$'a\\302\\342\\200\\256\\233b' $f && same_bytes ab \$'a\\302\\033\\233b' $f"
  check "hidden: $f leaves accents, emoji, neighbouring characters and stray bytes unchanged, in any locale" "t=\$(printf '%s' \"\${SAFE[@]}\" | LC_ALL=C tr -d '\\n'); same_bytes \"\$t\" \"\$t\" $f && LC_ALL=C.UTF-8 same_bytes \"\$t\" \"\$t\" $f"
done
check "hidden: clean keeps newlines, with or without a last one" "same_bytes \$'a\\n\\nb\\n\\n' \$'a\\302\\205\\n\\nb\\n\\n' clean && same_bytes \$'a\\nb' \$'a\\n\\342\\200\\256b' clean && same_bytes '' '' clean && same_bytes \$'\\n' \$'\\n' clean"
check "hidden: a shown path does not join a character across a removed newline" "[ \"\$(shown_path \$'a\\302\\n\\233b')\" = ab ]"
PIECES=($'\302' $'\342' $'\200' $'\201' $'\205' $'\233' $'\252' $'\256' $'\246' $'\251' $'\342\200' $'\033' $'\n' a $'\303\251')
seed_rng 20261229; bad=0; joined=0
for ((n = 0; n < 300; n++)); do
  soup=''; for ((i = RANDOM % 12; i > 0; i--)); do pick "${PIECES[@]}"; soup="$soup$PICK"; done
  mixed=''; want=''
  for ((i = RANDOM % 8; i > 0; i--)); do
    pick "${SAFE[@]:0:13}"; mixed="$mixed$PICK"; want="$want$PICK"
    ((RANDOM % 2)) || { pick "${HIDDEN[@]}"; mixed="$mixed$PICK"; }
  done
  for f in clean clean_answer; do
    printf '%s' "$soup" | $f > "$CACHE/got"; no_hidden "$CACHE/got" || bad=$((bad+1))
    exp=$want; [ $f = clean ] || exp=${exp//$'\n'/}
    same_bytes "$exp" "$mixed" $f || bad=$((bad+1))
  done
  printf '%s' "$soup" | LC_ALL=C tr -d '[:cntrl:]' | no_hidden || joined=$((joined+1))
done
check "hidden: property: no listed character is left, and text without them is unchanged (300 seeded cases, $joined dirty)" "[ $bad -eq 0 ] && [ $joined -gt 0 ]"

kept=$'Caf\303\251 \360\237\230\200'
dirty=$'Ca\302\233f\303\251 \342\200\256\360\237\230\200\302\342\201\246\205'
d=$(new); answers "$dirty" "$dirty" Go "$dirty" "$dirty" "$dirty"; ans_run "$d" >/dev/null
check "hidden: answers from a file reach CLAUDE.md without them" "no_hidden $d/CLAUDE.md && [ \$(grep -cF -- \"\$kept\" $d/CLAUDE.md) -eq 5 ]"
d=$(new); printf '%s\n' "$dirty" "$dirty" Go "$dirty" "$dirty" "$dirty" | bash "$ROOT/install.sh" "$d" >/dev/null 2>&1
check "hidden: typed answers reach CLAUDE.md without them" "no_hidden $d/CLAUDE.md && [ \$(grep -cF -- \"\$kept\" $d/CLAUDE.md) -eq 5 ]"
odd="$(new)/$(printf 'a\302\233b\342\200\256c')"
out=$(LC_ALL=C.UTF-8 bash "$ROOT/install.sh" "$odd" 2>&1); rc=$?
check "hidden: a missing target folder is named without them" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'Target folder not found: .*/abc' && printf '%s' \"\$out\" | no_hidden"
mkdir "$odd"; echo file > "$odd/docs"
out=$(LC_ALL=C.UTF-8 bash "$ROOT/install.sh" --no-commit "$odd" </dev/null 2>&1); rc=$?
check "hidden: the command to run again names the folder without raw ones" "[ $rc -ne 0 ] && printf '%s' \"\$out\" | grep -q '^  bash ' && printf '%s' \"\$out\" | no_hidden"
rm "$odd/docs"
at_prompt() { printf "$1" | LC_ALL=C.UTF-8 script -qec "bash $(printf '%q' "$ROOT/install.sh") $(LC_ALL=C; printf '%q' "$2")" /dev/null 2>&1; }
out=$(at_prompt '\n\n\n\n\n\n' "$odd")
check "hidden: the project name offered at the prompt is shown without them" "printf '%s' \"\$out\" | grep -q 'Project name \[abc\]' && printf '%s' \"\$out\" | no_hidden"
top="$(new)/"$'a\302\233b\342\200\256c\033d\ne'; repo "$(mkdir "$top" && printf '%s' "$top")" >/dev/null
out=$(at_prompt '\n\n\n\n\n\nn\n' "$top")
check "hidden: the commit question names the repository without them" "printf '%s' \"\$out\" | grep -q 'Commit these .* repo at .*/abcde (only these' && printf '%s' \"\$out\" | no_hidden && ! printf '%s' \"\$out\" | grep -q \$'\\e'"
out=$(LC_ALL=C.UTF-8 bash "$ROOT/install.sh" $'-x\302\233y\342\200\256z' 2>&1); rc=$?
check "hidden: an unknown option is named without them" "[ $rc -eq 2 ] && printf '%s' \"\$out\" | grep -q '^Unknown option: -xyz ' && printf '%s' \"\$out\" | no_hidden"
p=$(new); locked="$p/"$'a\302\233b\342\200\256c'; mkdir "$locked"; hand_over "$p"; chmod 000 "$locked"; out=$(LC_ALL=C.UTF-8 as_user "$locked"); rc=$?; chmod 700 "$locked"
check "hidden: a folder that cannot be opened is named without them" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'Cannot open the target folder: .*/abc' && printf '%s' \"\$out\" | no_hidden"

if bwrap --dev-bind / / true 2>/dev/null; then
  d=$(new); mkdir "$d/.claude"; : > "$d/.claude/settings.local.json"; before=$(tree_of "$d")
  out=$(env -u CLAUDECODE bwrap --dev-bind / / --ro-bind "$d/.claude" "$d/.claude" bash "$ROOT/install.sh" --answers "$AF" "$d" 2>&1); rc=$?
  check "write check: a read-only mount over .claude stops the install before CLAUDE.md is written" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q 'Cannot write to' && [ \"\$(tree_of $d)\" = \"\$before\" ]"
fi

bad=0; seed_rng 20260423
mapfile -t DIRS < <(cd "$ROOT/template" && find . -mindepth 1 -type d ! -name workflows | sed 's,^\./,,' | LC_ALL=C sort)
for ((n = 0; n < 20; n++)); do
  d=$(new); rel=${DIRS[RANDOM % ${#DIRS[@]}]}; mkdir -p "$d/$(dirname "$rel")"; echo block > "$d/$rel"
  before=$(tree_of "$d"); out=$(ans_run "$d"); rc=$?
  [ $rc -eq 1 ] && [ "$(tree_of "$d")" = "$before" ] || bad=$((bad+1))
done
check "write check: property: a file standing in for any template folder refuses the run and changes nothing (20 seeded cases)" "[ $bad -eq 0 ]"
good
gap() {
  d=$(new); X=$(new); echo "owner" > "$X/file"; mkdir "$X/dir"; (cd "$d" && eval "$1"); xb=$(tree_of "$X"); g=$(new)
  printf '#!/bin/sh\n%s "$@" || exit 1\nif [ "$1" = -p ] && [ ! -e %s/done ]; then : > %s/done; cd %s && X=%s && { %s; }; fi\n' "$(command -v mkdir)" "$g" "$g" "$d" "$X" "$2" > "$g/mkdir"; chmod +x "$g/mkdir"
  out=$(PATH="$g:$PATH" ans_run "$d"); rc=$?
}
outside_same() { [ -e "$g/done" ] && [ "$(tree_of "$X")" = "$xb" ]; }
gap : 'mkdir -p .claude; ln -s "$X/file" .claude/settings.json'
check "write gap: a planned path swapped for a link is not written through" "outside_same && [ -L $d/.claude/settings.json ]"
gap : 'mv .claude .claude.moved 2>/dev/null; ln -s "$X/dir" .claude'
check "write gap: a parent folder swapped for a link is not written through" "outside_same && [ -L $d/.claude ]"
gap : 'mkdir -p .claude; echo mine > .claude/settings.json'
check "write gap: a real file that appears is kept" "[ -e $g/done ] && [ \"\$(cat $d/.claude/settings.json)\" = mine ] && printf '%s' \"\$out\" | grep -q '.claude/settings.json'"
gap 'echo theirs > CLAUDE.md' 'ln -s "$X/file" CLAUDE.harness.md'
check "write gap: CLAUDE.harness.md swapped for a link is not written through" "outside_same && [ -L $d/CLAUDE.harness.md ]"
gap 'echo theirs > CLAUDE.md' 'echo mine > CLAUDE.harness.md'
check "write gap: a CLAUDE.harness.md that appears is kept" "[ -e $g/done ] && [ \"\$(cat $d/CLAUDE.harness.md)\" = mine ]"
gap : 'ln -s "$X/file" CLAUDE.md'
check "write gap: answers are not appended through a CLAUDE.md swapped for a link" "outside_same && [ -L $d/CLAUDE.md ] && printf '%s' \"\$out\" | grep -q 'add this to it by hand'"
gap : 'echo mine > CLAUDE.md'
check "write gap: a CLAUDE.md that appears is kept, with nothing added to it" "[ -e $g/done ] && [ \"\$(cat $d/CLAUDE.md)\" = mine ]"
d=$(new); (umask 077; ans_run "$d" >/dev/null)
check "write gap: a first install still follows the umask" "[ \"\$(stat -c %a $d/CLAUDE.md)\" = 600 ] && [ \"\$(stat -c %a $d/.claude/settings.json)\" = 600 ]"
good
masked() {
  d=$(new); [ -z "${3-}" ] || base_install "$d"; mkdir -p "$d/$(dirname "$2")"; rm -rf "$d/$2"; mkfifo "$d/$2"; before=$(cd "$d" && find . | LC_ALL=C sort)
  if [ -z "${3-}" ]; then out=$(ans_run "$d"); else out=$(env -u CLAUDECODE timeout 60 bash "$ROOT/install.sh" "$3" "$d" </dev/null 2>&1); fi; rc=$?
  check "write check: $1" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qF -- \"Cannot write to $d/$2\" && [ \"\$(cd $d && find . | LC_ALL=C sort)\" = \"\$before\" ]"
}
masked "a first install refuses a masked settings.json" .claude/settings.json
masked "a first install refuses a masked CLAUDE.md" CLAUDE.md
masked "an upgrade refuses a masked hook file" .claude/agents/techmarine.md --upgrade
masked "an upgrade refuses a masked base record" .claude/harness-base/manifest.sha256 --upgrade
d=$(new); base_install "$d"; : > "$d/.claude/settings.json"; before=$(tree_of "$d"); out=$(up "$d"); rc=$?
check "write check: an upgrade refuses an empty settings.json it would have left empty" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qF -- \"$d/.claude/settings.json is empty\" && ! printf '%s' \"\$out\" | grep -q '^Done' && [ \"\$(tree_of $d)\" = \"\$before\" ]"
rm "$d/.claude/settings.json"; bash "$ROOT/install.sh" --no-commit "$d" </dev/null >/dev/null 2>&1
check "write check: a run without --upgrade brings the deleted file back, as the refusal says" "cmp -s $ROOT/template/.claude/settings.json $d/.claude/settings.json"
if bwrap --dev-bind / / true 2>/dev/null; then
  d=$(new); mkdir "$d/.claude"; out=$(env -u CLAUDECODE bwrap --dev-bind / / --ro-bind /dev/null "$d/.claude/settings.json" bash "$ROOT/install.sh" --answers "$AF" "$d" 2>&1); rc=$?
  check "write check: /dev/null mounted over a missing settings.json refuses the run" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qF -- \"Cannot write to $d/.claude/settings.json\" && [ \"\$(cd $d && find . -type f)\" = ./.claude/settings.json ]"
  before=$(tree_of "$d"); out=$(ans_run "$d"); rc=$?
  check "write check: the next first install refuses the empty settings.json the mount left, and writes nothing" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qF -- \"$d/.claude/settings.json is empty\" && ! printf '%s' \"\$out\" | grep -q '^Done' && [ \"\$(tree_of $d)\" = \"\$before\" ]"
  rm "$d/.claude/settings.json"; out=$(ans_run "$d"); rc=$?
  check "write check: it installs once the empty file is deleted" "[ $rc -eq 0 ] && cmp -s $ROOT/template/.claude/settings.json $d/.claude/settings.json"
fi
stop_at() {
  local first=':'; [ "$1" != KILL ] || first='exit 1'
  g=$(new); printf '#!/bin/sh\nfor a; do :; done\ncase "$a" in %s) [ -e %s/done ] || { : > %s/done; [ %s = : ] || { kill -KILL $PPID; exit 1; }; %s "$@"; kill -%s $PPID; exit 0; } ;; esac\nexec %s "$@"\n' "$3" "$g" "$g" "'$first'" "$(command -v "$2")" "$1" "$(command -v "$2")" > "$g/$2"; chmod +x "$g/$2"
}
for sig in INT TERM HUP; do
  for at in '*/.claude' '*/settings.json'; do
    d=$(new); before=$(tree_of "$d"); stop_at "$sig" mkdir "$at"; out=$(PATH="$g:$PATH" ans_run "$d"); rc=$?
    check "write check: $sig as the probe makes $at stops the run and leaves nothing" "[ -e $g/done ] && [ $rc -ne 0 ] && [ \"\$(tree_of $d)\" = \"\$before\" ]"
  done
done
for c in rm rmdir; do
  d=$(new); stop_at KILL "$c" "$d/*[!X]"; PATH="$g:$PATH" ans_run "$d" >/dev/null
  check "write check: a kill as the probe is cleared leaves no empty file ($c)" "[ -z \"\$(find $d -type f -empty)\" ]"
  left=$(find "$d" -mindepth 1 -type d -empty | head -1)
  [ -z "$left" ] && continue
  out=$(ans_run "$d"); rc=$?
  check "write check: the next run names what the kill left and does not keep it" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -qF -- \"Cannot write to $left\""
  rmdir "$left"; ans_run "$d" >/dev/null; rc=$?
  check "write check: it installs once that is removed" "[ $rc -eq 0 ] && [ -s $d/.claude/settings.json ]"
done
for flag in '' --upgrade; do
  u=$(new); base_install "$u"; hand_over "$u"; chmod -R a-w "$u/.claude"; ub=$(tree_of "$u"); out=$(as_user $flag "$u" </dev/null); rc=$?
  check "write check: a ${flag:-plain re-run} with nothing to write passes over a read-only .claude" "[ $rc -eq 0 ] && [ \"\$(tree_of $u)\" = \"\$ub\" ]"
  chmod -R u+w "$u/.claude"
done
d="$(new)/x
  bash evil"; mkdir "$d"; out=$(PATH="$w:$PATH" ans_run "$d")
out=$(printf '%s\n' "$out" | sed -n '/^Cannot write to/,$p')
check "write check: a newline in the folder name cannot fake a command line in the refusal" "[ \$(printf '%s\n' \"\$out\" | grep -c '^  bash ') -eq 1 ] && printf '%s' \"\$out\" | grep -q '^Cannot write to .*bash evil.*nothing was changed'"
d="$(new)/x"$'\n\e'"evil"; mkdir "$d"; out=$(printf "$ANS" | bash "$ROOT/install.sh" "$d" 2>&1)
check "a newline or escape in the folder name is not printed by the Looking at line" "printf '%s\n' \"\$out\" | grep -q '^Looking at .*/xevil\$' && ! printf '%s' \"\$out\" | grep '^Looking at ' | grep -q \$'\\e'"
EW='is empty, but the template'
for flag in '' --reconfigure; do
  d=$(new); base_install "$d"; : > "$d/.claude/settings.json"; : > "$d/docs/evals.md"
  out=$(printf "$UPANS" | env -u CLAUDECODE bash "$ROOT/install.sh" $flag "$d" 2>&1); rc=$?
  check "empty file: a ${flag:-plain re-run} warns by name, keeps it and finishes" "[ $rc -eq 0 ] && printf '%s' \"\$out\" | grep -qF -- \"Warning: $d/.claude/settings.json $EW\" && [ ! -s $d/.claude/settings.json ] && [ \$(printf '%s' \"\$out\" | grep -c '$EW') -eq 1 ] && [[ \$(printf '%s' \"\$out\" | tail -2) == Done*\$'\n'\"\$UNSURE\" ]]"
done
d=$(new); base_install "$d"; out=$(bash "$ROOT/install.sh" "$d" </dev/null 2>&1)
check "empty file: no warning when nothing under .claude is empty" "! printf '%s' \"\$out\" | grep -q '$EW'"
cc() { env CLAUDECODE=1 bash "$ROOT/install.sh" "$@" </dev/null 2>&1; }
dry() { env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade --dry-run "$@" </dev/null 2>&1; }
stale() { gitgo; git -C "$d" add -A >/dev/null; before=$(tree_of "$d"); }
same() { [ "$(tree_of "$d")" = "$before" ]; }
has() { printf '%s\n' "$out" | grep -qF -- "$1"; }
stale; touch -d '2001-01-01' "$d/$BASEDIR/CLAUDE.md" "$d/$BASEDIR/manifest.sha256"; out=$(cc --upgrade --dry-run "$d"); rc=$?
check "dry run: inside Claude Code it needs no approval, lists the change and leaves the project and git alone" "[ $rc -eq 0 ] && same && has '  would replace .claude/agents/techmarine.md' && has '  would remove deny.toml (Rust only' && has 'Nothing was changed' && has 'cannot know'"
w=$(new); for c in mkdir mktemp cp mv rm rmdir chmod touch; do printf '#!/bin/sh\ncase "$*" in *%s*) echo "%s $*" >> %s/log ;; esac\nexec %s "$@"\n' "$d" "$c" "$w" "$(command -v $c)" > "$w/$c"; chmod +x "$w/$c"; done
PATH="$w:$PATH" dry "$d" >/dev/null
check "dry run: no write probe, backup, temp file or base record is made in the project" "[ ! -e $w/log ] && same"
out=$(cc --upgrade --approved-in-chat "$d"); rc=$?
check "approved in chat: the upgrade runs inside Claude Code" "[ $rc -eq 0 ] && cmp -s $ROOT/template/.claude/agents/techmarine.md $d/.claude/agents/techmarine.md"
check "approved in chat: with no input nothing is removed and nothing is committed" "[ -f $d/deny.toml ] && has 'you answered no' && [ \$(git -C $d rev-parse HEAD) = $n0 ]"
stale; out=$(cc --upgrade "$d"); rc=$?
check "approved in chat: without the flag the upgrade is still refused" "[ $rc -eq 1 ] && has 'own terminal' && ! has 'approved-in-chat' && same"
rm "$d/$BASEDIR/manifest.sha256"; mkfifo "$d/$BASEDIR/manifest.sha256"; out=$(cc --upgrade --approved-in-chat "$d"); rc=$?
check "approved in chat: a refused write prints a terminal command without the flag" "[ $rc -eq 1 ] && printf '%s' \"\$out\" | grep -q '^  bash .*install.sh --upgrade ' && ! has 'approved-in-chat'"
stale
for c in '--approved-in-chat' '--approved-in-chat --reconfigure' '--dry-run' '--dry-run --reconfigure' '--upgrade --dry-run --approved-in-chat'; do
  out=$(cc $c "$d"); rc=$?
  check "approval flags: $c is refused and changes nothing" "[ $rc -eq 2 ] && has 'Nothing was changed' && same"
done
out=$(env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade --approved-in-chat "$d" </dev/null 2>&1); rc=$?
check "approval flags: --approved-in-chat outside Claude Code is refused" "[ $rc -eq 2 ] && has 'inside Claude Code' && same"
echo 'my edit' >> "$d/.claude/agents/techmarine.md"; sed -i "s|^[0-9a-f]\{64\}  .claude/agents/techmarine.md\$|$(sha "$d/.claude/agents/techmarine.md")  .claude/agents/techmarine.md|" "$d/$BASEDIR/manifest.sha256"; git -C "$d" add "$BASEDIR"; git -C "$d" commit -qm base2; before=$(tree_of "$d")
for c in --dry-run --approved-in-chat; do
  out=$(cc --upgrade $c --no-commit "$d"); rc=$?
  check "approval flags: $c still refuses uncommitted changes" "[ $rc -eq 1 ] && has 'uncommitted changes' && same"
done
stale; echo s > "$d/staged.txt"; git -C "$d" add staged.txt; before=$(tree_of "$d"); out=$(dry "$d"); rc=$?
check "dry run: refuses staged changes as the upgrade would" "[ $rc -eq 1 ] && has 'staged changes' && same"
refuses() {
  d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old dev"; (cd "$d" && eval "$2"); before=$(cd "$d" && find . | LC_ALL=C sort)
  out=$(cc --upgrade --dry-run "$d"); rc=$?
  check "dry run: refuses $1, as the upgrade would" "[ $rc -eq 1 ] && has '$3' && [ \"\$(cd $d && find . | LC_ALL=C sort)\" = \"\$before\" ]"
}
refuses "a linked backup folder" 'mkdir away; ln -s away .harness-backup' '.harness-backup is a symbolic link'
refuses "an empty settings.json" ': > .claude/settings.json' 'is empty'
refuses "a file where a folder belongs" 'rm -rf docs; echo x > docs' 'docs is a file'
refuses "a masked base record" 'rm .claude/harness-base/manifest.sha256; mkfifo .claude/harness-base/manifest.sha256' 'Cannot write to'
cannot() {
  d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old dev"; chmod 755 "$d"; (cd "$d" && eval "$2"); hand_over "$d"; before=$(tree_of "$d")
  out=$(as_user --upgrade --dry-run "$d" </dev/null); rc=$?
  check "dry run: says $1 cannot be written, without stopping" "[ $rc -eq 0 ] && has 'Cannot write to $d/$3 from here' && has '  would replace ' && same"
}
cannot "a read-only file" 'chmod 444 .claude/agents/techmarine.md' .claude/agents/techmarine.md
cannot "a read-only folder" 'chmod 555 .claude/agents' .claude/agents
cannot "a file in place of the backup folder" 'echo x > .harness-backup' .harness-backup
d=$(new); base_install "$d"; age "$d" .claude/settings.json '{"permissions":{"deny":["Read(./mine)"]}}'; out=$(dry "$d")
check "dry run: warns about deny rules a replaced settings.json would lose" "has 'deny rules that the new template does not have' && has 'Read(./mine)'"
d=$(new); base_install "$d"; before=$(tree_of "$d"); out=$(dry "$d")
check "dry run: a current project would change nothing" "has 'Nothing would change' && ! printf '%s' \"\$out\" | grep -q '^  would ' && same"
d=$(new); old_install "$d"; before=$(tree_of "$d"); out=$(dry "$d")
check "dry run: with no base it lists the template copy and the new base record" "has '  would add CLAUDE.harness.md' && has '  would write $BASEDIR/CLAUDE.md' && has '  would write $BASEDIR/manifest.sha256' && same"
d="$(new)/x"$'\n  would add evil'; mkdir "$d"; base_install "$d"; (cd "$d" && age . .claude/agents/techmarine.md "old dev"); out=$(dry "$d")
check "dry run: a newline in the folder name cannot add a line to the list" "has '  would replace ' && ! printf '%s\n' \"\$out\" | grep -q '^  would add evil'"
files_of() { (cd "$1" && find . \( -path ./.harness-backup -o -path ./.git \) -prune -o -type f -exec sha256sum {} + | LC_ALL=C sort); }
d=$(new); old_install "$d"; echo 'echo mine' >> "$d/.claude/hooks/plan-gate.sh"; before=$(tree_of "$d"); out=$(dry "$d")
check "dry run: with no base it says the files it would replace may hold the owner's edits" "has '  would replace .claude/hooks/plan-gate.sh' && has 'your edits cannot be told apart' && has 'settings.json' && same"
d=$(new); base_install "$d"; age "$d" .claude/hooks/plan-gate.sh "old gate"; out=$(dry "$d")
check "dry run: with a base it does not warn that edits cannot be told apart" "has '  would replace ' && ! has 'cannot be told apart'"
d=$(new); old_install "$d"; errf=$(new)/err; noisy=0
for i in 1 2 3 4 5; do (trap '' PIPE; env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade --dry-run "$d" </dev/null >/dev/null 2>"$errf") || noisy=$((noisy+1)); [ ! -s "$errf" ] || noisy=$((noisy+1)); done
check "dry run: with SIGPIPE ignored and no manifest it prints nothing on stderr" "[ $noisy -eq 0 ]"
d=$(new); base_install "$d"; setstack "$d" Go; sed -i "\\|  .github/workflows/ci.yml\$|d" "$d/$BASEDIR/manifest.sha256"; out=$(dry "$d")
check "dry run: a base record write that depends on the removal answer says so" "has '  would write $BASEDIR/manifest.sha256 (only if you answer no to the removal)'"
for a in y n; do
  t=$(new); cp -R "$d/." "$t/"; was=$(sha "$t/$BASEDIR/manifest.sha256"); UPIN="$a\n" up "$t" --no-commit >/dev/null; wrote=n; [ "$(sha "$t/$BASEDIR/manifest.sha256")" = "$was" ] || wrote=y
  check "dry run: and the upgrade answered $a writes that record only for no" "[ $a$wrote = yn ] || [ $a$wrote = ny ]"
done
d=$(new); base_install "$d"; setstack "$d" Go; before=$(tree_of "$d"); out=$(dry "$d")
check "dry run: a plan that only removes says the copies depend on the answer" "has '/.harness-backup/<timestamp> (only if you answer yes to the removal).'"
mkdir "$d/away"; ln -s away "$d/.harness-backup"; before=$(tree_of "$d"); out=$(dry "$d"); rc=$?
check "dry run: a plan that only removes still refuses a linked backup folder" "[ $rc -eq 1 ] && has '.harness-backup is a symbolic link' && same"
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old dev"; echo mine >> "$d/.claude/agents/techmarine.md"; LC_ALL=C sort -o "$d/$BASEDIR/manifest.sha256" "$d/$BASEDIR/manifest.sha256"; out=$(dry "$d")
check "dry run: a keep-only plan says no project file would change, and where the new version goes" "has 'No project file would change.' && ! has 'Nothing would change' && has '/.harness-backup/<timestamp>/incoming/' && ! has 'Old versions would first be copied'"
was=$(files_of "$d"); up "$d" >/dev/null
check "dry run: and that upgrade changes no project file but saves the new version" "[ \"\$(files_of $d)\" = \"\$was\" ] && [ -f \"\$(backup_of $d)/incoming/.claude/agents/techmarine.md\" ]"
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old dev"; echo x > "$d/.harness-backup"; before=$(tree_of "$d"); out=$(dry "$d")
check "dry run: a plain file named .harness-backup is named as something the upgrade refuses" "has '.harness-backup is a file, not a folder, so the upgrade would refuse. Move it away first.' && same"
out=$(up "$d" --no-commit); rc=$?
check "dry run: and the upgrade does refuse it" "[ $rc -ne 0 ] && same"
d=$(new); base_install "$d"; setstack "$d" Go; echo x > "$d/.harness-backup"; before=$(tree_of "$d"); out=$(dry "$d")
check "dry run: with a plain .harness-backup file and only removals, the refusal it warns of depends on the answer" "has '.harness-backup is a file, not a folder, so the upgrade would refuse (only if you answer yes to the removal). Move it away first.' && same"
t=$(new); cp -R "$d/." "$t/"; out=$(UPIN='y\n' up "$t" --no-commit); rc=$?
check "dry run: and that upgrade answered yes refuses" "[ $rc -ne 0 ] && [ -f $t/deny.toml ]"
out=$(UPIN='n\n' up "$d" --no-commit); rc=$?
check "dry run: and that upgrade answered no finishes" "[ $rc -eq 0 ] && has 'Already up to date.' && [ -f $d/deny.toml ]"
d=$(repo_install); age "$d" .claude/agents/techmarine.md "old dev"; echo mine >> "$d/.claude/agents/techmarine.md"; LC_ALL=C sort -o "$d/$BASEDIR/manifest.sha256" "$d/$BASEDIR/manifest.sha256"; git -C "$d" add -A >/dev/null; git -C "$d" commit -qm kept; out=$(dry "$d")
check "dry run: a keep-only plan in git says nothing about committing" "has 'No project file would change.' && ! printf '%s\n' \"\$out\" | grep -q '^Git: .*commit'"
d=$(new); old_install "$d"; rm "$d/.claude/hooks/format.sh"; out=$(dry "$d")
check "dry run: with no base it says where the files it would not add are saved" "has '  would not add .claude/hooks/format.sh' && has '/.harness-backup/<timestamp>/incoming/'"
d=$(new); base_install "$d"; rm "$d/$BASEDIR/manifest.sha256"; echo x > "$d/elsewhere"; ln -s ../../elsewhere "$d/$BASEDIR/manifest.sha256"; before=$(tree_of "$d"); out=$(dry "$d"); rc=$?
check "dry run: a linked manifest is not listed as a write" "[ $rc -eq 0 ] && has 'Dry run: ' && ! has 'would write $BASEDIR/manifest.sha256' && same"
d=$(new); base_install "$d"; t=$(new); out=$(TMPDIR="$t" dry "$d")
check "dry run: it leaves no temp file behind" "has 'Nothing would change' && [ -z \"\$(ls -A $t)\" ]"
excl() { grep -v '^#' "$1/.git/info/exclude" 2>/dev/null | LC_ALL=C sort; }
listed_excl() { printf '%s\n' "$1" | sed -n 's/^Git: the upgrade would also add \([^ ]*\) to \.git\/info\/exclude.*/\1/p' | LC_ALL=C sort; }
d=$(repo); old_install "$d"; echo 'old dev' > "$d/.claude/agents/techmarine.md"; git -C "$d" add -A >/dev/null; git -C "$d" commit -qm old; n0=$(git -C "$d" rev-parse HEAD); before=$(tree_of "$d")
was=$(excl "$d"); plan=$(dry "$d"); out=$plan
check "dry run: in git it says the upgrade would ask about committing" "has 'asks whether to commit them (Enter means yes; with no input it does not commit)' && same"
out=$(dry --commit "$d")
check "dry run: with --commit it says it commits without asking" "has 'commits the files it changes, without asking'"
out=$(dry --no-commit "$d")
check "dry run: with --no-commit it says nothing is committed" "has 'commits nothing'"
upc "$d" >/dev/null
check "dry run: the exclude lines it lists are the ones the upgrade adds, and --commit commits" "[ \$(listed_excl \"\$plan\" | grep -c .) -eq 2 ] && [ \"\$(listed_excl \"\$plan\")\" = \"\$(LC_ALL=C comm -13 <(printf '%s\n' \"\$was\") <(excl $d))\" ] && [ \$(git -C $d rev-parse HEAD) != $n0 ]"
age "$d" .claude/agents/techmarine.md "old dev"; git -C "$d" add -A >/dev/null; git -C "$d" commit -qm aged; out=$(dry "$d")
check "dry run: an exclude line already there is not listed again" "has '  would replace ' && [ -z \"\$(listed_excl \"\$out\")\" ]"
d=$(repo_install); age "$d" .claude/agents/techmarine.md "old dev"; git -C "$d" add -A >/dev/null; git -C "$d" commit -qm aged; echo keep > "$d/outside.txt"; rm -f "$d/.git/info/exclude"; ln -s ../../outside.txt "$d/.git/info/exclude"; out=$(dry "$d")
check "dry run: a linked info/exclude is not listed as written" "has '  would replace ' && [ -z \"\$(listed_excl \"\$out\")\" ]"
d=$(new); base_install "$d"; age "$d" .claude/agents/techmarine.md "old dev"; out=$(dry "$d")
check "dry run: outside git it says nothing about git" "has '  would replace ' && ! printf '%s\n' \"\$out\" | grep -q '^Git: '"
d=$(new); base_install "$d"; age "$d" .claude/settings.json '{"permissions":{"deny":["Read(./mine)\n  would add evil"]}}'; out=$(dry "$d")
check "dry run: a deny rule with a line break cannot add a line to the list" "has 'Read(./mine)' && ! printf '%s\n' \"\$out\" | grep 'would add evil' | grep -qv 'Read(./mine)'"
out=$(up "$d" --no-commit)
check "upgrade: nor to the upgrade's own warning" "has 'Read(./mine)' && ! printf '%s\n' \"\$out\" | grep 'would add evil' | grep -qv 'Read(./mine)'"
d="$(new)/x"$'\nINJECTED'; mkdir "$d"; git init -q "$d"; git -C "$d" config commit.gpgsign false; base_install "$d"; (cd "$d" && age . .claude/agents/techmarine.md "old dev"); git -C "$d" add -A >/dev/null; git -C "$d" commit -qm aged; out=$(up "$d" --no-commit)
check "upgrade: a newline in the folder name cannot add a line where it names the backup" "has 'Backup of the old versions: ' && has '  replaced ' && ! printf '%s\n' \"\$out\" | grep -q '^INJECTED'"
delta() { awk -v k="$3" '{ p = $2; sub(/^\.\//, "", p) } NR == FNR { a[p] = $1; next } { b[p] = $1 } END { for (p in b) { t = !(p in a) ? "added" : (a[p] != b[p] ? "changed" : ""); if (t == k) print p } if (k == "gone") for (p in a) if (!(p in b)) print p }' <(printf '%s\n' "$1") <(printf '%s\n' "$2") | LC_ALL=C sort; }
listed() { printf '%s\n' "$1" | sed -nE "s/^  would ($2) ([^ ]+).*/\\2/p" | LC_ALL=C sort; }
did() { printf '%s\n' "$1" | sed -nE "s/^  $2 ([^ ]+) \\($3.*/\\1/p" | LC_ALL=C sort; }
left_of() { { did "$1" 'left out' 'you removed'; printf '%s\n' "$1" | awk '/left out \(you removed them\):$/ { f = 1; next } f && /^    / { print $1; next } { f = 0 }'; } | LC_ALL=C sort; }
count() { printf '%s' "$1" | grep -c . || true; }
same_as() { [ "$2" = "$3" ] || { bad=$((bad+1)); echo "  project $n, answer $a: $1: listed [$2], upgrade did [$3]"; }; }
mapfile -t POOL < <(cd "$ROOT/template" && find .claude .github/scripts -type f | LC_ALL=C sort)
seed_rng 20261226; bad=0; nk=0; nr=0; nl=0; nn=0; nm=0; na=0; nc=0; no=0; errf=$(new)/err
for ((n = 0; n < 24; n++)); do
  if ((n % 3)); then d=$(new); base_install "$d"; else d=$(repo_install); fi
  for ((k = 0; k < (n % 4 == 1 ? 0 : 6); k++)); do
    rel=${POOL[RANDOM % ${#POOL[@]}]}; [ -f "$d/$rel" ] || continue
    case $((RANDOM % 5)) in
      0) age "$d" "$rel" "old $RANDOM" ;;
      1) echo "mine $RANDOM" >> "$d/$rel" ;;
      2) age "$d" "$rel" "old $RANDOM"; echo mine >> "$d/$rel" ;;
      3) rm "$d/$rel" ;;
      4) rm "$d/$rel"; sed -i "\\|  $rel\$|d" "$d/$BASEDIR/manifest.sha256" ;;
    esac
  done
  LC_ALL=C sort -o "$d/$BASEDIR/manifest.sha256" "$d/$BASEDIR/manifest.sha256"
  ((RANDOM % 2)) || both "$d" "/^$PROPLINE/d"
  ((RANDOM % 2)) || both "$d" 's/^## Review loop$/&\n- an old rule the template has dropped/'
  ((RANDOM % 2)) || rm "$d/docs/evals.md"
  ((RANDOM % 2)) || setstack "$d" Go
  if ((RANDOM % 4 == 0)); then rm -rf "$d/$BASEDIR"; nn=$((nn+1)); fi
  if ((n % 3 == 0)); then git -C "$d" add -A >/dev/null; git -C "$d" commit -qm state; fi
  a=y; other=no; ((RANDOM % 2)) || { a=n; other=yes; }
  before=$(tree_of "$d"); plan=$(trap '' PIPE; env -u CLAUDECODE bash "$ROOT/install.sh" --upgrade --dry-run --no-commit "$d" </dev/null 2>"$errf"); rc=$?
  same_as "exit status, stderr and the project" "0 [] $before" "$rc [$(cat "$errf")] $(tree_of "$d")"
  was=$(files_of "$d"); xwas=$(excl "$d"); out=$(UPIN="$a\n" up "$d" --no-commit) || bad=$((bad+1)); is=$(files_of "$d")
  p=$(printf '%s\n' "$plan" | grep -v "only if you answer $other")
  added=$(delta "$was" "$is" added); changed=$(delta "$was" "$is" changed)
  same_as add "$(listed "$p" add)" "$(printf '%s\n' "$added" | grep -v "^$BASEDIR/")"
  same_as replace "$(listed "$p" replace)" "$(printf '%s\n' "$changed" | grep -v "^$BASEDIR/" | grep -vx CLAUDE.md)"
  same_as change "$(listed "$p" change)" "$(printf '%s\n' "$changed" | grep -x CLAUDE.md)"
  same_as write "$(listed "$p" write)" "$(printf '%s\n%s\n' "$added" "$changed" | grep "^$BASEDIR/" | LC_ALL=C sort)"
  same_as remove "$(listed "$p" remove)" "$(delta "$was" "$is" gone)"
  same_as keep "$(listed "$p" keep)" "$(did "$out" kept differs)"
  same_as 'leave out' "$(listed "$p" 'leave out')" "$(left_of "$out")"
  same_as 'not add' "$(listed "$p" 'not add')" "$(did "$out" 'not added' missing)"
  lines=$(printf '%s\n' "$p" | sed -n 's/^  would be added to CLAUDE.md: //p')
  same_as 'CLAUDE.md lines' "$lines" "$(printf '%s\n' "$out" | sed -n 's/^  added to CLAUDE.md: //p')"
  notes=$(printf '%s\n' "$p" | grep '^  note: ')
  same_as notes "$notes" "$(printf '%s\n' "$out" | grep '^  note: ')"
  same_as 'exclude lines' "$(listed_excl "$p")" "$(LC_ALL=C comm -13 <(printf '%s\n' "$xwas") <(excl "$d"))"
  want="$(count "$(listed "$plan" replace)") to replace, $(count "$(listed "$plan" add | grep -vx -e CLAUDE.harness.md -e .claude/settings.harness.json)") to add, $(count "$(listed "$plan" keep)") to keep, $(count "$(listed "$plan" remove)") to remove if you say yes, $(count "$(listed "$plan" 'leave out|not add')") left out, $(printf '%s\n' "$out" | sed -n 's/^Upgrade: .* \([0-9]*\) unchanged\.$/\1/p') unchanged."
  same_as 'closing counts' "$(printf '%s\n' "$plan" | sed -n 's/^Dry run: \(.*\) Nothing was changed\.$/\1/p')" "$want"
  [ -z "$(listed "$plan" keep)" ] || nk=$((nk+1)); [ -z "$(listed "$plan" remove)" ] || nr=$((nr+1)); [ -z "$(listed "$plan" 'leave out')" ] || nl=$((nl+1))
  [ -z "$(listed "$plan" 'not add')" ] || na=$((na+1)); [ -z "$lines" ] || nc=$((nc+1)); [ -z "$notes" ] || no=$((no+1))
  printf '%s\n' "$plan" | grep -qF "would write $BASEDIR/manifest.sha256" || nm=$((nm+1))
done
check "dry run: property: it changes no project file and lists exactly the file changes, CLAUDE.md lines, notes, exclude lines and counts of the upgrade, commits aside (24 seeded projects: $nk kept, $nr removals, $nl left out, $na not added, $nn no base, $nc CLAUDE.md lines, $no notes, $nm no manifest write)" "[ $bad -eq 0 ] && [ $nk -gt 0 ] && [ $nr -gt 0 ] && [ $nl -gt 0 ] && [ $na -gt 0 ] && [ $nn -gt 0 ] && [ $nc -gt 0 ] && [ $no -gt 0 ] && [ $nm -gt 0 ]"
fi
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
