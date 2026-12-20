#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PAT="$ROOT/template/.github/scripts/check-patterns.sh"
CHK="$ROOT/capabilities/autonomous/check.sh"
GS="$ROOT/capabilities/_lib/git-safe.sh"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
OLD_TEST_PATH_RE='(^|/)(tests?|__tests__|specs?)/|(^|/)test_[^/]*$|_tests?\.[^/]*$|\.(test|spec)\.[^/]*$'
NAMES=(PROTECTED SKIP SKIPJS SHOULD_PANIC TESTMARK MARK ASSERT TEST_PATH_RE)

load() { [ -f "$PAT" ] && source "$PAT"; }
check "the patterns file exists" test -f "$PAT"
check "the patterns file holds assignments only" bash -c '[ -f "$1" ] && ! grep -qvE "^([A-Z_]+='"'"'[^'"'"']*'"'"')?$" "$1"' _ "$PAT"
check "the patterns file defines every pattern" bash -c 'source "$1" 2>/dev/null; shift; for n in "$@"; do [ -n "${!n:-}" ] || exit 1; done' _ "$PAT" "${NAMES[@]}"
check "the patterns file defines nothing else" bash -c '[ -f "$1" ] && ! grep -E "^[A-Za-z_]+=" "$1" | cut -d= -f1 | grep -vxE "$2"' _ "$PAT" "$(IFS='|'; echo "${NAMES[*]}")"
check "git-safe.sh sources the patterns file and defines none of them" bash -c 'grep -q "check-patterns.sh" "$1" && ! grep -qE "^(TEST_PATH_RE|PROTECTED)=" "$1"' _ "$GS"
check "check.sh defines none of the patterns and gets them through git-safe.sh" bash -c 'grep -q "_lib/git-safe.sh" "$1" && ! grep -qE "^($2)=" "$1"' _ "$CHK" "$(IFS='|'; echo "${NAMES[*]}")"
check "sourcing git-safe.sh alone gives TEST_PATH_RE" bash -c 'source "$1"; [ -n "${TEST_PATH_RE:-}" ]' _ "$GS"

prop_protected() {
  load || return 1
  local p d
  local rooted=(.claude/settings.json CLAUDE.md CLAUDE.local.md .mcp.json .gitmodules docs/plan/APPROVED docs/plan/plan.md .github/workflows/ci.yml .github/scripts/check.sh .github/CODEOWNERS REVIEW.md rust-toolchain rust-toolchain.toml .gitattributes)
  for p in "${rooted[@]}"; do [[ "$p" =~ $PROTECTED ]] || { echo "root not matched: $p"; return 1; }; done
  for p in "${rooted[@]}"; do
    case "$p" in docs/plan/*|.github/workflows/*) continue ;; esac
    [[ "sub/dir/$p" =~ $PROTECTED ]] || { echo "nested not matched: $p"; return 1; }
  done
  return 0
}
check "PROTECTED matches every listed path at the root and nested" prop_protected

prop_docs_free() {
  load || return 1
  local i n p seg segs=(docs plan guides notes a b adr spec deep) name names=(plan.md APPROVED REVIEW.md CLAUDE.md CLAUDE.local.md) want got
  for ((i = 0; i < 500; i++)); do
    p=docs; n=$((RANDOM % 4))
    while [ "$n" -gt 0 ]; do seg=${segs[RANDOM % ${#segs[@]}]}; p="$p/$seg"; n=$((n - 1)); done
    if [ $((RANDOM % 3)) = 0 ]; then name=${names[RANDOM % ${#names[@]}]}; else name="n$RANDOM.md"; fi
    p="$p/$name"; want=0; got=0
    case "$p" in docs/plan/plan.md|docs/plan/APPROVED|*/REVIEW.md|*/CLAUDE.md|*/CLAUDE.local.md) want=1 ;; esac
    [[ "$p" =~ $PROTECTED ]] && got=1
    [ "$got" = "$want" ] || { echo "docs path wrong: $p"; return 1; }
  done
  return 0
}
check "PROTECTED matches a generated docs path only for the plan, its approval, REVIEW.md and CLAUDE files (matching those anywhere is stricter and intended)" prop_docs_free
check "PROTECTED matches everything under .github at any depth and not docs/plan/progress.md" bash -c 'source "$1"; for p in .github/dependabot.yml .github/actions/x/action.yml .github/duplicate-allowlist.txt .github/workflows/ci.yml template/.github/workflows/ci.yml .github/scripts/x.sh; do [[ "$p" =~ $PROTECTED ]] || exit 1; done; [[ docs/plan/progress.md =~ $PROTECTED ]] && exit 1; exit 0' _ "$PAT"
check "git-safe.sh refuses explicitly when the patterns file is missing" bash -c 'd=$(mktemp -d); mkdir -p "$d/capabilities/_lib"; cp "$1" "$d/capabilities/_lib/"; out=$(bash -c "source $d/capabilities/_lib/git-safe.sh" 2>&1); rc=$?; rm -rf "$d"; [ "$rc" = 2 ] && grep -q "check-patterns.sh missing" <<<"$out"' _ "$GS"
check "PROTECTED matches only the plan and its approval under docs/plan" bash -c 'source "$1"; for p in docs/plan/APPROVED docs/plan/plan.md; do [[ "$p" =~ $PROTECTED ]] || exit 1; done; for p in docs/plan/progress.md docs/plan/deferred.md docs/plan/sub/plan.md docs/plan/APPROVED.md docs/intent.md; do [[ "$p" =~ $PROTECTED ]] && exit 1; done; exit 0' _ "$PAT"

prop_test_path() {
  load || return 1
  local i n p seg segs=(src tests test spec specs __tests__ lib app a_test.rs test_x.py x.test.ts y.spec.js mytests.go contest.rs latest.md) name ends=(a.rs b_test.py c.test.js d.spec.ts test_e.sh f_tests.go g.txt tests h)
  for ((i = 0; i < 500; i++)); do
    p=; n=$((RANDOM % 4))
    while [ "$n" -gt 0 ]; do seg=${segs[RANDOM % ${#segs[@]}]}; p="$p$seg/"; n=$((n - 1)); done
    p="$p${ends[RANDOM % ${#ends[@]}]}"
    local a=0 b=0
    [[ "$p" =~ $TEST_PATH_RE ]] && a=1
    [[ "$p" =~ $OLD_TEST_PATH_RE ]] && b=1
    [ "$a" = "$b" ] || { echo "differs: $p"; return 1; }
  done
  return 0
}
check "TEST_PATH_RE matches the same 500 generated paths as before" prop_test_path
check "TEST_PATH_RE is byte-equal to the previous value" bash -c 'source "$1"; [ "$TEST_PATH_RE" = "$2" ]' _ "$PAT" "$OLD_TEST_PATH_RE"

P="$W/p"; mkdir -p "$P/src"; git -C "$P" init -q -b main
git -C "$P" config user.email t@example.com; git -C "$P" config user.name t
echo x > "$P/src/a.rs"; git -C "$P" add -A; git -C "$P" commit -q -m base; BASE=$(git -C "$P" rev-parse HEAD); git -C "$P" checkout -q -b feature
fails_protected() {
  git -C "$P" reset -q --hard "$BASE"; mkdir -p "$P/$(dirname "$1")"; echo y > "$P/$1"
  git -C "$P" add -A; git -C "$P" commit -q -m c
  bash "$CHK" --project "$P" --base "$BASE" 2>&1 | grep -q '^FAIL protected-untouched'
}
for f in REVIEW.md .github/CODEOWNERS .github/scripts/x.sh sub/REVIEW.md .github/dependabot.yml .github/actions/x/action.yml .github/duplicate-allowlist.txt .github/workflows/ci.yml template/.github/workflows/ci.yml; do
  check "check.sh fails protected-untouched for a change to $f" fails_protected "$f"
done
passes_protected() { ! fails_protected "$1"; }
check "check.sh still passes protected-untouched for a docs change" passes_protected docs/notes.md

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
