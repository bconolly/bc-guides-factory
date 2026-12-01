#!/usr/bin/env bash
# Tests for scripts/comment-ratchet.sh. Run: bash tests/comment_ratchet_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
R=$(mktemp -d) || exit 1
trap 'rm -rf "$R"' EXIT
cd "$R" || exit 1
git init -q && git config user.email t@example.com && git config user.name t && git config commit.gpgsign false
mkdir scripts && cp "$ROOT/scripts/comment-ratchet.sh" scripts/
RAT="$R/scripts/comment-ratchet.sh"; BL=scripts/comment-baseline.txt
printf '#!/usr/bin/env bash\n# one\n# two\necho hi # three\n' > a.sh
printf 'x = 1  # trailing\n# only\n' > b.py
printf '// one\nfn f() {} // two\n' > c.rs
printf -- '-- one\nSELECT 1; -- two\n' > d.sql
printf '# ps\nGet-Item x # two\n' > e.ps1
printf '# toml\nk = 1 # two\n' > f.toml
printf '// ts\nconst a = 1 // two\n' > g.ts
printf '// tsx\n' > h.tsx
printf '// cjs\n' > i.cjs
printf 'echo no comments\n' > zz.sh
run() { out=$(bash "$RAT" "$@" 2>&1); rc=$?; }
rc_is() { [ "$rc" -eq "$1" ]; }
out_has() { printf '%s\n' "$out" | grep -qxF -- "$1"; }
has_line() { grep -qxF -- "$1" "$BL"; }
reset() { git reset -q --hard; git clean -qfdx; }
run --update; git add -A; git commit -qm base

check "--update exits 0 even when the last sorted file has no comments" rc_is 0
check "counts whole-line and trailing comments, not the shebang" has_line 'a.sh 3'
check "counts python, rust and sql comments, including a trailing '-- '" bash -c 'grep -qx "b.py 2" "$1" && grep -qx "c.rs 2" "$1" && grep -qx "d.sql 2" "$1"' _ "$BL"
check "counts .ps1, .toml, .ts, .tsx and .cjs" bash -c 'for l in "e.ps1 2" "f.toml 2" "g.ts 2" "h.tsx 1" "i.cjs 1"; do grep -qxF "$l" "$1" || exit 1; done' _ "$BL"
check "files with no comments are not listed" bash -c '! grep -q "^zz.sh " "$1"' _ "$BL"
run; check "passes at baseline" rc_is 0

echo '# four' >> a.sh; run
check "a file that grows fails with exit 1" rc_is 1
check "the failure line names the file and both counts" out_has 'FAIL a.sh: 4 comment lines, baseline 3'
reset
printf '#!/usr/bin/env bash\n# one\n' > a.sh; run
check "a file that shrinks passes" rc_is 0
reset

printf '# new\n' > new.sh; run
check "a new file with comments fails" rc_is 1
check "the new file line says it is not in the baseline" out_has 'FAIL new.sh: 1 comment lines, not in the baseline (a new file starts at 0)'
printf 'echo none\n' > new.sh; run
check "a new file with no comments passes" rc_is 0
reset

mkdir -p capabilities/rag/library/x capabilities/rag/libraryX .claude/skills/security-audit
printf '// --- \n// name: x\n' > capabilities/rag/library/x/s.ts
printf '# vendored\n' > .claude/skills/security-audit/s.sh
printf '/// doc\n//! mod doc\nfn g() {}\n' > e2.rs
printf '#\n#   \necho a # \n' > blank.sh
printf 'import os  # noqa: E402\nx = 1  # noqa\n' > n.py
printf 'echo a # shellcheck disable=SC2086\n# shellcheck disable=SC2034\n' > s.sh
printf 'uses: a/b@abc # v4\n# v1.2\n' > w.yml
printf '#[allow(dead_code)]\nfn h() {}\n' > att.rs
run; check "exemptions are not counted" rc_is 0
printf '# noqa extra\n' > p1.sh; run
check "a comment that only starts with noqa text still counts" out_has 'FAIL p1.sh: 1 comment lines, not in the baseline (a new file starts at 0)'
rm p1.sh; printf '# v4 pinned\n' > p2.sh; run
check "a comment that only starts with a pin tag still counts" out_has 'FAIL p2.sh: 1 comment lines, not in the baseline (a new file starts at 0)'
rm p2.sh; printf 'echo a # see shellcheck disable=SC1 elsewhere\n' > p3.sh; run
check "a pragma word later in the comment still counts" out_has 'FAIL p3.sh: 1 comment lines, not in the baseline (a new file starts at 0)'
rm p3.sh; printf '# noqa: some prose\n' > p4.py; run
check "a noqa with prose after the colon still counts" out_has 'FAIL p4.py: 1 comment lines, not in the baseline (a new file starts at 0)'
rm p4.py; printf 'echo a # shellcheck disable=SC2086 and prose\n' > p5.sh; run
check "a shellcheck disable with prose after the code still counts" out_has 'FAIL p5.sh: 1 comment lines, not in the baseline (a new file starts at 0)'
rm p5.sh; printf 'x = 1  # noqa: E402, F401\necho a # shellcheck disable=SC2086,SC2034\n' > p6.py; run
check "bare pragmas with one or more codes are not counted" rc_is 0
rm p6.py
printf '# c\n' > capabilities/rag/libraryX/s.sh; run
check "a directory that only starts with the library name still counts" out_has 'FAIL capabilities/rag/libraryX/s.sh: 1 comment lines, not in the baseline (a new file starts at 0)'
reset

printf '# x\n' > 'my file.sh'; printf '# x\n' > 'm=x.sh'; printf '# x\n' > ./-x.sh; printf '# x\n' > 'é.sh'
run --update
check "odd names (space, =, leading dash, non-ASCII) are counted" bash -c 'for l in "my file.sh 1" "m=x.sh 1" "-x.sh 1" "é.sh 1"; do grep -qxF -- "$l" "$1" || exit 1; done' _ "$BL"
run; check "odd names pass at baseline" rc_is 0
echo '# y' >> 'm=x.sh'; run
check "a grown file with = in its name fails by name" out_has 'FAIL m=x.sh: 2 comment lines, baseline 1'
reset
printf '# x\n' > $'nl\nx.sh'; run
check "a file name with a newline fails check" rc_is 2
run --update; check "a file name with a newline fails --update" rc_is 2
reset

printf 'a.sh abc\n' > "$BL"; run
check "a non-numeric baseline count fails check" rc_is 2
reset
printf 'a.sh 1234567890\n' > "$BL"; run
check "a baseline count of ten digits fails check" rc_is 2
reset
printf 'garbage\n' > "$BL"; run
check "a baseline line without a count fails check" rc_is 2
reset

printf 'x\n' > real.txt; rm "$BL"; ln -s real.txt "$BL"
run; check "a symlinked baseline is refused in check" rc_is 2
run --update; check "a symlinked baseline is refused in --update" rc_is 2
check "nothing is written through the symlink" bash -c '[ "$(cat real.txt)" = x ]'
reset
rm "$BL"; mkdir "$BL"; run; check "a baseline that is not a regular file is refused" rc_is 2
reset

printf '#!/bin/sh\n' > a.sh; run --update
check "--update lowers the baseline after a shrink" bash -c '! grep -q "^a.sh " "$1"' _ "$BL"
check "--update leaves no temp file in scripts/" bash -c '[ "$(ls -A scripts | wc -l)" -eq 2 ]'
run; check "check passes after --update" rc_is 0
reset
REALMK=$(command -v mktemp)
mkdir -p fakebin; printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/mk.log"\nexec %s "$@"\n' "$R" "$REALMK" > fakebin/mktemp; chmod +x fakebin/mktemp
rm -f mk.log; PATH="$R/fakebin:$PATH" run; check "check mode passes with a logging mktemp" rc_is 0
check "check mode never creates a temp file in scripts/" bash -c '! grep -q scripts "$1"' _ "$R/mk.log"
reset
run --bogus; check "an unknown option is refused" rc_is 2

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
