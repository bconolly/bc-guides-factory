#!/usr/bin/env bash
# Tests for scripts/comment-ratchet.sh. Run: bash tests/comment_ratchet_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }

R=$(mktemp -d); trap 'rm -rf "$R"' EXIT
cd "$R" && git init -q && git config user.email t@example.com && git config user.name t && git config commit.gpgsign false
mkdir scripts && cp "$ROOT/scripts/comment-ratchet.sh" scripts/
RAT="$R/scripts/comment-ratchet.sh"
quiet() { bash "$RAT" >/dev/null; }
printf '#!/usr/bin/env bash\n# one\n# two\necho hi # three\n' > a.sh
printf 'x = 1  # trailing\n# only\n' > b.py
printf '// one\nfn f() {} // two\n' > c.rs
printf -- '-- one\nSELECT 1;\n' > d.sql
git add -A; git commit -qm base

check "counts whole-line and trailing comments, not the shebang" bash -c "[ \"\$(cd '$R' && bash '$RAT' --update >/dev/null; awk '\$1==\"a.sh\"{print \$2}' scripts/comment-baseline.txt)\" = 3 ]"
check "counts python, rust and sql comments" bash -c "cd '$R'; grep -qx 'b.py 2' scripts/comment-baseline.txt && grep -qx 'c.rs 2' scripts/comment-baseline.txt && grep -qx 'd.sql 1' scripts/comment-baseline.txt"
check "passes at baseline" quiet

echo '# four' >> a.sh
out=$(bash "$RAT" 2>&1); rc=$?
check "fails when a file grows, naming the file and both counts" bash -c "[ $rc -eq 1 ] && printf '%s' '$out' | grep -q 'a.sh' && printf '%s' '$out' | grep -q '4' && printf '%s' '$out' | grep -q '3'"
git checkout -q a.sh
printf '#!/usr/bin/env bash\n# one\n' > a.sh
check "passes when a file shrinks" quiet
git checkout -q a.sh

printf '# new\n' > new.sh
out=$(bash "$RAT" 2>&1); rc=$?
check "fails for a new file with comments, not in the baseline" bash -c "[ $rc -eq 1 ] && printf '%s' '$out' | grep -q 'new.sh'"
printf 'echo no comments\n' > new.sh
check "passes for a new file with no comments" quiet
rm new.sh

mkdir -p capabilities/rag/library/x .claude/skills/security-audit
printf '// --- \n// name: x\n' > capabilities/rag/library/x/s.ts
printf '# vendored\n' > .claude/skills/security-audit/s.sh
printf '/// doc\n//! mod doc\nfn g() {}\n' > e.rs
printf '#\n#   \necho a # \n' > blank.sh
printf 'import os  # noqa: E402\nx = 1\n' > n.py
printf 'echo a # shellcheck disable=SC2086\n# shellcheck disable=SC2034\n' > s.sh
printf 'uses: a/b@abc # v4\n' > w.yml
check "exemptions are not counted (library, vendored skill, rustdoc, blank, noqa, shellcheck, pin)" quiet

bash "$RAT" --update >/dev/null
check "--update rewrites the baseline as 'path count' lines, sorted, no zero counts" bash -c "grep -qx 'a.sh 3' scripts/comment-baseline.txt && ! grep -q ' 0\$' scripts/comment-baseline.txt && sort -c scripts/comment-baseline.txt"
check "--update lowers the baseline after a shrink" bash -c "printf '#!/bin/sh\n' > a.sh; bash '$RAT' --update >/dev/null; ! grep -q '^a.sh ' scripts/comment-baseline.txt && bash '$RAT' >/dev/null"
check "an unknown option is refused" bash -c "! bash '$RAT' --bogus >/dev/null 2>&1"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
