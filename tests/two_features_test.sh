#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILLS="$ROOT/template/.claude/skills"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
command -v jq >/dev/null || { echo "jq is required to run these tests"; exit 1; }
W=$(mktemp -d) || exit 1; trap 'drop_scratch "$W"' EXIT
own_git_env
P="$W/p"; H="$P/.claude/hooks"; R="$P"; G="$P"
eval "$(sed -n '/^gate() {/,/^allowed()/p' "$ROOT/tests/hooks_test.sh")"
eval "$(grep -E '^(stopcheck|blocked|allowed_stop|pcheck|pblocked|pallowed)\(\)' "$ROOT/tests/hooks_test.sh")"
check "the hook drivers of hooks_test.sh are loaded" test "$(type -t gate denied allowed stopcheck blocked allowed_stop pcheck pblocked pallowed | grep -c function)" = 9

eval "$(grep -E '^state\(\)' "$ROOT/tests/merge_main_test.sh")"
check "the state reader of merge_main_test.sh is loaded" test "$(type -t state)" = function

PLAIN_APPROVE=$(skill_cmd "$SKILLS/plan-approval/SKILL.md" "$LEGACY_AT")
SHARED_APPROVE=$(skill_cmd "$SKILLS/plan-approval/SKILL.md" "$ROOT_AT")
ITEM_APPROVE=$(skill_cmd "$SKILLS/plan-approval/SKILL.md" "$ITEM_AT")
PLAN_SKELETON=$(skill_cmd "$SKILLS/plan-approval/SKILL.md" "$PLAN_AT")
SECURITY_SKELETON=$(skill_cmd "$SKILLS/plan-approval/SKILL.md" "$SEC_AT")
ARCHIVE_ROOT=$(skill_cmd "$SKILLS/intent-interview/SKILL.md" "$ARCH_AT")
BACK_OUT=$(skill_cmd "$SKILLS/close-feature/SKILL.md" '--back-out')
MERGE_MAIN=${BACK_OUT% --back-out}
DROP_MARKER=$(skill_cmd "$SKILLS/close-feature/SKILL.md" 'git rm -f --ignore-unmatch -- docs/plan/APPROVED')
for name in PLAIN_APPROVE SHARED_APPROVE ITEM_APPROVE PLAN_SKELETON SECURITY_SKELETON ARCHIVE_ROOT BACK_OUT DROP_MARKER; do
  check "a skill documents one command for $name" test "$(grep -c . <<<"${!name}")" = 1
done

skill() { local cmd=${1//<id>/${2:-}}; (cd "$P" && eval "${cmd//<yyyymmdd>/20261225}"); }
g() { git -C "$P" "$@" >/dev/null 2>&1; }
commit() { g add -A; g commit -qm "$1"; }
close_commit() {
  g add -A -- docs/plan && g commit -qm "docs: close $1" -- docs/plan &&
    [ -z "$(git -C "$P" ls-files -- "docs/plan/items/$1")" ] && [ -z "$(git -C "$P" status --porcelain)" ]
}

code_open() { allowed "$P" "$P/src/app.rs"; }
code_shut() { denied "$P" "$P/src/app.rs"; }
stops_quiet() { allowed_stop && pallowed; }
review_blocks() { blocked && grep -qF -- "$1" <<<"$out"; }
progress_blocks() { pblocked && grep -qF -- "$1" <<<"$out"; }
close_says() {
  local id=$1 out rc want
  shift; want=$(printf '%s\n' "$@")
  out=$(CLAUDE_PROJECT_DIR="$P" bash "$P/.claude/skills/close-feature/close-check.sh" "$id" 2>&1); rc=$?
  [ "$out" = "$want" ] && [ "$rc" = "$([ "$want" = 'CLOSE CHECK: ok' ]; echo $?)" ] || { echo "rc=$rc $out"; return 1; }
}
unsigned() { echo "CLOSE: docs/plan/archive/$1/progress.md has no design accepted line: ask the owner about the shared design changes"; }
live() { echo "CLOSE: docs/plan/items/$1 still exists: move the whole folder to docs/plan/archive/$1"; }
close_refuses_live() {
  local out
  out=$(CLAUDE_PROJECT_DIR="$P" bash "$P/.claude/skills/close-feature/close-check.sh" "$1") && return 1
  grep -qxF -- "$(live "$1")" <<<"$out"
}

script_says() {
  local out rc
  out=$(skill "$2" 2>&1); rc=$?
  [ "$rc" = "$1" ] || { echo "rc=$rc $out"; return 1; }
}
marker_gone() { [ ! -e "$P/docs/plan/APPROVED" ] && [ -z "$(git -C "$P" ls-files -- docs/plan/APPROVED)" ]; }
marker_committed() { [ -f "$P/docs/plan/APPROVED" ] && g diff --quiet HEAD -- docs/plan/APPROVED; }
merges_open() {
  check "FEAT-d: the $1 script merge stops on conflicts" script_says 1 "$MERGE_MAIN"
  check "FEAT-d: the $1 merge open is of origin's main" test "$(git -C "$P" rev-parse -q --verify MERGE_HEAD)" = "$(git -C "$W/origin.git" rev-parse main)"
  check "FEAT-d: the $1 merge leaves no root marker on disk or in the index" marker_gone
  check "FEAT-d: after the $1 merge code is refused" code_shut
}
closed_answers() { code_shut && close_says FEAT-d 'CLOSE CHECK: ok'; }

first_project() {
  local plan="$P/docs/plan" f
  mkdir -p "$P/.claude" "$P/src" "$plan"
  cp -R "$ROOT/template/.claude/hooks" "$ROOT/template/.claude/skills" "$P/.claude/"
  cp "$ROOT/template/.gitignore" "$P/"
  echo 'fn main() {}' > "$P/src/app.rs"
  for f in intent architecture ux; do echo "# $f" > "$plan/$f.md"; done
  printf '# Security\n\n## STRIDE\n\n| Boundary | Threat |\n|---|---|\n' > "$plan/security.md"
  printf '%s\n%s\n\n## Planning gate checklist\n\n- [x] Plan approved: yes\n' "$PHEAD" "$(prow T1)" > "$plan/plan.md"
  printf '%s\n%s\n' "$GHEAD" "$(grow T1 done 0000000000000000000000000000000000000000)" > "$plan/progress.md"
  printf '%s\n' "$DHEAD" > "$plan/deferred.md"
  git init -q -b main "$P"; g config user.name t; g config user.email t@example.com
  skill "$PLAIN_APPROVE"; commit 'finished first project'
}

new_item() {
  local d="$P/docs/plan/items/$1"
  mkdir -p "$d"
  skill "$PLAN_SKELETON" "$1" && skill "$SECURITY_SKELETON" "$1" || return 1
  awk -v row="$(prow "$1-T1")" '{ print } /^## / { tasks = /^## Slices and tasks/ } tasks && /^\|-/ { print row }' "$d/plan.md" > "$W/plan" && cp "$W/plan" "$d/plan.md"
  echo "# $1 intent" > "$d/intent.md"
}
skeletons_are_new() {
  local d="$P/docs/plan/items/$1"
  grep -qx -- '- \[ \] Plan approved' "$d/plan.md" && absent -F '| T1 |' "$d/plan.md" && grep -qF '| Boundary | Threat |' "$d/security.md"
}

record() {
  local d="$P/docs/plan/items/$1"
  printf '%s\n%s\n' "$GHEAD" "$(grow "$1-T1" "$2" "$(git -C "$P" rev-parse HEAD)")" > "$d/progress.md"
  printf '%s\n' "$DHEAD" > "$d/deferred.md"
}

approve_and_build() {
  local id=$1
  check "$id: code is refused before its approval" code_shut
  check "$id: its own folder stays editable before approval" allowed "$P" "$P/docs/plan/items/$id/plan.md"
  skill "$ITEM_APPROVE" "$id"
  check "$id: the approval makes the branch pick it" test "$(cd "$P" && CLAUDE_PROJECT_DIR="$P" bash .claude/hooks/item-dir.sh)" = "item $id"
  check "$id: code is allowed after its approval" code_open
  record "$id" built
  check "$id: a built task blocks stopping" review_blocks "$id-T1"
  check "$id: a built row is well formed" pallowed
  record "$id" reviewed
  check "$id: a reviewed task lets Claude stop" stops_quiet
  record "$id" done
  check "$id: a done task lets Claude stop" stops_quiet
  sed -i 's/, sec: PASS//' "$P/docs/plan/items/$id/progress.md"
  check "$id: a done row without the security pass blocks stopping" progress_blocks "$id-T1 done needs PASS"
  record "$id" done
  echo "// $id" > "$P/src/$id.rs"
  commit "$id built"
  check "$id: the close check refuses a live item" close_refuses_live "$id"
}

record_yes() { local a="$P/docs/plan/archive/$1"; sign_design "$a/progress.md" && tree_of "$a" > "$W/$1.tree"; }

fold() {
  local f
  for f in intent architecture ux security; do echo "$1: folded into $f" >> "$P/docs/plan/$f.md"; done
}

close_feature() {
  local id=$1 d="$P/docs/plan/items/$1" a="$P/docs/plan/archive/$1"
  fold "$id"
  check "$id: folding the shared files leaves the open feature's code open" code_open
  check "$id: and for the close check" close_says "$id" "$(live "$id")" \
    "CLOSE: docs/plan/archive/$id is not a folder of its own"
  tree_of "$d" > "$W/$id.tree"
  mkdir -p "$P/docs/plan/archive" && g mv "$d" "$a"
  mkdir -p "$P/docs/plan/items" && { [ -n "$(git -C "$P" ls-files docs/plan/items)" ] || touch "$P/docs/plan/items/.gitkeep"; }
  check "$id: code is refused as soon as the folder is archived" code_shut
  check "$id: the close check names the missing design line" close_says "$id" "$(unsigned "$id")"
  check "$id: the move keeps the folder whole" archive_whole "$id"
  record_yes "$id"
  check "$id: the close check is ok once the yes is recorded, with no root marker yes" close_says "$id" 'CLOSE CHECK: ok'
  check "$id: code stays refused on the closed branch" code_shut
  check "$id: the closed branch can still edit docs/plan" allowed "$P" "$P/docs/plan/intent.md"
  check "$id: the stop hooks are quiet after close" stops_quiet
  check "$id: the close commit takes the live folder out of git" close_commit "$id"
}

merge_to_main() { g switch main && g merge --no-ff -m "merge $1" "$1" && g branch -d "$1"; }
archive_whole() { [ "$(tree_of "$P/docs/plan/archive/$1")" = "$(cat "$W/$1.tree")" ]; }

first_project
check "a finished single-plan project allows code" code_open

g switch -c claude/work
check "the first-feature start finds an approved root plan" test "$(sed -n 2p "$P/docs/plan/APPROVED")" = "$(git -C "$P" hash-object docs/plan/plan.md)"
skill "$ARCHIVE_ROOT"
check "the start archives the root plan and record" test -f "$P/docs/plan/archive/root-20261225/plan.md" -a -f "$P/docs/plan/archive/root-20261225/progress.md" -a ! -e "$P/docs/plan/plan.md"
check "both skeletons are written for feature one" new_item FEAT-a
check "feature one's skeletons hold no old rows or ticks" skeletons_are_new FEAT-a
check "in item mode code is refused before the new root marker" code_shut
skill "$SHARED_APPROVE"
check "the new root marker alone opens no code" code_shut
commit 'first start'
approve_and_build FEAT-a

g switch -c claude/other
check "FEAT-a: its approval opens no other branch" code_shut
g switch claude/work
check "FEAT-a: its own branch is open again" code_open
close_feature FEAT-a

check "feature one merges to main" merge_to_main claude/work
check "main opens no code after the merge" code_shut
C="$W/clone"
git clone -q "$P" "$C" && git -C "$C" switch -q -c claude/work
check "a fresh clone keeps items/ with no item left" test -f "$C/docs/plan/items/.gitkeep"
check "a fresh clone on the merged branch name opens no code" denied "$C" "$C/src/app.rs"
rm -rf "$C/docs/plan/items"
check "without items/ a missing root plan.md opens no code" denied "$C" "$C/src/app.rs"
g switch -c item/FEAT-a
check "a branch named for the closed feature opens no code" code_shut
g switch main
g switch -c claude/work
check "the merged branch name, used again, opens no code" code_shut

for f in intent architecture ux security; do
  check "feature two starts from feature one's folded $f.md" grep -qx "FEAT-a: folded into $f" "$P/docs/plan/$f.md"
done
check "both skeletons are written for feature two" new_item FEAT-b
check "feature two's skeletons hold no old rows or ticks" skeletons_are_new FEAT-b
cp "$P/docs/plan/archive/FEAT-a/APPROVED" "$P/docs/plan/items/FEAT-b/APPROVED"
check "feature one's old marker does not open feature two" code_shut
rm "$P/docs/plan/items/FEAT-b/APPROVED"
approve_and_build FEAT-b
close_feature FEAT-b
check "feature two merges to main" merge_to_main claude/work
for id in FEAT-a FEAT-b; do
  check "$id's archive is whole after both features" archive_whole "$id"
  check "$id still passes the close check on main" close_says "$id" 'CLOSE CHECK: ok'
done

open_feature() { g switch -c "$1" main; new_item "$2"; approve_and_build "$2"; close_feature "$2"; }
open_feature item/FEAT-c FEAT-c
open_feature claude/d FEAT-d
check "the first of two open features merges" merge_to_main item/FEAT-c
g switch claude/d
SHARED=(docs/plan/{intent,architecture,ux,security}.md)
check "FEAT-d: the tree is clean before it merges main" test -z "$(git -C "$P" status --porcelain)"
check "the second one's merge of main conflicts" eval '! g merge main'
check "FEAT-d: that merge is aborted" g merge --abort
git init -q --bare "$W/origin.git" && g remote add origin "$W/origin.git"
check "a local origin holds main" g push -q origin main
check "FEAT-d: before the script's merge the gate is shut and the close check ok" closed_answers
before=$(state)
merges_open first
check "FEAT-d: backing out succeeds" script_says 0 "$BACK_OUT"
check "FEAT-d: backing out restores the branch, index and files" test "$(state)" = "$before"
check "FEAT-d: the root marker is back as committed" marker_committed
check "FEAT-d: the gate and close check answer as before the merge" closed_answers
merges_open second
(cd "$P" && sed -i '/^<<<<<<< /d; /^=======$/d; /^>>>>>>> /d' "${SHARED[@]}")
check "FEAT-d: the skill's step 2 command passes after the script removed the marker" skill "$DROP_MARKER"
RECORD="$P/docs/plan/archive/FEAT-d/progress.md"
unsign_design "$RECORD"
g add -- "${SHARED[@]}" "$RECORD"
check "FEAT-d: the merge is committed without a path or a root marker" g commit -qm 'merge main'
check "after the merge commit code is refused" code_shut
check "FEAT-d: after a conflict in the design files the close check wants a new yes" close_says FEAT-d "$(unsigned FEAT-d)"

g switch -c item/probe
new_item probe
skill "$ITEM_APPROVE" probe
check "with no root marker an approved item opens code" code_open
skill "$SHARED_APPROVE"
check "and writing the root marker changes nothing" code_open
rm -rf "$P/docs/plan/items/probe" "$P/docs/plan/APPROVED"
g switch claude/d

(cd "$P" && sed -i '/^FEAT-d:/d' "${SHARED[@]}")
fold FEAT-d
check "FEAT-d: folding again still needs the new yes" close_says FEAT-d "$(unsigned FEAT-d)"
record_yes FEAT-d
check "FEAT-d: the close check is ok after the new yes, with no root marker" close_says FEAT-d 'CLOSE CHECK: ok'
check "FEAT-d: the second close commit leaves no live folder in git" close_commit FEAT-d
for id in FEAT-c FEAT-d; do
  check "$id's archive is there after the second close" archive_whole "$id"
  for f in "${SHARED[@]}"; do
    check "$id's text is in ${f##*/} after the second close" grep -qx "$id: folded into $(basename "$f" .md)" "$P/$f"
  done
done
check "the second one merges" merge_to_main claude/d
for id in FEAT-a FEAT-b FEAT-c FEAT-d; do
  check "$id passes the close check on the final main" close_says "$id" 'CLOSE CHECK: ok'
  check "$id's archive is whole on the final main" archive_whole "$id"
done
check "main still opens no code" code_shut

echo "two features: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
