#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPLAY="$ROOT/capabilities/benchmark/replay.sh"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
rc_is() { local want="$1"; shift; "$@" >"$W/out" 2>&1; local got=$?; [ "$got" = "$want" ] || { echo "want rc $want, got $got"; cat "$W/out"; return 1; }; }
said() { grep -qF -- "$1" "$W/out" || { echo "output lacks: $1"; cat "$W/out"; return 1; }; }

W=$(mktemp -d); W=$(cd "$W" && pwd -P); trap 'rm -rf "$W"' EXIT
F="$W/factory"; export ARMATURE_EVAL_ROOT="$W/eval"
g() { git -C "$F" -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }
sha() { g rev-parse HEAD; }

mkfactory() {
  rm -rf "$F" "$ARMATURE_EVAL_ROOT"; mkdir -p "$F/src" "$F/.claude" "$F/docs/plan" "$F/capabilities/benchmark"
  git init -q "$F"
  cp "$ROOT/install.sh" "$F/install.sh"; cp -R "$ROOT/template" "$F/template"
  echo "root harness" > "$F/.claude/own.md"; echo "root rules" > "$F/CLAUDE.md"; echo "old plan" > "$F/docs/plan/plan.md"
  echo "fn base() {}" > "$F/src/lib.rs"
  g add -A; g commit -q -m base; BASE=$(sha)
  echo "fn solution_one() {}" > "$F/src/solution.rs"; g add -A; g commit -q -m later1
  echo "secret reference tests" > "$F/src/tests.rs"; g add -A; g commit -q -m later2; HEAD40=$(sha)
  echo "tweak" >> "$F/template/CLAUDE.md"; g add -A; g commit -q -m harness; HREF=$(sha)
  cp "$REPLAY" "$F/capabilities/benchmark/replay.sh"
  echo "Baseline: $HREF" > "$F/docs/harness-changes.md"
  mkdir -p "$F/capabilities/benchmark/replay/ET-1"
  printf '# plan\n- [ ] one task\n' > "$F/capabilities/benchmark/replay/ET-1/plan.md"
  printf '## How to run it\n\nn/a\n' > "$F/capabilities/benchmark/replay/ET-1/architecture.md"
  printf '# comment\nBASE=%s\nHEAD=%s\nCHECK=bash check.sh\n' "$BASE" "$HEAD40" > "$F/capabilities/benchmark/replay/ET-1/task.env"
  S="$ARMATURE_EVAL_ROOT/scratch/ET-1-before-1"
}
fx() { echo "$F/capabilities/benchmark/replay/ET-1/$1"; }
rp() { ( cd "$F" && bash capabilities/benchmark/replay.sh prepare "$@" ); }
good() { rp --task ET-1 --arm before --run 1 --harness-ref "$HREF"; }
sg() { git -C "$S" "$@"; }
refused() { rc_is 2 "$@" && said "$MSG" && [ -z "$(ls -A "$ARMATURE_EVAL_ROOT/scratch" 2>/dev/null)" ]; }

mkfactory
check "no arguments is refused with rc 2" rc_is 2 bash "$REPLAY"
check "an unknown subcommand is refused" rc_is 2 bash "$REPLAY" run
check "a good prepare succeeds and prints the scratch path" rc_is 0 good
check "the scratch path is printed" said "$S"
check "scratch holds the base file" test -f "$S/src/lib.rs"
check "scratch holds nothing added after the base" test ! -e "$S/src/solution.rs" -a ! -e "$S/src/tests.rs"
check "scratch has exactly one commit, on the replay branch" test "$(sg rev-list --count --all)" = 1 -a "$(sg branch --show-current)" = replay/ET-1-before-1
check "scratch tree is clean" test -z "$(sg status --porcelain)"
check "scratch lacks the factory's own harness" test ! -e "$S/.claude/own.md" -a "$(cat "$S/CLAUDE.md")" != "root rules"
check "installed template files are byte-equal to the harness ref's" bash -c '
  cd "$1/template" && for f in .claude/settings.json .claude/hooks/plan-gate.sh docs/eval-tasks.md; do cmp -s "$f" "$2/$f" || exit 1; done' _ "$S" "$F/template"
check "the harness ref template carries the tweak the base lacks" grep -q tweak "$S/CLAUDE.md"
check "plan and architecture come from the fixture" bash -c 'cmp -s "$1" "$2/docs/plan/plan.md" && cmp -s "$3" "$2/docs/plan/architecture.md"' _ "$(fx plan.md)" "$S" "$(fx architecture.md)"
check "APPROVED line 2 is the plan blob hash" test "$(sed -n 2p "$S/docs/plan/APPROVED")" = "$(sg hash-object docs/plan/plan.md)"
check "the scratch is outside the factory repository" bash -c '! git -C "$(dirname "$1")" rev-parse --git-dir >/dev/null 2>&1' _ "$S"
check "a second run to the same scratch is refused" rc_is 2 good
check "the factory repository is untouched" test -z "$(g status --porcelain --untracked-files=no)"

MSG="Baseline"; mkfactory
check "arm before needs the Baseline" refused rp --task ET-1 --arm before --run 1 --harness-ref "$BASE"
mkfactory; check "arm after may use any harness ref" rc_is 0 rp --task ET-1 --arm after --run 2 --harness-ref "$BASE"
mkfactory
MSG="40 lower-case hex"; check "a short harness ref is refused" refused rp --task ET-1 --arm after --run 1 --harness-ref abc
MSG="not in this repository"; check "an unknown commit is refused" refused rp --task ET-1 --arm after --run 1 --harness-ref "$(printf 'a%.0s' {1..40})"
MSG="task must look like"; check "a task id with a path is refused" refused rp --task ../ET-1 --arm after --run 1 --harness-ref "$HREF"
MSG="arm must be"; check "a bad arm is refused" refused rp --task ET-1 --arm both --run 1 --harness-ref "$HREF"
MSG="run must be"; check "a bad run is refused" refused rp --task ET-1 --arm after --run 0 --harness-ref "$HREF"
MSG="no fixture folder"; check "a missing fixture is refused" refused rp --task ET-9 --arm after --run 1 --harness-ref "$HREF"

MSG="not allowed"; echo "fn t() {}" > "$(fx extra.rs)"; check "a fixture with an extra file is refused" refused rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"; rm -f "$(fx extra.rs)"
MSG="task.env has a line"; echo 'EVIL=$(touch /tmp/pwned-replay)' >> "$(fx task.env)"; check "an unknown task.env key is refused" refused rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"
mkfactory; printf '\nCHECK=x\n' >> "$(fx task.env)"; MSG="twice"; check "a repeated task.env key is refused" refused rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"
mkfactory; sed -i 's/^CHECK=.*/CHECK=$(touch '"${W//\//\\/}"'\/pwned)/' "$(fx task.env)"
check "task.env is data: a command substitution is never run" rc_is 0 rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"
check "no file was created by task.env text" test ! -e "$W/pwned"
mkfactory; sed -i 's/^BASE=.*/BASE=zz/' "$(fx task.env)"; MSG="BASE must be"; check "a bad BASE is refused" refused rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"

mkfactory; export ARMATURE_EVAL_ROOT="$F/evalroot"; MSG="inside the factory"
check "an eval root inside the factory is refused" rc_is 2 rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"
check "...with the reason" said "$MSG"
export ARMATURE_EVAL_ROOT="$W/eval"

prop_no_later_objects() {
  local seed="$1" n i f later_objs o
  RANDOM=$seed; mkfactory
  n=$((RANDOM % 5 + 1))
  for i in $(seq 1 $n); do
    f="src/f$((RANDOM % 3))_$i.rs"; echo "payload $seed $i $RANDOM$RANDOM" > "$F/$f"
    [ $((RANDOM % 2)) = 0 ] || echo "edit $i $RANDOM$RANDOM" >> "$F/src/lib.rs"
    g add src; g commit -q -m "later $i"
  done
  local newhead; newhead=$(sha)
  later_objs=$(g rev-list --objects "$BASE..$newhead" | cut -d' ' -f1 | sort -u)
  base_objs=$(g rev-list --objects "$BASE" | cut -d' ' -f1 | sort -u)
  only_later=$(comm -23 <(printf '%s\n' "$later_objs") <(printf '%s\n' "$base_objs"))
  rp --task ET-1 --arm after --run 1 --harness-ref "$BASE" >/dev/null 2>&1 || { echo "seed $seed: prepare failed"; return 1; }
  for o in $only_later; do
    if git -C "$ARMATURE_EVAL_ROOT/scratch/ET-1-after-1" cat-file -e "$o" 2>/dev/null; then echo "seed $seed: later object $o is in scratch: $(g rev-list --objects "$BASE..$newhead" | grep $o)"; return 1; fi
  done
  ! git -C "$ARMATURE_EVAL_ROOT/scratch/ET-1-after-1" cat-file -e "$newhead" 2>/dev/null
}
prop_all() { local s; for s in 11 22 33 44 55 66 77 88; do prop_no_later_objects "$s" || return 1; done; }
check "property: no object reachable only from later commits is in scratch (8 seeds)" prop_all

echo "passed $pass, failed $fail"; [ "$fail" -eq 0 ]
