#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/capabilities/_lib/git-safe.sh"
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
  rm -rf "$F" "$ARMATURE_EVAL_ROOT"; mkdir -p "$F/src" "$F/.claude" "$F/docs/plan" "$F/capabilities/benchmark" "$F/capabilities/_lib"
  git init -q "$F"
  cp "$ROOT/install.sh" "$F/install.sh"; cp -R "$ROOT/template" "$F/template"
  echo "root harness" > "$F/.claude/own.md"; echo "root rules" > "$F/CLAUDE.md"; echo "old plan" > "$F/docs/plan/plan.md"
  echo "fn base() {}" > "$F/src/lib.rs"
  g add -A; g commit -q -m base; BASE=$(sha)
  echo "fn solution_one() {}" > "$F/src/solution.rs"; g add -A; g commit -q -m later1
  echo "secret reference tests" > "$F/src/tests.rs"; g add -A; g commit -q -m later2; HEAD40=$(sha)
  echo "tweak" >> "$F/template/CLAUDE.md"; echo "# at-harness-ref" >> "$F/template/.claude/hooks/plan-gate.sh"
  g add -A; g commit -q -m harness; HREF=$(sha)
  echo "# worktree-only" >> "$F/template/.claude/hooks/plan-gate.sh"; echo '{"worktree":1}' > "$F/template/.claude/settings.json"
  g add -A; g commit -q -m after-harness
  cp "$REPLAY" "$F/capabilities/benchmark/replay.sh"; cp "$ROOT/capabilities/_lib/git-safe.sh" "$F/capabilities/_lib/"
  echo "Baseline: $HREF" > "$F/docs/harness-changes.md"
  mkdir -p "$F/capabilities/benchmark/replay/ET-1"
  printf '# plan\n- [ ] one task\n' > "$F/capabilities/benchmark/replay/ET-1/plan.md"
  printf '## How to run it\n\nn/a\n' > "$F/capabilities/benchmark/replay/ET-1/architecture.md"
  printf '# comment\nBASE=%s\nHEAD=%s\nCHECK=bash check.sh\n' "$BASE" "$HEAD40" > "$F/capabilities/benchmark/replay/ET-1/task.env"
  S="$ARMATURE_EVAL_ROOT/scratch/ET-1-before-1"
}
fx() { echo "$F/capabilities/benchmark/replay/ET-1/$1"; }
rp() { ( cd "$F" && bash -c 'source "$1"; shift; replay_prepare "$@"' _ capabilities/benchmark/replay.sh "$@" ); }
snap() { find "$F" -path "$F/.git" -prune -o -print | sort; }
settle_task() { sed -i "s/^BASE=.*/BASE=$1/;s/^HEAD=.*/HEAD=$2/" "$(fx task.env)"; }
good() { rp --task ET-1 --arm before --run 1 --harness-ref "$HREF"; }
sg() { git -C "$S" "$@"; }
refused() { rc_is 2 "$@" && said "$MSG" && [ -z "$(ls -A "$ARMATURE_EVAL_ROOT/scratch" 2>/dev/null)" ]; }

mkfactory
check "no arguments is refused with rc 2" rc_is 2 bash "$REPLAY"
check "an unknown subcommand is refused" rc_is 2 bash "$REPLAY" run
check "prepare is not a public subcommand" rc_is 2 bash "$REPLAY" prepare --task ET-1 --arm after --run 1 --harness-ref "$(printf 'a%.0s' {1..40})"
check "a good prepare succeeds and prints the scratch path" rc_is 0 good
check "the scratch path is printed" said "$S"
check "scratch holds the base file" test -f "$S/src/lib.rs"
check "scratch holds nothing added after the base" test ! -e "$S/src/solution.rs" -a ! -e "$S/src/tests.rs"
check "scratch has exactly one commit, on the replay branch" test "$(sg rev-list --count --all)" = 1 -a "$(sg branch --show-current)" = replay/ET-1-before-1
check "scratch tree is clean" test -z "$(sg status --porcelain)"
check "scratch lacks the factory's own harness" test ! -e "$S/.claude/own.md" -a "$(cat "$S/CLAUDE.md")" != "root rules"
installed_is_ref_blob() { local f; for f in .claude/hooks/plan-gate.sh .claude/settings.json; do g show "$HREF:template/$f" | cmp -s - "$S/$f" || { echo "differs: $f"; return 1; }; done; }
check "installed files are the harness ref's blobs, not the working tree's" installed_is_ref_blob
check "the harness ref's marker is installed and the worktree-only one is not" bash -c 'grep -q at-harness-ref "$1/.claude/hooks/plan-gate.sh" && ! grep -q worktree-only "$1/.claude/hooks/plan-gate.sh"' _ "$S"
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

mkfactory; MSG="inside the factory"; before=$(snap)
export ARMATURE_EVAL_ROOT="$F/evalroot"
check "an eval root inside the factory is refused" rc_is 2 rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"
check "...with the reason" said "$MSG"
check "...and leaves nothing behind" test "$(snap)" = "$before"
export ARMATURE_EVAL_ROOT="$W"; MSG="factory repository is inside"
check "an eval root that contains the factory is refused" rc_is 2 rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"
check "...with the reason" said "$MSG"
check "...and leaves no scratch folder" test ! -e "$W/scratch"
export ARMATURE_EVAL_ROOT="$W/eval"
mkfactory; mkdir -p "$W/eval"; ln -s "$F/capabilities" "$W/eval/scratch"; before=$(snap); MSG="scratch"
check "a scratch folder that links into the factory is refused" rc_is 2 rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"
check "...with the reason" said "$MSG"
check "...and the factory is unchanged" test "$(snap)" = "$before"
rm -rf "$W/eval"
mkfactory; mkdir -p "$W/repo/sub"; git init -q "$W/repo"; export ARMATURE_EVAL_ROOT="$W/repo/sub/eval"
check "an eval root inside a git repository is refused" rc_is 2 rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"
check "...with the reason" said "inside a git repository"
check "...and creates no folder" test ! -e "$W/repo/sub/eval"
rm -rf "$W/repo"; export ARMATURE_EVAL_ROOT="$W/eval"

mkfactory; g config filter.x.clean cat
MSG="config has a filter"; check "a factory config with a filter driver is refused" refused rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"

mkfactory; echo 'template changed' >> "$F/template/CLAUDE.md"; g add -A; g commit -q -m "task touches template"
settle_task "$BASE" "$(sha)"; MSG="touches template/ or install.sh"
check "a task whose diff touches template/ is refused" refused rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"
mkfactory; echo 'echo mod' >> "$F/install.sh"; g add -A; g commit -q -m "task touches installer"
settle_task "$BASE" "$(sha)"
MSG="touches template/ or install.sh"; check "a task whose diff touches install.sh is refused" refused rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"

mkfactory; pre=$(sha); echo '{"task":1}' > "$F/.claude/settings.json"; g add -A; g commit -q -m "task touches only the root mirror"
settle_task "$pre" "$(sha)"; cp "$F/.claude/settings.json" "$F/template/.claude/settings.json"; g add -A; g commit -q -m "mirror copied to template"; mhref=$(sha)
MSG="touches template/ or install.sh"; check "a task that touches only a root harness mirror, copied to template/ later, is refused" refused rp --task ET-1 --arm after --run 1 --harness-ref "$mhref"
check "the README names every refused path" bash -c 'grep -qF -- "$1" "$2"' _ "${TASK_GUARD_PATHS[*]}" "$ROOT/capabilities/benchmark/replay/README.md"

mkfactory; printf '#!/usr/bin/env bash\necho boom-marker\nexit 3\n' > "$F/install.sh"; g add -A; g commit -q -m "bad installer"
check "a failing install is refused and shows the installer output" rc_is 2 rp --task ET-1 --arm after --run 1 --harness-ref "$(sha)"
check "...with the output" said "boom-marker"
check "...and leaves no scratch project" test -z "$(ls -A "$ARMATURE_EVAL_ROOT/scratch")"

mkfactory; mkdir -p "$W/victim/plan"; echo keep > "$W/victim/plan/plan.md"
rm -rf "$F/docs"; ln -s "$W/victim" "$F/docs"; g add -A; g commit -q -m "docs is a link"
settle_task "$(sha)" "$(sha)"; MSG="symbolic link"
check "a docs folder that is a link in the task base is refused" refused rp --task ET-1 --arm after --run 1 --harness-ref "$HREF"
check "...and the link target is untouched" test "$(cat "$W/victim/plan/plan.md")" = keep -a ! -e "$W/victim/plan/APPROVED"

check "git_config_unsafe treats a git error as unsafe" git_config_unsafe "$W/not-a-repo-$$"
check "git_config_unsafe passes a clean repo" bash -c 'source "$1"; ! git_config_unsafe "$2"' _ "$ROOT/capabilities/_lib/git-safe.sh" "$F"
check "gitx ignores GIT_DIR from the environment" bash -c 'source "$1"; GIT_DIR=/nonexistent gitx -C "$2" rev-parse HEAD >/dev/null' _ "$ROOT/capabilities/_lib/git-safe.sh" "$F"
mkdir -p "$W/dub/sub"; echo "gitdir: /nonexistent" > "$W/dub/.git"
check "a parent with a .git entry counts as a repository even if git refuses it" bash -c 'source "$1"; source <(sed -n "/^git_ancestor_repo()/,/^}/p" "$2"); git_ancestor_repo "$3/sub/new"' _ "$ROOT/capabilities/_lib/git-safe.sh" "$REPLAY" "$W/dub"
SEED0="${REPLAY_TEST_SEED:-$RANDOM}"; echo "REPLAY_TEST_SEED=$SEED0"
prop_no_later_objects() {
  local seed="$1" mirror n i f only_later o href newhead allowed later_objs base_objs sc="$ARMATURE_EVAL_ROOT/scratch/ET-1-after-1"
  RANDOM=$seed; mkfactory; g checkout -q -b prop "$HEAD40"
  n=$((RANDOM % 5 + 1))
  for i in $(seq 1 $n); do
    f="src/f$((RANDOM % 3))_$i.rs"; echo "payload $seed $i $RANDOM$RANDOM" > "$F/$f"
    [ $((RANDOM % 2)) = 0 ] || echo "edit $i $RANDOM$RANDOM" >> "$F/src/lib.rs"
    g add src; g commit -q -m "later $i"
  done
  mirror=$((RANDOM % 4 == 0))
  [ "$mirror" = 0 ] || { echo "mirror $seed" >> "$F/.claude/own.md"; g add .claude; g commit -q -m "task touches a root mirror"; }
  newhead=$(sha); settle_task "$BASE" "$newhead"
  echo "harness $seed $RANDOM$RANDOM" >> "$F/template/CLAUDE.md"; g add template; g commit -q -m "harness later"; href=$(sha)
  if [ "$mirror" = 1 ]; then
    rp --task ET-1 --arm after --run 1 --harness-ref "$href" >"$W/prop.out" 2>&1 && { echo "seed $seed: a task touching a root mirror was not refused"; return 1; }
    [ -z "$(ls -A "$ARMATURE_EVAL_ROOT/scratch" 2>/dev/null)" ] || { echo "seed $seed: refused task left scratch"; return 1; }
    return 0
  fi
  allowed=$(g ls-tree -r -t "$href" -- template install.sh | awk '{print $3}' | sort -u)
  later_objs=$(g rev-list --objects "$BASE..$href" | cut -d' ' -f1 | sort -u)
  base_objs=$(g rev-list --objects "$BASE" | cut -d' ' -f1 | sort -u)
  only_later=$(comm -23 <(printf '%s\n' "$later_objs") <(printf '%s\n' "$base_objs") | comm -23 - <(printf '%s\n' "$allowed"))
  rp --task ET-1 --arm after --run 1 --harness-ref "$href" >"$W/prop.out" 2>&1 || { echo "seed $seed: prepare failed: $(tail -3 "$W/prop.out")"; return 1; }
  for o in $only_later; do
    if git -C "$sc" cat-file -e "$o" 2>/dev/null; then echo "seed $seed: later object $o is in scratch: $(g rev-list --objects "$BASE..$href" | grep "$o")"; return 1; fi
  done
  ! git -C "$sc" cat-file -e "$newhead" 2>/dev/null && ! git -C "$sc" cat-file -e "$href" 2>/dev/null || { echo "seed $seed: a later commit is in scratch"; return 1; }
}
prop_all() { local k; for k in 0 1 2 3 4 5 6 7; do prop_no_later_objects $((SEED0 + k * 11)) || { echo "failing seed base: REPLAY_TEST_SEED=$SEED0"; return 1; }; done; }
check "property: no object reachable only from later commits, bar the harness ref's template and install.sh, is in scratch (8 seeds from $SEED0)" prop_all

echo "passed $pass, failed $fail"; [ "$fail" -eq 0 ]
