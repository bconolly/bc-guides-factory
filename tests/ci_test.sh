#!/usr/bin/env bash
# Tests for the CI helper scripts in template/.github/scripts. Run: bash tests/ci_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
S="$ROOT/template/.github/scripts/check-commit-size.sh"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }

R=$(mktemp -d); trap 'rm -rf "$R"' EXIT
cd "$R" && git init -q && git config user.email t@example.com && git config user.name t && git config commit.gpgsign false
echo base > base.txt && git add -A && git commit -qm base
BASE=$(git rev-parse HEAD)
lines() { seq 1 "$1" | sed 's/^/line /'; }

lines 400 > small.txt; git add -A; git commit -qm "400 lines"
check "passes a commit of exactly 400 lines" bash "$S" "$BASE" HEAD
lines 401 > big.txt; git add -A; git commit -qm "401 lines"
check "fails a commit of 401 lines" bash -c "! bash '$S' '$BASE' HEAD"
git reset -q --hard "$BASE"

lines 5000 > Cargo.lock; lines 5000 > package-lock.json; lines 5000 > yarn.lock; lines 5000 > pnpm-lock.yaml; lines 10 > a.txt
git add -A; git commit -qm "locks and 10 lines"
check "ignores lock files" bash "$S" "$BASE" HEAD
git reset -q --hard "$BASE"

lines 300 > p.txt; git add -A; git commit -qm one
lines 300 > q.txt; git add -A; git commit -qm two
check "counts each commit on its own, not the total" bash "$S" "$BASE" HEAD
git reset -q --hard "$BASE"

lines 300 > m.txt; git add -A; git commit -qm one
lines 100 >> m.txt; lines 301 > n.txt; git add -A; git commit -qm "401 changed lines over two files"
check "adds up all files in one commit" bash -c "! bash '$S' '$BASE' HEAD"
git reset -q --hard "$BASE"

head -c 3000 /dev/urandom > blob.bin; git add -A; git commit -qm binary
check "does not fail on a binary file" bash "$S" "$BASE" HEAD
check "fails on an unknown base sha" bash -c "! bash '$S' deadbeefdeadbeefdeadbeefdeadbeefdeadbeef HEAD"
mkdir -p web && lines 5000 > web/package-lock.json && lines 5 > web/a.txt; git add -A; git commit -qm "nested lock"
check "ignores a lock file in a subfolder" bash "$S" "$BASE" HEAD
git reset -q --hard "$BASE"
git checkout -q -b side; lines 300 > side1.txt; git add -A; git commit -qm "side 300"; lines 300 > side2.txt; git add -A; git commit -qm "side 300 more"; git checkout -q -; MAINB=$(git rev-parse --abbrev-ref HEAD)
git checkout -q "$MAINB" 2>/dev/null; lines 5 > t.txt; git add -A; git commit -qm "main small"
BASE2=$(git rev-parse HEAD)
git merge -q --no-ff side -m "merge side" 2>/dev/null
check "skips merge commits (600 lines in the merge, 300 per commit)" bash "$S" "$BASE2" HEAD
check "fails without arguments" bash -c "! bash '$S'"

# Vendored security-audit skill is excluded; the same size elsewhere still fails.
git reset -q --hard "$BASE"
mkdir -p .claude/skills/security-audit && lines 900 > .claude/skills/security-audit/validate.cjs; git add -A; git commit -qm "vendored 900 lines"
check "ignores the vendored security-audit skill" bash "$S" "$BASE" HEAD
lines 401 > other.txt; git add -A; git commit -qm "401 elsewhere"
check "still fails 401 lines outside the vendored skill" bash -c "! bash '$S' '$BASE' HEAD"
git reset -q --hard "$BASE"
mkdir -p .claude/skills && lines 401 > .claude/skills/other.md; git add -A; git commit -qm "401 in another skill"
check "only the security-audit folder is excluded" bash -c "! bash '$S' '$BASE' HEAD"

# Running from a subfolder must still count files at the repo root.
git reset -q --hard "$BASE"
mkdir -p sub; lines 500 > root-big.txt; git add -A; git commit -qm "500 at root"
check "counts the whole repo when run from a subfolder" bash -c "cd sub && ! bash '$S' '$BASE' HEAD"

# The manual split advice the installer prints when it does not commit: this copy of template/ in six commits must pass this check.
# It copies only template/, so it is smaller than a real install (which adds a few files and can need more commits).
git reset -q --hard "$BASE"
cp -R "$ROOT/template/." . && rm -rf .claude/skills/security-audit && cp -R "$ROOT/template/.claude/skills/security-audit" .claude/skills/
git add .claude/agents .github; git commit -qm "agents and github"
git add .claude/skills/[abcdefghijklmnop]*; git commit -qm "skills a to p"
git add .claude/skills; git commit -qm "the other skills"
git add .claude/hooks; git commit -qm "hooks"
git add .claude/settings.json; git commit -qm "settings"
git add -A; git commit -qm "rest"
check "the manual six-part split advice passes the size check on template/ alone" bash "$S" "$BASE" HEAD

# The workflow itself: mutation and coverage never gate, and the hardening stays.
W="$ROOT/template/.github/workflows/ci.yml"
check "ci.yml keeps persist-credentials false on every checkout" bash -c "[ \$(grep -c 'actions/checkout@' '$W') -eq \$(grep -c 'persist-credentials: false' '$W') ]"
check "ci.yml has at least four continue-on-error steps" bash -c "[ \$(grep -cF 'continue-on-error: true' '$W') -ge 4 ]"
check "ci.yml has no mutation or coverage threshold" bash -c "! grep -qiE 'thresholds|fail-under|fail-uncovered|\"break\"[[:space:]]*:|(^|[[:space:]])break[[:space:]]*:' '$W'"
check "ci.yml timeouts: rust 55, web 35, and every report step has its own 15, 10 or 10" bash -c "grep -A3 -E '^  rust:' '$W' | grep -qF 'timeout-minutes: 55' && grep -A3 -E '^  web:' '$W' | grep -qF 'timeout-minutes: 35' && [ \$(grep -cE 'timeout-minutes: (15|10)\$' '$W') -ge 4 ]"
check "ci.yml report steps come after the SBOM uploads" bash -c "ln() { grep -nF \"\$1\" '$W' | head -1 | cut -d: -f1; }; [ \$(ln 'name: sbom-rust') -lt \$(ln 'Install mutation and coverage tools') ] && [ \$(ln 'Install mutation and coverage tools') -lt \$(ln 'Mutation testing on changed code') ] && [ \$(ln 'Mutation testing on changed code') -lt \$(ln 'Coverage summary, Rust') ] && [ \$(ln 'name: sbom-web') -lt \$(ln 'Coverage summary, web') ] && [ \$(ln 'Coverage summary, web') -lt \$(ln 'Mutation testing on changed files') ]"
check "ci.yml Stryker is never downloaded by npx" bash -c "grep -qF 'npx --no -- stryker run' '$W' && ! grep -qE 'npx +stryker' '$W'"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
