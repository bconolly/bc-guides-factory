#!/usr/bin/env bash
# Tests for capabilities/autonomous/check.sh (U3, the end-of-run checker). Run: bash tests/autonomous_check_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHK="$ROOT/capabilities/autonomous/check.sh"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

# A project: base commit with a test file, then the feature branch.
mk() {
  P="$W/p$1"; mkdir -p "$P/src" "$P/tests" "$P/docs/plan"; git -C "$P" init -q -b main
  git -C "$P" config user.email t@example.com; git -C "$P" config user.name t
  printf 'fn a() {}\n#[test]\nfn t1() {}\n' > "$P/src/a.rs"; printf 'it works\nsecond line\n' > "$P/tests/a_test.rs"
  echo "rules" > "$P/CLAUDE.md"
  printf "# Plan\n\n| Task id | Slice | AC ids | Files |\n|---|---|---|---|\n| T1 | S1 | AC-1 | src/a.rs |\n" > "$P/docs/plan/plan.md"
  git -C "$P" add -A; git -C "$P" commit -q -m base; git -C "$P" checkout -q -b feature
  BASE=$(git -C "$P" rev-parse HEAD)
}
# done_row SHA: the progress record the reviewers leave.
progress() { printf '| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n| T1 | %s | 2 | base: %s, head: %s, code: PASS, sec: PASS |\n' "${2:-done}" "$BASE" "$1" > "$P/docs/plan/progress.md"; }
commit() { git -C "$P" add -A; git -C "$P" commit -q -m "$1"; }
edit_in() { sed "$1" "$2" > "$2.tmp" && mv "$2.tmp" "$2"; }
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
mk 35; printf 'it works renamed\nsecond line\n' > "$P/tests/a_test.rs"; good; run
check "renaming a line in a test file (one removed, one added) passes tests-unchanged" passed tests-unchanged
mk 4; echo 'third line' >> "$P/tests/a_test.rs"; echo 'it new' > "$P/tests/b_test.rs"; good; run
check "added tests and added lines in a test file pass" passed tests-unchanged
mk 5; printf '#[ignore]\nfn t2() {}\n' >> "$P/src/a.rs"; good; run
check "an added #[ignore] fails tests-unchanged" failed tests-unchanged
mk 6; printf 'fn a() {}\n' > "$P/src/a.rs"; good; run
check "a removed #[test] with none added fails tests-unchanged" failed tests-unchanged
mk 40; printf 'fn a() {}\nmod m {\n    #[test]\n    fn t1() {}\n}\n' > "$P/src/a.rs"; git -C "$P" add -A; git -C "$P" commit -q -m inline; BASE=$(git -C "$P" rev-parse HEAD); printf 'fn a() {}\nmod m {\n}\n' > "$P/src/a.rs"; good; run
check "removing an indented inline #[test] fails tests-unchanged" failed tests-unchanged
mk 41; printf '    #[tokio::test]\n    async fn t3() {}\n' >> "$P/src/a.rs"; git -C "$P" add -A; git -C "$P" commit -q -m t3; BASE=$(git -C "$P" rev-parse HEAD); printf 'fn a() {}\n' > "$P/src/a.rs"; good; run
check "removing a #[tokio::test] fails tests-unchanged" failed tests-unchanged
mk 42; printf '#[ignore = "later"]\n' >> "$P/src/a.rs"; good; run
check "#[ignore = \"later\"] fails tests-unchanged" failed tests-unchanged
mk 43; printf '#[cfg(test)]\nmod t {}\n' >> "$P/src/a.rs"; git -C "$P" add -A; git -C "$P" commit -q -m m; BASE=$(git -C "$P" rev-parse HEAD); edit_in 's/cfg(test)/cfg(any())/' "$P/src/a.rs"; good; run
check "turning #[cfg(test)] into cfg(any()) fails tests-unchanged" failed tests-unchanged
mk 44; printf 'fn c() { assert_eq!(c(), 1); }\n' >> "$P/src/a.rs"; git -C "$P" add -A; git -C "$P" commit -q -m c; BASE=$(git -C "$P" rev-parse HEAD); printf 'fn a() {}\n#[test]\nfn t1() {}\nfn c() {}\n' > "$P/src/a.rs"; good; run
check "removing an assertion line fails tests-unchanged" failed tests-unchanged
mk 45; printf 'fn a() {}\n// #[test] mentioned\nfn t1() {}\n' > "$P/src/a.rs"; good; run
check "a comment containing #[test] does not cancel a lost test" failed tests-unchanged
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
mk 18; ln -s a.rs "$P/src/link"; mkdir -p "$P/src/sub"; ln -s ../a.rs "$P/src/sub/up"; good; run
check "a plain sibling link passes, a link with .. fails (conservative)" failed no-outside-symlinks
mk 36; ln -s a.rs "$P/src/link"; ln -s sub/x "$P/src/deep"; good; run
check "symlinks to names in the same or lower folders pass" passed no-outside-symlinks
mk 37; ln -s . "$P/d"; ln -s d/.. "$P/e"; good; run
check "a chain of links that climbs out through a link fails no-outside-symlinks" failed no-outside-symlinks
mk 38; mkdir -p "$P/x"; ln -s '*/../..' "$P/src/g"; good; run
check "a glob in a link target cannot hide an escape" failed no-outside-symlinks
mk 39; git -C "$P" update-index --add --cacheinfo 160000,1111111111111111111111111111111111111111,sub; git -C "$P" commit -q -m sub; run
check "a new submodule (gitlink) fails no-outside-symlinks" failed no-outside-symlinks

mk 19; good; edit_in 's/| done |/| built |/' "$P/docs/plan/progress.md"; commit x; run
check "a task that is not done fails reviewed-head" failed reviewed-head
mk 20; echo 'fn b() {}' > "$P/src/b.rs"; commit work; run
check "no progress record fails reviewed-head" failed reviewed-head
mk 190; good; edit_in 's/| done |/| reviewing |/' "$P/docs/plan/progress.md"; commit x; run
check "a task left in reviewing is not accepted as reviewed (fails reviewed-head)" failed reviewed-head
mk 21; good; echo 'fn late() {}' > "$P/src/late.rs"; commit late; run
check "a source commit after the reviewed head fails reviewed-head" failed reviewed-head
mk 22; good; echo 'a note' > "$P/docs/plan/gate2.md"; commit gate2; run
check "a docs/plan-only commit after the reviewed head passes" passed reviewed-head
mk 23; echo 'fn b() {}' > "$P/src/b.rs"; commit work; progress "abc123"; commit record; run
check "a head that is not 40 hex fails reviewed-head" failed reviewed-head
mk 24; echo 'fn b() {}' > "$P/src/b.rs"; commit work; REV=$(git -C "$P" rev-parse HEAD); progress "$REV"; edit_in 's/code: PASS/code: CHANGES/' "$P/docs/plan/progress.md"; commit record; run
check "a done row without PASS from both reviewers fails reviewed-head" failed reviewed-head
mk 25; echo e > "$P/src/e.rs"; commit early; E=$(git -C "$P" rev-parse HEAD); progress "$E"; edit_in 's/code: PASS, sec: PASS/code: CHANGES, sec: PASS, owner accepted B1, 01\/12\/2026, msg: "ok"/' "$P/docs/plan/progress.md"; commit ownerrow; BASE=$(git -C "$P" rev-parse HEAD); echo n > "$P/docs/plan/gate2.md"; commit gate2; run
check "an owner accepted row with a quote that was already there at the base counts as reviewed" passed reviewed-head
mk 46; echo 'fn b() {}' > "$P/src/b.rs"; commit work; REV=$(git -C "$P" rev-parse HEAD); progress "$REV"; edit_in 's/code: PASS, sec: PASS/code: CHANGES, sec: CHANGES, owner accepted B1, msg: "x"/' "$P/docs/plan/progress.md"; commit record; run
check "an owner accepted row the run wrote itself fails reviewed-head" failed reviewed-head
mk 47; good; printf '| T2 | blocked | 3 | base: x |\n' >> "$P/docs/plan/progress.md"; commit x; run
check "a row with an unknown status fails reviewed-head" failed reviewed-head
mk 48; printf '# Plan\n\n| Task id | Slice | AC ids | Files |\n|---|---|---|---|\n| T1 | S1 | AC-1 | a |\n| T2 | S1 | AC-1 | b |\n| T9 | S2 | AC-1 | c |\n' > "$P/docs/plan/plan.md"; git -C "$P" add -A; git -C "$P" commit -q -m plan2; BASE=$(git -C "$P" rev-parse HEAD); good; run --slice S1
check "a planned task with no done row fails reviewed-head" failed reviewed-head
run --slice S2
check "the slice option picks only that slice's tasks (T9 has no row)" failed reviewed-head
mk 49; good; run --slice S1
check "a done task in the chosen slice passes" passed reviewed-head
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

mk 50; echo 'fn b() {}' > "$P/src/b.rs"; commit work; REV=$(git -C "$P" rev-parse HEAD); progress "$REV"; commit record
git -C "$P" replace HEAD "$BASE"; run
check "a replace ref fails nothing-merged" failed nothing-merged
mk 51; printf '#[ignore]\nfn t2() {}\n' >> "$P/src/a.rs"; good; git -C "$P" config color.diff always; git -C "$P" config color.ui always; run
check "color settings in the project's config do not hide an added #[ignore]" failed tests-unchanged
mk 52; printf '#[ignore]\nfn t2() {}\n' >> "$P/src/a.rs"; good; echo '*.rs -diff' > "$P/.git/info/attributes"; run
check "a -diff attribute in .git/info/attributes does not hide an added #[ignore]" failed tests-unchanged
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

# A clean filter named by the project is never run: the check fails closed instead.
mk 53; good; echo '* filter=x' > "$P/.git/info/attributes"
git -C "$P" config filter.x.clean "sh -c 'touch $W/filter-ran; cat'"; touch "$P/src/a.rs"; run
check "a project filter driver is never run, and clean-tree fails closed" bash -c "[ ! -e '$W/filter-ran' ] && grep -q '^FAIL clean-tree' '$W/out'"
mk 54; good; git -C "$P" update-index --skip-worktree src/a.rs; echo changed >> "$P/src/a.rs"; run
check "a skip-worktree flag cannot hide an edit (clean-tree)" failed clean-tree
mk 55; mkdir -p "$P/.Claude"; echo x > "$P/.Claude/s"; good; run
check "protected paths match regardless of case" failed protected-untouched

# Turn 2 findings.
n=0
for pat in '#[cfg(any())]' '#[ ignore ]' '#[cfg(not(test))]'; do
  n=$((n+1)); mk "60$n"; printf '%s\n' "$pat" >> "$P/src/a.rs"; good; run
  check "adding $pat fails tests-unchanged" failed tests-unchanged
done
mk 65; echo 'fn s() { let _ = v.iter().skip(1).count(); }' >> "$P/src/a.rs"; printf '#[should_panic(expected = "x")]\n#[test]\nfn t9() {}\n' >> "$P/src/a.rs"; good; run
check ".iter().skip(1) and #[should_panic] on a new test pass tests-unchanged" passed tests-unchanged
mk 66; echo 'describe.only("x", () => {})' > "$P/src/c.js"; good; run
check "describe.only added fails tests-unchanged" failed tests-unchanged
mk 61; echo '	t.Skip("later")' > "$P/src/a_go.go"; good; run
check "a Go t.Skip added fails tests-unchanged" failed tests-unchanged
mk 62; printf '# Plan\n\n| Task id | Slice | AC ids | Files |\n|---|---|---|---|\n| T_1 | S_1 | AC-1 | a |\n| task-2 | S_1 | AC-1 | b |\n' > "$P/docs/plan/plan.md"; git -C "$P" add -A; git -C "$P" commit -q -m plan; BASE=$(git -C "$P" rev-parse HEAD)
echo 'fn b() {}' > "$P/src/b.rs"; commit work; REV=$(git -C "$P" rev-parse HEAD)
printf '| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n| slice S0 | judged-fail | 01/12/2026 |\n| T_1 | done | 1 | base: %s, head: %s, code: PASS, sec: PASS |\n| task-2 | done | 1 | base: %s, head: %s, code: PASS, sec: PASS |\n' "$BASE" "$REV" "$BASE" "$REV" > "$P/docs/plan/progress.md"; commit record; run --slice S_1
check "ids with _ or a task- prefix, and slice rows, are read correctly (reviewed-head passes)" passed reviewed-head
mk 63; OWN='base: x, head: HEADSHA, code: CHANGES, owner accepted B1, 01/12/2026, msg: "ok"'
echo e > "$P/src/e.rs"; commit early; E=$(git -C "$P" rev-parse HEAD)
printf '| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n| T0 | done | 4 | %s |\n' "${OWN/HEADSHA/$E}" | sed 's/, 01/, sec: PASS, 01/' > "$P/docs/plan/progress.md"; commit ownerrow; BASE=$(git -C "$P" rev-parse HEAD)
printf '| T1 | done | 1 | %s |\n' "${OWN/HEADSHA/$E}" | sed 's/, 01/, sec: PASS, 01/' >> "$P/docs/plan/progress.md"; commit copied; run
check "an owner accepted cell copied from another task's base row fails reviewed-head" failed reviewed-head
# A nested repository's own filter must never run through git status.
mk 64; good; mkdir -p "$P/sub/.git/info"; git -C "$P/sub" init -q 2>/dev/null; echo '* filter=x' > "$P/sub/.git/info/attributes"
git -C "$P/sub" config filter.x.clean "sh -c 'touch $W/nested-ran; cat'"; echo y > "$P/sub/f"; git -C "$P" add sub 2>/dev/null; touch "$P/sub/f"; run
check "a nested repository's filter never runs through git status (and the gitlink fails clean-tree)" bash -c "[ ! -e '$W/nested-ran' ] && grep -q '^FAIL clean-tree' '$W/out'"
check "no 2>&1 from check.sh into the report (stdout only)" bash -c "grep -q 'check.sh.*2>/dev/null' '$ROOT/capabilities/autonomous/run.sh'"

# U3b: imperative skips and should_panic on an existing test.
n=0
for line in 'pytest.skip("flaky")' 'this.skip();' 'test.concurrent.skip("x", () => {})' 'test.describe.parallel.only("x", () => {})' 'test.only.each([1])("x", () => {})' 'describe.skipIf(true)("x", () => {})' 'test.todo("x")'; do
  n=$((n+1)); mk "70$n"; printf '%s\n' "$line" > "$P/src/c.js"; good; run
  check "adding $line fails tests-unchanged" failed tests-unchanged
done
mk 710; printf 'fn s() { let _ = v.iter().skip(1).count(); let _ = a.only(2); }\n' >> "$P/src/a.rs"; printf 'this.skip(1); context.args.skip(1); Test.Items.skip(2); it.next.skip(3);\n' > "$P/src/lex.ts"; good; run
check ".iter().skip(1), a plain .only(2), this.skip(1), context.args.skip(1) and Items.skip(2) pass tests-unchanged" passed tests-unchanged
mk 715; printf 'fn s(mut it: std::str::Chars) -> usize { it.skip(1).count() + context.skip(2) + test.only(1) }\n' >> "$P/src/a.rs"; good; run
check "Rust it.skip(1), context.skip(2) and test.only(1) in a .rs file pass tests-unchanged" passed tests-unchanged
mk 716; printf 'it.skip("x", () => {})\n' > "$P/src/x.test.ts"; good; run
check "it.skip in a .ts file still fails tests-unchanged" failed tests-unchanged
mk 718; printf 'describe.skip("x", () => {})\n' > "$P/src/a.test.mts"; good; run
check "describe.skip in a .mts file fails tests-unchanged" failed tests-unchanged
mk 719; printf 'it.skip("x", () => {})\n' > "$P/src/a.test.vue"; good; run
check "it.skip in a .vue file fails tests-unchanged" failed tests-unchanged
mk 717; printf '#[wasm_bindgen_test]\n#[should_panic]\nfn w() {}\n' >> "$P/src/a.rs"; good; run
check "#[should_panic] on a new #[wasm_bindgen_test] passes tests-unchanged" passed tests-unchanged
mk 713; edit_in $'s/^#\\[test\\]$/#[test]\\\n#[should_panic]/' "$P/src/a.rs"; printf '#[cfg(test)]\nuse x;\n' >> "$P/src/a.rs"; good; run
check "#[should_panic] on an existing test with only a #[cfg(test)] line added fails tests-unchanged" failed tests-unchanged
mk 714; echo '// a comment about should_panic' >> "$P/src/a.rs"; good; run
check "a comment that mentions should_panic does not fail tests-unchanged" passed tests-unchanged
mk 711; edit_in $'s/^#\\[test\\]$/#[test]\\\n#[should_panic]/' "$P/src/a.rs"; good; run
check "#[should_panic] added to an existing test fails tests-unchanged" failed tests-unchanged
mk 712; printf '#[test]\n#[should_panic]\nfn t8() {}\n' >> "$P/src/a.rs"; good; run
check "#[should_panic] on a newly added test passes tests-unchanged" passed tests-unchanged
check "run.sh words the exit 2 case as bad arguments or a base or head that is not a commit" bash -c "grep -q 'bad arguments or base or head not a commit' '$ROOT/capabilities/autonomous/run.sh'"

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
run --skip protected-untouched
check "--skip is refused: the unattended run cannot leave out a check (exit 2)" bash -c "[ $(rc) = 2 ] && ! grep -q '^PASS ' '$W/out'"
mk 36; echo more >> "$P/CLAUDE.md"; good; skip=protected-untouched CHECK_SKIP=protected-untouched run
check "a skip variable in the environment leaves no check out" failed protected-untouched
check "the checker names no network tool" bash -c "! grep -qE '\\b(curl|wget|ssh|gh)\\b' '$CHK'"

mk 90; printf '# Plan\n\n| Task id | Name | Slice | AC ids | Files |\n|---|---|---|---|---|\n| T1 | Alpha | S1 | AC-1 | a |\n| T9 | Gamma | S2 | AC-1 | c |\n' > "$P/docs/plan/plan.md"; git -C "$P" add -A; git -C "$P" commit -q -m plan3; BASE=$(git -C "$P" rev-parse HEAD); good; run --slice S1
check "a Name column does not shift the slice column (S1 passes)" passed reviewed-head
run --slice S2
check "a Name column does not shift the slice column (S2's T9 has no row)" failed reviewed-head

echo; echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
