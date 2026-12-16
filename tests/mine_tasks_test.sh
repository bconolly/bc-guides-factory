#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/capabilities/_lib/git-safe.sh"
MINE="$ROOT/capabilities/benchmark/mine-tasks.sh"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh"
W=$(mktemp -d); W=$(cd "$W" && pwd -P); trap 'rm -rf "$W"' EXIT
R="$W/repo"
g() { git -C "$R" -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>"$W/err"; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/err"; return 1; }; }
mine() { bash "$MINE" --repo "$R" "$@"; }
commit() { local m="$1" p; shift; for p in "$@"; do mkdir -p "$R/$(dirname "$p")"; echo "$m" >> "$R/$p"; done; g add -- "$@"; g commit -q -m "$m"; }

git init -q "$R"; commit root README.md
commit c_test tests/a_test.sh src/a.sh
commit c_src_only src/b.sh
commit c_guard template/x.md tests/b_test.sh
commit c_install install.sh tests/c_test.sh
commit c_claude .claude/own.md tests/d_test.sh
commit c_test_only tests/e_test.sh
commit c_spec web/f.spec.ts

head_of() { g log --format=%H --grep="^$1\$" -n1; }
out=$(mine); tabs=$(printf '\t')

check "a commit that changes a test file is listed with base, head and test path" bash -c '
  grep -qxF "$1" <<<"$2"' _ "$(g rev-parse "$(head_of c_test)^")${tabs}$(head_of c_test)${tabs}tests/a_test.sh" "$out"
heads() { cut -f2 <<<"$1"; }
check "a spec file change is listed" bash -c 'grep -qxF "$1" <<<"$2"' _ "$(head_of c_spec)" "$(heads "$out")"
check "a commit that changes only non-test files is not listed" bash -c '! grep -qxF "$1" <<<"$2"' _ "$(head_of c_src_only)" "$(heads "$out")"
check "the root commit is not listed" bash -c '! grep -qxF "$1" <<<"$2"' _ "$(g rev-list --max-parents=0 HEAD)" "$(heads "$out")"
check "commits touching template, install.sh or .claude are excluded" bash -c '
  for m in c_guard c_install c_claude; do ! cut -f2 <<<"$2" | grep -qxF "$(git -C "$1" log --format=%H --grep="^$m\$" -n1)" || exit 1; done' _ "$R" "$out"
check "output is exactly the three eligible commits, one line each" bash -c '[ "$(wc -l <<<"$1")" = 3 ]' _ "$out"
check "each line has three tab-separated fields" bash -c '[ -z "$(awk -F"\t" "NF!=3" <<<"$1")" ]' _ "$out"
check "output is stable across runs" bash -c '[ "$1" = "$2" ]' _ "$out" "$(mine)"

g checkout -q -b side; commit s_test tests/s_test.sh; g checkout -q -; commit m_other src/m.sh
g merge -q --no-ff -m merged side
check "a merge commit is skipped but its side commits are listed" bash -c '
  ! cut -f2 <<<"$3" | grep -qxF "$1" && cut -f2 <<<"$3" | grep -qxF "$2"' _ "$(g rev-parse HEAD)" "$(head_of s_test)" "$(mine)"

commit z_newest tests/z_test.sh
check "without --max several eligible commits are listed" bash -c '[ "$(wc -l <<<"$1")" -gt 1 ]' _ "$(mine)"
check "--max 1 examines only the newest commit, so lists exactly it" bash -c '[ "$1" = "$2" ]' _ "$(mine --max 1 | cut -f2)" "$(head_of z_newest)"
check "a revision argument narrows the walk" bash -c '[ "$(wc -l <<<"$1")" = 1 ]' _ "$(mine "$(head_of c_test)")"
check "a non-numeric --max exits 2" rc_is 2 mine --max x
check "a zero --max exits 2" rc_is 2 mine --max 0
check "an unknown option exits 2" rc_is 2 mine --bogus
check "an unknown revision exits 2" rc_is 2 mine nosuchrev
check "a revision that looks like an option exits 2" rc_is 2 mine -- --output=x
check "a missing repo exits 2" rc_is 2 bash "$MINE" --repo "$W/nope"
check "a repo with a filter in its config is refused with exit 2" bash -c '
  git -C "$1" config filter.x.clean cat; bash "$2" --repo "$1" >/dev/null 2>&1; rc=$?; git -C "$1" config --unset filter.x.clean; [ "$rc" = 2 ]' _ "$R" "$MINE"

before=$(cd "$R" && find . -path ./.git -prune -o -print | sort; git -C "$R" for-each-ref; cat "$R/.git/HEAD"; find "$R/.git" -type f | sort | sha1sum)
mine >/dev/null
after=$(cd "$R" && find . -path ./.git -prune -o -print | sort; git -C "$R" for-each-ref; cat "$R/.git/HEAD"; find "$R/.git" -type f | sort | sha1sum)
check "mining writes nothing in the repository" [ "$before" = "$after" ]
check "the script makes no network or model call" bash -c '! grep -Eq "curl|wget|claude|ssh|git (fetch|pull|push|clone)" "$1"' _ "$MINE"
check "the script reuses the shared guard check and test-path definition" bash -c 'grep -q touches_task_guard "$1" && grep -q TEST_PATH_RE "$1" && ! grep -q "tests?|__tests__" "$1"' _ "$MINE"

seed_rng 20261216
paths=(src/a.sh src/b.sh docs/x.md tests/t_test.sh lib/u.spec.ts template/t.md install.sh .github/w.yml .claude/a.md .mcp.json CLAUDE.md CLAUDE.local.md template/.claude/h.sh x/test_y.py)
guard_hits=0; order_bad=0; cases=40
for ((i=0; i<cases; i++)); do
  rm -rf "$R"; git init -q "$R"; commit root README.md
  for ((k=0; k<8; k++)); do
    set=(); n=$((RANDOM % 3 + 1))
    for ((j=0; j<n; j++)); do set+=("${paths[RANDOM % ${#paths[@]}]}"); done
    commit "p$i-$k" "${set[@]}"
  done
  out=$(mine)
  while IFS=$'\t' read -r b h _; do
    [ -n "$h" ] || continue
    [ -z "$(git -C "$R" diff --name-only "$b" "$h" -- "${TASK_GUARD_PATHS[@]}")" ] || guard_hits=$((guard_hits+1))
  done <<<"$out"
  mapfile -t shuf < <(git -C "$R" rev-list HEAD | awk 'BEGIN{srand('"$RANDOM"')}{print rand() "\t" $0}' | sort | cut -f2)
  [ "$(mine "${shuf[@]}")" = "$out" ] || order_bad=$((order_bad+1))
done
check "property ($cases histories): no listed commit touches a guard path" [ "$guard_hits" = 0 ]
check "property ($cases histories): shuffling the revision list does not change the output" [ "$order_bad" = 0 ]

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
