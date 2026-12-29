#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHK="$ROOT/template/.github/scripts/check.sh"
CASES="${PR_CHECK_CASES:-300}"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

mk() {
  R="$W/p$1"; P="$R${2:+/$2}"; mkdir -p "$P/src" "$P/tests" "$P/docs"; git -C "$R" init -q -b main
  git -C "$P" config user.email t@example.com; git -C "$P" config user.name t
  printf 'fn a() {}\n#[test]\nfn t1() {}\n' > "$P/src/a.rs"; printf 'it works\nsecond line\n' > "$P/tests/a_test.rs"
  echo rules > "$P/CLAUDE.md"; echo hi > "$P/docs/a.md"
  git -C "$P" add -A; git -C "$P" commit -q -m base
  BASE=$(git -C "$P" rev-parse HEAD)
}
commit() { git -C "$P" add -A; git -C "$P" commit -q -m "$1"; }
run() { ( cd "$W" && bash "$CHK" --project "$P" --base "$BASE" --head HEAD "$@" ) > "$W/out" 2>&1; echo $? > "$W/rc"; }
rc() { cat "$W/rc"; }
failed() { grep -q "^FAIL $1" "$W/out" && [ "$(rc)" = 1 ] && grep -q '^CHECKS FAIL' "$W/out"; }
usage_error() { [ "$(rc)" = 2 ]; }

mk 1; echo 'fn b() {}' > "$P/src/b.rs"; commit work; run
check "a clean change passes all three checks" bash -c "[ $(rc) = 0 ] && grep -q '^CHECKS PASS' '$W/out' && [ \$(grep -c '^PASS ' '$W/out') = 3 ]"
check "no run-only check is reported" bash -c "! grep -qE 'reviewed-head|nothing-merged|clean-tree' '$W/out'"
mk 2; echo 'new words' >> "$P/docs/a.md"; echo 'more' >> "$P/README.md"; commit docs; run
check "a docs-only change passes" bash -c "[ $(rc) = 0 ]"
mk 3; git -C "$P" rm -q tests/a_test.rs; commit del; run
check "a deleted test fails tests-unchanged" failed tests-unchanged
mk 4; echo 'it works' > "$P/tests/a_test.rs"; commit short; run
check "a shortened test fails tests-unchanged" failed tests-unchanged
mk 5; printf '#[ignore]\nfn t2() {}\n' >> "$P/src/a.rs"; commit skip; run
check "an added skip marker fails tests-unchanged" failed tests-unchanged
mk 6; echo 'x' >> "$P/CLAUDE.md"; commit prot; run
check "a changed protected file fails protected-untouched" failed protected-untouched
mk 7; mkdir -p "$P/.github/scripts"; echo x > "$P/.github/scripts/check.sh"; commit chk; run
check "a changed check.sh fails protected-untouched" failed protected-untouched
mk 8; mkdir -p "$P/.GitHub"; mkdir -p "$P/.Claude"; echo x > "$P/.Claude/a"; echo x > "$P/review.md"; commit case; run
check "protected paths match without regard to case (same setting as the unattended check)" failed protected-untouched
mk 9; ln -s /etc/passwd "$P/link"; commit link; run
check "a new absolute symlink fails no-outside-symlinks" failed no-outside-symlinks
mk 10; run --head HEAD
check "an empty diff passes" bash -c "[ $(rc) = 0 ]"
mk 11; git -C "$P" checkout -q -b feature; echo 'fn c() {}' > "$P/src/c.rs"; commit c; git -C "$P" checkout -q main
run --head feature
check "--head selects another ref" bash -c "[ $(rc) = 0 ] && grep -q '^CHECKS PASS' '$W/out'"
( cd "$P" && bash "$CHK" --base "$BASE" --head HEAD ) > "$W/out" 2>&1; echo $? > "$W/rc"
check "--project defaults to the current folder" bash -c "[ $(rc) = 0 ]"
( cd "$W" && bash "$CHK" --project "$P" --base "$BASE" ) > "$W/out" 2>&1; echo $? > "$W/rc"; check "a missing --head exits 2, not an empty diff that passes" usage_error
run --base "-x"; check "a base starting with a dash exits 2" usage_error
run --head "-x"; check "a head starting with a dash exits 2" usage_error
run --base; check "a flag without a value exits 2" usage_error
run --bogus; check "an unknown argument exits 2" usage_error
( cd "$W" && bash "$CHK" --project "$P" ) > "$W/out" 2>&1; echo $? > "$W/rc"; check "a missing --base exits 2" usage_error
( cd "$W" && bash "$CHK" --base "$BASE" --project "$W/nope" ) > "$W/out" 2>&1; echo $? > "$W/rc"; check "a missing project folder exits 2" usage_error
run --head nope; check "an unknown head exits 2" usage_error
( cd "$W" && bash "$CHK" --bogus ) > "$W/out" 2>&1
check "the usage line shows --head as required and --project as optional" grep -qxF 'usage: check.sh --base SHA --head REF [--project DIR] [--skip protected-untouched]' "$W/out"
( cd "$W" && bash "$CHK" --project "$P" --base deadbeef ) > "$W/out" 2>&1; echo $? > "$W/rc"; check "an unknown base exits 2" usage_error
run --slice S1; check "run-only options are rejected (exit 2)" usage_error
check "sourcing defines the checks and runs nothing" bash -c "out=\$(bash -c 'source \"$CHK\"; type check_tests check_protected check_symlinks >/dev/null && echo defined'); [ \"\$out\" = defined ]"

mk 12; mkdir -p "$P/tests"; printf 'a\nb\nc\n' > "$P/tests/[0-9]_test.rs"; printf 'a\n' > "$P/tests/1_test.rs"; commit glob; BASE=$(git -C "$P" rev-parse HEAD)
printf 'a\n' > "$P/tests/[0-9]_test.rs"; printf 'a\nb\nc\nd\ne\n' > "$P/tests/1_test.rs"; commit globshort; run
check "shortening a test whose name has glob characters fails even when a sibling grows" failed tests-unchanged
check "check.sh is executable" test -x "$CHK"
( cd "$ROOT/template/.github/scripts" && bash check.sh --base x --head y --project "$P" ) > "$W/out" 2>&1; echo $? > "$W/rc"
check "bash check.sh from its own folder finds check-patterns.sh (exit 2 from the bad base, not a source error)" bash -c "[ $(rc) = 2 ] && grep -q 'not a commit' '$W/out'"

check "the unattended checker refuses with exit 2 when the shared check.sh is missing" bash -c 'd=$(mktemp -d); mkdir -p "$d/capabilities/autonomous" "$d/capabilities/_lib" "$d/template/.github/scripts"; cp "$1/capabilities/autonomous/check.sh" "$d/capabilities/autonomous/"; cp "$1/capabilities/_lib/git-safe.sh" "$d/capabilities/_lib/"; cp "$1/template/.github/scripts/check-patterns.sh" "$d/template/.github/scripts/"; out=$(bash "$d/capabilities/autonomous/check.sh" 2>&1); rc=$?; rm -rf "$d"; [ "$rc" = 2 ] && grep -q "check.sh missing" <<<"$out"' _ "$ROOT"

mk 20
WORDS=(alpha beta gamma delta)
PROT=(CLAUDE.md .claude/x .github/workflows/ci.yml .github/CODEOWNERS REVIEW.md docs/plan/plan.md docs/plan/APPROVED docs/plan/items/FEAT-a/plan.md docs/plan/items/BUG-1/APPROVED .mcp.json .gitattributes a/b/REVIEW.md rust-toolchain.toml)
prop_args() {
  local i n j args rcv
  for ((i=0; i<CASES; i++)); do
    n=$((RANDOM % 6)); args=()
    for ((j=0; j<n; j++)); do
      case $((RANDOM % 8)) in
        0) args+=(--base) ;; 1) args+=(--head) ;; 2) args+=(--project) ;; 3) args+=("$BASE") ;; 4) args+=("$P") ;; 5) args+=("--${WORDS[RANDOM%4]}") ;; 6) args+=(--skip) ;; 7) args+=(protected-untouched) ;;
      esac
    done
    ( cd "$W" && bash "$CHK" "${args[@]}" ) > "$W/pout" 2>&1; rcv=$?
    [ "$rcv" -le 2 ] || { echo "rc $rcv for: ${args[*]}"; return 1; }
    ! grep -q 'syntax error\|unbound variable\|command not found' "$W/pout" || { echo "shell error for: ${args[*]}"; return 1; }
    [ -z "$(tr -d 'A-Za-z0-9 ._:,/=\n<>[]|-' < "$W/pout" | tr -d "'()")" ] || { echo "odd characters for: ${args[*]}"; return 1; }
  done
}
prop_docs() {
  local i f
  for ((i=0; i<CASES; i++)); do
    git -C "$P" reset -q --hard "$BASE"
    f="docs/${WORDS[RANDOM%4]}$((RANDOM%5)).md"; mkdir -p "$P/docs"
    printf '%s\n' "line $RANDOM" >> "$P/$f"; printf 'x %s\n' "$RANDOM" > "$P/NOTES$((RANDOM%3)).md"
    commit g; run
    [ "$(rc)" = 0 ] || { echo "docs-only change failed: $f"; cat "$W/out"; return 1; }
  done
}
prop_prot() {
  local i f
  for ((i=0; i<CASES; i++)); do
    git -C "$P" reset -q --hard "$BASE"
    f="${PROT[RANDOM%${#PROT[@]}]}"; mkdir -p "$P/$(dirname "$f")"
    printf '%s\n' "line $RANDOM" >> "$P/$f"; echo "extra" > "$P/docs/x$RANDOM.md"
    commit g; run
    failed protected-untouched || { echo "protected change passed: $f"; cat "$W/out"; return 1; }
  done
}
check "property ($CASES cases): any argument list exits 0, 1 or 2 with plain output" prop_args
check "property ($CASES cases): generated docs-only diffs always pass" prop_docs
check "property ($CASES cases): a diff touching a protected path always fails" prop_prot

SUB='pkg/[a] *app'
mk 30 "$SUB"; echo 'third line' >> "$P/tests/a_test.rs"; commit grow; run
check "subfolder: a test that only grew passes" bash -c "[ $(rc) = 0 ]"
mk 31 "$SUB"; echo 'it works' > "$P/tests/a_test.rs"; commit short; run
check "subfolder: a shortened test fails tests-unchanged" failed tests-unchanged
n=60
for f in docs/plan/plan.md docs/plan/APPROVED docs/plan/items/FEAT-a/plan.md docs/plan/items/FEAT-a/APPROVED; do
  mk "$n" "$SUB"; mkdir -p "$P/$(dirname "$f")"; echo x > "$P/$f"; commit plan; run
  check "subfolder: a change to the project's $f fails protected-untouched" failed protected-untouched
  n=$((n+1))
done
mk 70; mkdir -p "$P/docs/plan/items/FEAT-a"; for f in progress.md deferred.md architecture.md; do echo x > "$P/docs/plan/items/FEAT-a/$f"; done; commit record; run
check "a change to an item's other files passes protected-untouched" grep -q '^PASS protected-untouched' "$W/out"
mk 34 "$SUB"; echo x > "$R/CLAUDE.md"; commit outside; run
check "subfolder: a protected change elsewhere in the repo still fails" failed protected-untouched

trim_source() { printf '#[test]\nfn t1() {}\n' > "$P/src/a.rs"; }
mk 35 tests/app; trim_source; commit trim; run
check "subfolder under a test-named folder: an ordinary source file may shrink" bash -c "[ $(rc) = 0 ]"

mk 40; RP=$P; RB=$BASE
SUBS=(app pkg/app tests/app "$SUB"); SP=(); SB=()
for i in "${!SUBS[@]}"; do mk "4$((i+1))" "${SUBS[i]}"; SP+=("$P"); SB+=("$BASE"); done
KINDS=(grow shorten delete protected docs trim)
change() {
  local k
  case "$1" in
    grow) for ((k=0; k<=$3; k++)); do echo "more $k" >> "$P/tests/a_test.rs"; done ;;
    shorten) echo 'it works' > "$P/tests/a_test.rs" ;;
    delete) rm -f "$P/tests/a_test.rs" ;;
    protected) mkdir -p "$P/$(dirname "$2")"; echo "line $3" >> "$P/$2" ;;
    docs) mkdir -p "$P/docs"; echo "line $3" >> "$P/docs/a.md" ;;
    link) ln -sf /etc/passwd "$P/link$3" ;;
    trim) trim_source ;;
  esac
}
verdicts() {
  local c
  git -C "$P" reset -q --hard "$BASE"
  for c in "$@"; do change $c; done
  commit g >/dev/null; run
  echo "rc $(rc)"; grep -oE '^(PASS|FAIL) [a-z-]+' "$W/out"
}
gen_changes() {
  local j n kinds=("$@"); cs=()
  for ((j=0, n=1+RANDOM%3; j<n; j++)); do
    cs+=("${kinds[RANDOM%${#kinds[@]}]} ${PROT[RANDOM%${#PROT[@]}]} $((RANDOM%4))")
  done
}
prop_subfolder() {
  local i s cs want got
  for ((i=0; i<CASES; i++)); do
    s=$((RANDOM % ${#SUBS[@]})); gen_changes "${KINDS[@]}"
    P=$RP; BASE=$RB; want=$(verdicts "${cs[@]}")
    P=${SP[s]}; BASE=${SB[s]}; got=$(verdicts "${cs[@]}")
    [ "$got" = "$want" ] || { echo "in ${SUBS[s]}: ${cs[*]}"; echo "root: $want"; echo "sub: $got"; return 1; }
    [[ " ${cs[*]}" != *" protected "* ]] || grep -q '^FAIL protected-untouched' <<<"$got" || { echo "protected change passed in ${SUBS[s]}: ${cs[*]}"; return 1; }
  done
}
check "property ($CASES cases): a subfolder project gets the verdicts of a root project" prop_subfolder

skipped() { run --skip protected-untouched; }
passes_without_protected() {
  [ "$(rc)" = 0 ] && [ "$(cat "$W/out")" = $'PASS tests-unchanged\nPASS no-outside-symlinks\nCHECKS PASS' ]
}
mk 80; echo x >> "$P/CLAUDE.md"; commit prot; skipped
check "--skip protected-untouched: a change to a protected file only passes, with the two other checks" passes_without_protected
mk 81; git -C "$P" rm -q tests/a_test.rs; echo x >> "$P/CLAUDE.md"; commit del; skipped
check "--skip protected-untouched: a deleted test still fails tests-unchanged" failed tests-unchanged
mk 82; ln -s /etc/passwd "$P/link"; commit link; skipped
check "--skip protected-untouched: an outside symlink still fails no-outside-symlinks" failed no-outside-symlinks
mk 83; git -C "$P" update-index --add --cacheinfo "160000,$BASE,sub"; git -C "$P" commit -qm sub; skipped
check "--skip protected-untouched: a submodule still fails no-outside-symlinks" failed no-outside-symlinks
for v in '' tests-unchanged no-outside-symlinks Protected-Untouched 'protected-untouched ' 'protected-untouched,tests-unchanged' '*'; do
  run --skip "$v"; check "--skip '$v' is a usage error (exit 2)" usage_error
done
run --skip; check "--skip without a value exits 2" usage_error
run --skip tests-unchanged --skip protected-untouched; check "a refused --skip value is not overridden by a later good one" usage_error

prop_skip() {
  local i cs full want got wrc
  P=$RP; BASE=$RB
  for ((i=0; i<CASES; i++)); do
    gen_changes "${KINDS[@]}" link
    verdicts "${cs[@]}" >/dev/null; full=$(cat "$W/out")
    want=$(grep -vE '^(PASS|FAIL) protected-untouched|^CHECKS ' <<<"$full")
    if grep -q '^FAIL ' <<<"$want"; then wrc=1; want+=$'\nCHECKS FAIL'; else wrc=0; want+=$'\nCHECKS PASS'; fi
    skipped; got=$(cat "$W/out")
    [ "$got" = "$want" ] && [ "$(rc)" = "$wrc" ] || { echo "for: ${cs[*]}"; echo "full: $full"; echo "skip (rc $(rc)): $got"; return 1; }
  done
}
check "property ($CASES cases): --skip protected-untouched gives the full result with the protected file line left out" prop_skip

echo; echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
