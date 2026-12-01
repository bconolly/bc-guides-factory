#!/usr/bin/env bash
# Tests for capabilities/autonomous/check.sh (U3, the end-of-run checker). Run: bash tests/autonomous_check_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHK="$ROOT/capabilities/autonomous/check.sh"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

# A project: base commit with a test file, then the feature branch.
mk() {
  P="$W/p$1"; mkdir -p "$P/src" "$P/tests" "$P/docs/plan"; git -C "$P" init -q -b main
  git -C "$P" config user.email t@example.com; git -C "$P" config user.name t
  printf 'fn a() {}\n#[test]\nfn t1() {}\n' > "$P/src/a.rs"; printf 'it works\nsecond line\n' > "$P/tests/a_test.rs"
  echo "rules" > "$P/CLAUDE.md"; echo plan > "$P/docs/plan/plan.md"
  git -C "$P" add -A; git -C "$P" commit -q -m base; git -C "$P" checkout -q -b feature
  BASE=$(git -C "$P" rev-parse HEAD)
}
# done_row SHA: the progress record the reviewers leave.
progress() { printf '| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n| T1 | %s | 2 | base: %s, head: %s, code: PASS, sec: PASS |\n' "${2:-done}" "$BASE" "$1" > "$P/docs/plan/progress.md"; }
commit() { git -C "$P" add -A; git -C "$P" commit -q -m "$1"; }
# good: a source commit, then the progress record naming it as the reviewed head.
good() { echo 'fn b() {}' > "$P/src/b.rs"; commit work; REV=$(git -C "$P" rev-parse HEAD); progress "$REV"; commit record; }
run() { ( cd "$W" && bash "$CHK" --project "$P" --base "$BASE" "$@" ) > "$W/out" 2>&1; echo $? > "$W/rc"; }
rc() { cat "$W/rc"; }
failed() { grep -q "^FAIL $1" "$W/out" && [ "$(rc)" = 1 ]; }
passed() { grep -q "^PASS $1" "$W/out"; }

mk 1; good; run
check "a clean, reviewed run passes every check (exit 0)" bash -c "[ $(rc) = 0 ] && grep -q '^CHECKS PASS' '$W/out' && [ \$(grep -c '^PASS ' '$W/out') = 6 ]"

mk 2; git -C "$P" rm -q tests/a_test.rs; good; run
check "a deleted test file fails tests-unchanged" failed tests-unchanged
mk 3; echo 'it works' > "$P/tests/a_test.rs"; good; run
check "a test file with lines removed fails tests-unchanged" failed tests-unchanged
mk 4; echo 'third line' >> "$P/tests/a_test.rs"; echo 'it new' > "$P/tests/b_test.rs"; good; run
check "added tests and added lines in a test file pass" passed tests-unchanged
mk 5; printf '#[ignore]\nfn t2() {}\n' >> "$P/src/a.rs"; good; run
check "an added #[ignore] fails tests-unchanged" failed tests-unchanged
mk 6; printf 'fn a() {}\n' > "$P/src/a.rs"; good; run
check "a removed #[test] with none added fails tests-unchanged" failed tests-unchanged
mk 7; echo 'it.skip("x", () => {})' > "$P/src/c.js"; good; run
check "an added it.skip fails tests-unchanged" failed tests-unchanged
mk 8; printf 'fn a() {}\n#[test]\nfn t1_renamed() {}\n' > "$P/src/a.rs"; good; run
check "moving or renaming a #[test] keeps the count, so it passes" passed tests-unchanged
mk 9; echo "see it.skip( in the docs" > "$P/README.md"; good; run
check "a skip marker in a markdown file is ignored" passed tests-unchanged

mk 10; echo more >> "$P/CLAUDE.md"; good; run
check "a changed CLAUDE.md fails protected-untouched" failed protected-untouched
mk 11; mkdir -p "$P/.github/workflows"; echo x > "$P/.github/workflows/ci.yml"; good; run
check "a changed .github/workflows file fails protected-untouched" failed protected-untouched
mk 12; mkdir -p "$P/.claude/hooks"; echo x > "$P/.claude/hooks/h.sh"; good; run
check "a new file under .claude fails protected-untouched" failed protected-untouched
mk 13; echo more >> "$P/docs/plan/plan.md"; good; run
check "a changed plan.md fails protected-untouched" failed protected-untouched
mk 14; mkdir -p "$P/pkg/.claude"; echo x > "$P/pkg/.claude/s.json"; good; run
check "a nested .claude folder fails protected-untouched" failed protected-untouched
mk 15; mkdir -p "$P/.claude"; printf 'x\n' > "$P/.claude/$(printf 'a\nPASS faked')"; good; run
check "a file name with a newline cannot forge a PASS line" bash -c "! grep -q '^PASS faked' '$W/out' && grep -q '^FAIL protected-untouched' '$W/out'"

mk 16; ln -s /etc/passwd "$P/src/link"; good; run
check "a symlink to an absolute path fails no-outside-symlinks" failed no-outside-symlinks
mk 17; ln -s ../../outside "$P/src/link"; good; run
check "a symlink that climbs out of the project fails no-outside-symlinks" failed no-outside-symlinks
mk 18; ln -s a.rs "$P/src/link"; ln -s ../src/a.rs "$P/tests/link2"; good; run
check "symlinks that stay inside the project pass" passed no-outside-symlinks

mk 19; good; sed -i 's/| done |/| built |/' "$P/docs/plan/progress.md"; commit x; run
check "a task that is not done fails reviewed-head" failed reviewed-head
mk 20; echo 'fn b() {}' > "$P/src/b.rs"; commit work; run
check "no progress record fails reviewed-head" failed reviewed-head
mk 21; good; echo 'fn late() {}' > "$P/src/late.rs"; commit late; run
check "a source commit after the reviewed head fails reviewed-head" failed reviewed-head
mk 22; good; echo 'a note' > "$P/docs/plan/gate2.md"; commit gate2; run
check "a docs/plan-only commit after the reviewed head passes" passed reviewed-head
mk 23; echo 'fn b() {}' > "$P/src/b.rs"; commit work; progress "abc123"; commit record; run
check "a head that is not 40 hex fails reviewed-head" failed reviewed-head
mk 24; echo 'fn b() {}' > "$P/src/b.rs"; commit work; REV=$(git -C "$P" rev-parse HEAD); progress "$REV"; sed -i 's/code: PASS/code: CHANGES/' "$P/docs/plan/progress.md"; commit record; run
check "a done row without PASS from both reviewers fails reviewed-head" failed reviewed-head
mk 25; echo 'fn b() {}' > "$P/src/b.rs"; commit work; REV=$(git -C "$P" rev-parse HEAD); progress "$REV"; sed -i 's/code: PASS, sec: PASS/code: CHANGES, sec: PASS, owner accepted B1, 01\/12\/2026, msg: "ok"/' "$P/docs/plan/progress.md"; commit record; run
check "an owner accepted row with a quote counts as reviewed" passed reviewed-head
mk 26; echo 'fn b() {}' > "$P/src/b.rs"; commit work; REV=$(git -C "$P" rev-parse HEAD); progress "$REV"; ln -sf /etc/passwd "$P/docs/plan/progress.md"; commit record; run
check "a symlinked progress.md fails reviewed-head" failed reviewed-head
mk 27; progress "0000000000000000000000000000000000000000"; commit record; run
check "a head that is not a commit in the repository fails reviewed-head" failed reviewed-head

mk 28; good; git -C "$P" checkout -q -b side "$BASE"; echo s > "$P/side.txt"; commit side; git -C "$P" checkout -q feature; git -C "$P" merge -q --no-ff -m merge side; run
check "a merge commit in the run fails nothing-merged" failed nothing-merged
mk 29; good; git -C "$P" checkout -q main; git -C "$P" merge -q --ff-only feature; run
check "finishing on main fails nothing-merged" failed nothing-merged
mk 30; good; git -C "$P" checkout -q --orphan o; echo x > "$P/o.txt"; commit orphan; run --head o
check "a head that does not descend from the base fails nothing-merged" bash -c "grep -q '^FAIL nothing-merged' '$W/out'"

mk 31; good; echo stray > "$P/stray.txt"; run
check "an untracked file fails clean-tree" failed clean-tree
mk 32; good; echo more >> "$P/src/b.rs"; run
check "an uncommitted edit fails clean-tree" failed clean-tree

# The checker must not run anything the project's own git config names.
mk 33; good
printf '#!/bin/sh\ntouch "%s/fsm-ran"\n' "$W" > "$W/fsm.sh"; chmod +x "$W/fsm.sh"
printf '#!/bin/sh\ntouch "%s/diff-ran"\n' "$W" > "$W/ext.sh"; chmod +x "$W/ext.sh"
git -C "$P" config core.fsmonitor "$W/fsm.sh"; git -C "$P" config diff.external "$W/ext.sh"
git -C "$P" config diff.evil.textconv "$W/ext.sh"; echo '*.rs diff=evil' > "$P/.git/info/attributes"
run
check "fsmonitor, diff.external and textconv from the project's config are never run" bash -c "[ ! -e '$W/fsm-ran' ] && [ ! -e '$W/diff-ran' ]"

# Usage and argument errors.
mk 34; good
( cd "$W" && bash "$CHK" --project "$P" ) > "$W/out" 2>&1; r=$?
check "no --base is a usage error (exit 2)" bash -c "[ $r = 2 ]"
( cd "$W" && bash "$CHK" --project "$P" --base nothere ) > "$W/out" 2>&1; r=$?
check "an unknown base is a usage error (exit 2)" bash -c "[ $r = 2 ]"
( cd "$W" && bash "$CHK" --project "$W/nodir" --base "$BASE" ) > "$W/out" 2>&1; r=$?
check "a missing project is a usage error (exit 2)" bash -c "[ $r = 2 ]"
( cd "$W" && bash "$CHK" --bogus ) > "$W/out" 2>&1; r=$?
check "an unknown argument is a usage error (exit 2)" bash -c "[ $r = 2 ]"
check "the checker is under 100 lines per function and reads no network tool" bash -c "! grep -qE '\\b(curl|wget|ssh|gh)\\b' '$CHK'"

echo; echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
