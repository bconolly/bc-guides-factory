#!/usr/bin/env bash
set -u
export LC_ALL=C
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1
W=$(mktemp -d) || exit 1; trap 'drop_scratch "$W"' EXIT
cd "$W" || exit 1
unset $(git rev-parse --local-env-vars) GIT_TEMPLATE_DIR
printf '[maintenance]\n\tauto = false\n[gc]\n\tauto = 0\n' > "$W/gitconfig"
export GIT_CONFIG_GLOBAL="$W/gitconfig" GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
P="$W/p"; MM=.claude/skills/close-feature/merge-main.sh

g() { git -C "$P" "$@" >/dev/null 2>&1; }
commit() { g add -A && g commit -qm x --allow-empty; }
mark() { mkdir -p "$P/docs/plan/$1" && printf 'ok\nhash\nid\n%s\n' "${2-}" > "$P/docs/plan/$1/APPROVED"; }
on() { g checkout -qb "$1"; }

put() { mkdir -p "$(dirname "$P/$1")" && printf '%s\n' "${2-$1}" > "$P/$1"; }
T="$W/t"; TPL="$W/tpl"; GATE=.claude/hooks/plan-gate.sh
cl_install "$W/base" && mkdir -p "$W/base/${MM%/*}" && cp "$ROOT/template/$MM" "$W/base/$MM" && cp "$ROOT/template/$GATE" "$W/base/$GATE" || exit 1
git init -q --template= "$W/base" && git -C "$W/base" symbolic-ref HEAD refs/heads/main || exit 1
P="$W/base"; mark items/F1 item/F1; put docs/plan/APPROVED base; put file; put dir/x; commit
BASE_ID=$(git -C "$P" rev-parse HEAD)
git clone -q --bare --template= "$W/base" "$TPL/origin.git" && git clone -q --template= "$TPL/origin.git" "$TPL/up" &&
  git clone -q --template= "$TPL/origin.git" "$TPL/p" && git -C "$TPL/p" remote set-url origin ../origin.git && git -C "$TPL/up" remote set-url origin ../origin.git &&
  git -C "$TPL/p" checkout -qb item/F1 || exit 1
P="$T/p"
fresh() { drop_scratch "$T"; cp -R "$TPL" "$T"; }

run() { OUT=$(cd "$P/${AT-.}" && bash "${AT:+../}$MM" "$@" 2>&1); RC=$?; }
ends() {
  local rc=$1 want=$2 before; shift 2
  before=$(tree_of "$P"); run "$@"
  [ "$RC" = "$rc" ] && [ "$OUT" = "$want" ] || { echo "rc=$RC $OUT"; return 1; }
  [ "$(tree_of "$P")" = "$before" ] || { echo 'the project changed'; return 1; }
}
says_no() { ends 2 "REFUSED: $@"; }
found() { ends 3 "MERGE: this branch already holds main ${MAIN_ID:-$BASE_ID}" "$@"; }
case_() { local name=$1; fresh; eval "$2"; shift 2; check "$name" "$@"; }

ARG='the only argument this script takes is --back-out'
LOAD='cannot load hooks/item-dir.sh'
REPO='this folder is not in a git repository'
NO_BRANCH='no branch is checked out, or git cannot read it'
MAIN='this branch is main or master. Run it on the item'"'"'s own branch'
LINKS='the link check of docs/plan did not pass. Run it from the project root, and allow no link under docs/plan'
ITEM_LINK='a link is in the way of this branch'"'"'s item under docs/plan/items'
TWO_LIVE='more than one live item names this branch'
TOP='git reads another folder than this project. Check the core.worktree setting'
READ_OPEN='git cannot tell whether a merge or a pick is open'
NO_ITEM='this branch has no single item, live or archived'
LEGACY='there is no docs/plan/items folder, so this branch has no item'
OPEN='a merge, rebase, cherry-pick, revert or patch is already open. Finish or abort it first'
DIRTY='there are uncommitted or untracked files. Commit or move them first'
OPTIONS='this branch has a mergeOptions setting, which can change how the merge is done. Remove it first'
READ_STATUS='git cannot tell whether there are uncommitted files'
READ_CONFIG='git cannot read its settings'

no_maintenance() { GIT_TRACE="$W/commit.trace" commit && grep -q commit "$W/commit.trace" && ! grep -q 'maintenance run' "$W/commit.trace"; }
case_ "the suite's commits start no background maintenance, which would change .git mid-check" : no_maintenance
case_ "a path without its prefix cannot reach this repository" : eval '[ "$PWD" -ef "$W" ]'
case_ "a live item's branch passes every check" : found
case_ "a branch named in a live item's marker passes" 'mark items/F1 claude/two-b; commit; on claude/two-b' found
archive() { mkdir -p "$P/docs/plan/archive" && mv "$P/docs/plan/items/F1" "$P/docs/plan/archive/F1" && commit; }
case_ "an archived item's branch passes" archive found
case_ "an archived item on a named branch passes" 'mark items/F1 claude/two-b; on claude/two-b; archive' found

case_ "an unknown argument is refused" : says_no "$ARG" --force
case_ "an empty argument is refused" : says_no "$ARG" ''
case_ "a second argument is refused" : says_no "$ARG" --back-out x
NOT_ROOT='the project-root check did not pass. Run it from the project root, on a named branch, with git'"'"'s settings free of conflicts. If .claude/hooks/item-dir.sh or .claude/skills/plan-approval/check-links.sh is in conflict or missing, run git checkout HEAD -- on it first'
NO_MERGE='no merge is open'
case_ "backing out with no merge open is refused" : says_no "$NO_MERGE" --back-out
case_ "a run from below the project root is refused" : eval 'AT=docs says_no "$LINKS"'
case_ "backing out from below the project root is refused" : eval 'AT=docs says_no "$NOT_ROOT" --back-out'
case_ "a missing item-dir.sh is refused" 'rm "$P/.claude/hooks/item-dir.sh"' says_no "$LOAD"
case_ "an item-dir.sh without the functions is refused, whatever the caller exports" \
  ': > "$P/.claude/hooks/item-dir.sh"; commit' eval \
  '( item_resolve() { :; }; item_named() { :; }; export -f item_resolve item_named; says_no "$LOAD" )'

case_ "a folder with no repository is refused" 'rm -rf "$P/.git"' says_no "$REPO"
case_ "a detached HEAD is refused" 'g checkout -q --detach' says_no "$NO_BRANCH"
case_ "main is refused" 'g checkout -q main' says_no "$MAIN"
case_ "master is refused" 'on master' says_no "$MAIN"
case_ "a linked root plan file is refused" 'ln -s nowhere "$P/docs/plan/plan.md"; commit' says_no "$LINKS"
case_ "a link in the archive is refused and not named" 'archive; ln -s /etc "$P/docs/plan/archive/F1/secret-name"; commit' says_no "$LINKS"
case_ "a missing link check is refused" 'rm "$P/$CLR"; commit' says_no "$LINKS"

old_helper() { sed -i 's/; item_named_count=0//; /item_named_count=\$count/d' "$P/.claude/hooks/item-dir.sh" && commit; }
case_ "an item-dir.sh that reports no count is refused" old_helper says_no "$LOAD"
case_ "a caller's count does not stand in for the helper's" \
  'on claude/x; mark items/A claude/x; mark items/B claude/x; mark archive/C claude/x; old_helper' \
  eval 'item_named_count=0 says_no "$LOAD"'
case_ "a branch with no item is refused" 'on claude/nothing' says_no "$NO_ITEM"
case_ "two archived items for one branch are refused" \
  'on claude/again; mark archive/A claude/again; mark archive/B claude/again; commit' says_no "$NO_ITEM"
linked() { mv "$P/$1" "$P/real" && ln -s "$2real" "$P/$1" && commit; }
case_ "a linked live item folder is refused" 'linked docs/plan/items/F1 ../../../' says_no "$ITEM_LINK"
case_ "a linked live item folder is refused beside an archived match" \
  'mark archive/F1 item/F1; linked docs/plan/items/F1 ../../../' says_no "$ITEM_LINK"
case_ "a linked items folder is refused beside an archived match" \
  'mark archive/F1 item/F1; linked docs/plan/items ../../' says_no "$ITEM_LINK"
case_ "a linked live item naming the branch is refused beside an archived match" \
  'on claude/x; mark items/A claude/x; mark archive/C claude/x; linked docs/plan/items/A ../../../' says_no "$ITEM_LINK"
case_ "two live items are refused beside an archived match" \
  'on claude/x; mark items/A claude/x; mark items/B claude/x; mark archive/C claude/x; commit' says_no "$TWO_LIVE"
case_ "one live and one archived match pass as the live item" \
  'on claude/x; mark items/A claude/x; mark archive/C claude/x; commit' found
resets_count() (
  cd "$P" && . .claude/hooks/item-dir.sh || exit 1
  item_branch=claude/x; item_named docs/plan/items; [ "${item_named_count-}" = 2 ] || exit 1
  item_branch=''; item_named docs/plan/items; [ "$item_named_count" = 0 ] || exit 1
  g checkout -q item/F1; item_named_count=5; item_resolve .; [ "$item_named_count" = 0 ]
)
case_ "the live match count is reported and never stale" 'mark items/A claude/x; mark items/B claude/x; commit' resets_count
case_ "a project with no items folder is refused" 'rm -rf "$P/docs/plan/items"; commit' says_no "$LEGACY"

for state in MERGE_HEAD rebase-merge/ rebase-apply/ CHERRY_PICK_HEAD REVERT_HEAD sequencer/; do
  case_ "an open ${state%/} is refused" 'f="$P/.git/$state"; case $f in */) mkdir "$f" ;; *) git -C "$P" rev-parse HEAD > "$f" ;; esac' says_no "$OPEN"
done

case_ "an untracked file is refused, though the settings hide it" ': > "$P/new"; g config status.showUntrackedFiles no' says_no "$DIRTY"
case_ "a changed file is refused" 'echo x >> "$P/docs/plan/items/F1/APPROVED"' says_no "$DIRTY"
case_ "a staged file is refused" ': > "$P/new"; g add new' says_no "$DIRTY"
case_ "the progress hook's own files are left out" ': > "$P/docs/plan/.progress-seen"; : > "$P/docs/plan/.progress-seen-F1"' found
case_ "a folder under that name is not left out" 'mkdir "$P/docs/plan/.progress-seen-x"; : > "$P/docs/plan/.progress-seen-x/a"' says_no "$DIRTY"
case_ "mergeOptions on this branch is refused" 'g config branch.item/F1.mergeOptions "-s ours"' says_no "$OPTIONS"
case_ "mergeOptions on another branch does not matter" 'g config branch.main.mergeOptions "-s ours"' found

for var in LITERAL GLOB NOGLOB ICASE; do
  case_ "a dirty tree is refused with GIT_${var}_PATHSPECS set" ': > "$P/docs/plan/.Progress-seen"' \
    eval "GIT_${var}_PATHSPECS=1 says_no \"\$DIRTY\""
done
case_ "a core.worktree that points elsewhere is refused" \
  'cp -R "$P" "$W/copy"; g config core.worktree "$W/copy"; : > "$P/new"' says_no "$TOP"
in_subfolder() {
  local top="$W/mono" P
  drop_scratch "$top"; drop_scratch "$W/mono.git"; mkdir "$top" && cp -R "$W/base" "$top/sub" && rm -rf "$top/sub/.git" || return 1
  P="$top"; git init -q --template= "$top" && g symbolic-ref HEAD refs/heads/main && commit &&
    git clone -q --bare "$top" "$W/mono.git" && g remote add origin "$W/mono.git" && on item/F1 || return 1
  local MAIN_ID; MAIN_ID=$(git -C "$top" rev-parse main); P="$top/sub"; found && ${1-:}
}
check "a project in a subfolder of a repository passes" in_subfolder
case_ "git location variables are cleared" 'git init -q "$W/other"' eval \
  'GIT_DIR="$W/other/.git" GIT_WORK_TREE="$W/other" GIT_INDEX_FILE="$W/other/index" found'
case_ "GIT_CONFIG cannot hide mergeOptions" 'g config branch.item/F1.mergeOptions "-s ours"' eval 'GIT_CONFIG=/dev/null says_no "$OPTIONS"'
case_ "settings passed in the environment still count" : eval \
  'GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=branch.item/F1.mergeOptions GIT_CONFIG_VALUE_0=--squash says_no "$OPTIONS"'
case_ "a fsmonitor command of the project does not run" \
  'printf "#!/bin/sh\ntouch \"%s\"\n" "$W/ran" > "$W/monitor"; chmod +x "$W/monitor"; g config core.fsmonitor "$W/monitor"' \
  eval 'found && [ ! -e "$W/ran" ]'

mkdir "$W/bin" && REAL=$(command -v git) || exit 1
printf '#!/bin/sh\ncase " $* " in *" $BROKEN "*) [ -z "$LATE" ] || "%s" "$@"; echo "raw git text" >&2; exit "${CODE:-134}" ;; esac\nexec "%s" "$@"\n' "$REAL" "$REAL" > "$W/bin/git"
chmod +x "$W/bin/git"
broken() { BROKEN=$1 PATH="$W/bin:$PATH" says_no "$2"; }
case_ "git failing to list its variables is refused" : broken --local-env-vars 'git cannot be run'
case_ "git failing to read the branch is refused" : broken symbolic-ref "$NO_BRANCH"
case_ "git failing to read the files is refused" : broken status "$READ_STATUS"
case_ "git failing to look for a pick is refused" : broken CHERRY_PICK_HEAD "$READ_OPEN"
for state in CHERRY_PICK_HEAD REVERT_HEAD; do
  case_ "a $state that git holds in no file is refused" : eval "CODE=0 broken $state \"\$OPEN\""
done
case_ "git failing to read its settings is refused" : broken config "$READ_CONFIG"

names() {
  local f line n=0
  for f in docs/plan/"$1"/*/APPROVED; do
    [ -f "$f" ] && line=$(sed -n 4p "$f") && [ "${line%$'\r'}" = "$2" ] && n=$((n+1))
  done
  echo "$n"
}
why_not() (
  cd "$P" && branch=$(git branch --show-current) || exit 2
  [ -d docs/plan/items ] || { echo "$LEGACY"; exit; }
  [[ $branch != item/* ]] || [ ! -d "docs/plan/items/${branch#item/}" ] || exit 0
  live=0 done_=0
  if [[ $branch != *[![:graph:]]* ]]; then live=$(names items "$branch"); done_=$(names archive "$branch"); fi
  [[ $branch != item/* ]] || live=0
  if [ "$live" -ge 2 ]; then echo "$TWO_LIVE"; elif [ "$live" = 0 ] && [ "$done_" != 1 ]; then echo "$NO_ITEM"; fi
)
gen_case() {
  local branch dir
  pick item/F1 item/G2 claude/x claude/y 'claude/a$(touch${IFS}pwned)' 'claude/é'; branch=$PICK
  g checkout -qf main && g clean -qfdx && g checkout -qB "$branch" main || return 1
  rm -rf "$P/docs/plan/items"
  [ $((RANDOM % 8)) = 0 ] || mkdir -p "$P/docs/plan/items"
  for dir in items/F1 items/G2 items/H3 archive/F1 archive/G2 archive/H3; do
    [ $((RANDOM % 3)) = 0 ] || continue
    [ -d "$P/docs/plan/items" ] || [[ $dir != items/* ]] || continue
    pick "$branch" "$branch" "$branch"$'\r' claude/other ''; mark "$dir" "$PICK"
  done
  if [ -d "$P/docs/plan/items" ] && [ $((RANDOM % 4)) = 0 ]; then mark items/F1 "$branch"; mark items/G2 "$branch"; fi
  commit
  [ $((RANDOM % 4)) != 0 ] || : > "$P/stray"
}
prop_item() {
  local c why yes=0 no=0 two=0 dirty=0
  fresh
  for ((c = 1; c <= 160; c++)); do
    gen_case && why=$(why_not) || { echo "case $c: cannot build it"; return 1; }
    if [ -n "$why" ]; then no=$((no+1)); [ "$why" != "$TWO_LIVE" ] || two=$((two+1)); says_no "$why" >/dev/null
    elif [ -e "$P/stray" ]; then dirty=$((dirty+1)); says_no "$DIRTY" >/dev/null
    else yes=$((yes+1)); found >/dev/null
    fi || { echo "case $c on $(git -C "$P" branch --show-current): wanted '$why', rc=$RC $OUT"; (cd "$P" && grep -r . docs/plan | cat -v); return 1; }
  done
  echo "item property: $yes found, $no refused for the item ($two for two live), $dirty found but not clean"
  [ "$yes" -ge 15 ] && [ "$no" -ge 15 ] && [ "$two" -ge 3 ] && [ "$dirty" -ge 4 ]
}
seed_rng 20261226
check "property: an item is found exactly when one is live or archived, and nothing changes (160 cases)" prop_item

g_up() { git -C "$T/up" "$@" >/dev/null 2>&1; }
in_up() { local P="$T/up"; eval "$1"; }
upstream() { in_up "$1" && g_up add -A -f && g_up commit -qm "secret subject" && g_up push -qf origin HEAD:refs/heads/main; MAIN_ID=$(git -C "$T/up" rev-parse HEAD); }
state() { git -C "$P" symbolic-ref HEAD && git -C "$P" rev-parse HEAD && git -C "$P" ls-files -s && tree_of "$P" | grep -v '\./\.git'; }
kept() {
  local rc=$1 want=$2 before; before=$(state); run
  [ "$RC" = "$rc" ] && [ "$OUT" = "$want" ] || { echo "rc=$RC $OUT"; return 1; }
  [ "$(state)" = "$before" ] && [ ! -e "$P/.git/MERGE_HEAD" ] || { echo 'the project changed'; return 1; }
}
refuses() { kept 2 "REFUSED: $1"; }
TERMINAL="OWNER TERMINAL: this step needs the owner's own terminal"
local_only() { kept 2 "REFUSED: $1"$'\n'"$TERMINAL"; }
DROPPED='MERGE: docs/plan/APPROVED is removed. Code edits still need a live item and its own approval'
marker_gone() { [ ! -e "$P/docs/plan/APPROVED" ] && [ ! -L "$P/docs/plan/APPROVED" ] && [ -z "$(git -C "$P" ls-files -- docs/plan/APPROVED)" ]; }
opens() {
  local conflicts=${1:-0} extra=${2-} head; head=$(git -C "$P" rev-parse HEAD); run
  [ "$RC" = $((conflicts > 0)) ] && [ "$OUT" = "MERGE: main $MAIN_ID is open in this branch, not committed. Conflicts: $conflicts
MERGE: this branch was at $head before it
$DROPPED${extra:+$'\n'$extra}" ] || { echo "rc=$RC $OUT"; return 1; }
  [ "$(cat "$P/.git/MERGE_HEAD")" = "$MAIN_ID" ] && [ "$(git -C "$P" rev-parse HEAD)" = "$head" ] && marker_gone
}
half() { run; [ "$RC" = 4 ] && [ "$OUT" = "FAILED: git did not finish the merge. $1. docs/plan/APPROVED $2" ] || { echo "rc=$RC $OUT"; return 1; }; }
t2() { local name=$1; fresh; MAIN_ID=$BASE_ID; eval "$2"; shift 2; check "$name" "$@"; }
moved='upstream "put new-on-main"; put mine; commit'

NO_FETCH='main could not be fetched'
PARTIAL='the history is still partial, so main cannot be merged safely'
UNRELATED='this branch and main share no history'
IGNORED='main adds a file where an ignored file is here. Git would overwrite it. Move it first'
LOCKED='a file or folder that main changes cannot be written'
TRIAL='git cannot work out what main changes'

eval "$(grep -E '^(shared_hash|item_marker|root_marker)\(\) ' "$ROOT/tests/hooks_test.sh")"
approve() {
  local f; for f in intent architecture security items/F1/plan; do put "docs/plan/$f.md"; done
  root_marker "$P" && item_marker "$(git -C "$P" hash-object --no-filters docs/plan/items/F1/plan.md)" F1 > "$P/docs/plan/items/F1/APPROVED" &&
    echo item/F1 >> "$P/docs/plan/items/F1/APPROVED" && commit
}
code_edit() { printf '{"tool_input":{"file_path":"%s"}}' "$P/src.rs" | CLAUDE_PROJECT_DIR="$P" bash "$P/$GATE"; }
code_stays_open() { [ -z "$(code_edit)" ] && opens && [ -z "$(code_edit)" ]; }
t2 "main is left open, not committed, and the plan gate still allows the live item's code edit" 'approve; upstream "put new-on-main"' code_stays_open
closed_stays_shut() { opens && grep -q '"deny"' <<<"$(code_edit)"; }
t2 "after main is brought in, a closed feature's branch still refuses a code edit" \
  'approve; mkdir -p "$P/docs/plan/archive"; g mv docs/plan/items/F1 docs/plan/archive/F1; put docs/plan/items/.gitkeep; commit; upstream "put new-on-main"' closed_stays_shut
merged_as_designed() {
  opens && [ -f "$P/new-on-main" ] && [ -f "$P/mine" ] &&
    [ "$(head -1 "$P/.git/MERGE_MSG")" = "Merge origin/main $MAIN_ID into item/F1" ] && ! grep -q 'secret subject' "$P/.git/MERGE_MSG"
}
t2 "the merge message names main's commit and the branch, and nothing from main" "$moved; g config merge.log true" merged_as_designed
t2 "a conflict exits 1 and is counted" 'upstream "put file theirs"; put file ours; commit' opens 1
t2 "a conflict in APPROVED alone counts as none" 'upstream "put docs/plan/APPROVED theirs"; put docs/plan/APPROVED ours; commit' opens 0
t2 "an APPROVED that neither side has is fine" 'upstream "g rm -q docs/plan/APPROVED"; g rm -q docs/plan/APPROVED; commit' opens 0
t2 "a branch that holds main keeps APPROVED" : found
subfolder_merge() {
  local out rc
  g checkout -q main && put new-on-main && put local.env theirs && g add -f new-on-main local.env && g commit -qm m &&
    g push -q origin main && g checkout -q item/F1 && mkdir -p "$W/mono/.git/info" && echo local.env >> "$W/mono/.git/info/exclude" || return 1
  put local.env mine; run
  [ "$RC" = 2 ] && [ "$OUT" = "REFUSED: $IGNORED" ] || { echo "rc=$RC $OUT"; return 1; }
  mv "$P/local.env" "$W/mono.env"; run
  [ "$RC" = 0 ] && [ -f "$P/new-on-main" ] && [ -f "$W/mono/.git/MERGE_HEAD" ] && marker_gone || { echo "rc=$RC $OUT"; return 1; }
}
check "a project in a subfolder of a repository is merged, and its ignored files are found" in_subfolder subfolder_merge
subfolder_conflict() {
  g checkout -q main && put ../root.txt theirs && g -C "$W/mono" add root.txt && g commit -qm m && g push -q origin main &&
    g checkout -q item/F1 && put ../root.txt ours && g -C "$W/mono" add root.txt && g commit -qm n && g config diff.relative true || return 1
  run; [ "$RC" = 1 ] && [[ $OUT == *'Conflicts: 1'* ]] || { echo "rc=$RC $OUT"; return 1; }
}
check "a conflict outside a project's subfolder is counted, whatever diff.relative says" in_subfolder subfolder_conflict
tagged() {
  g_up checkout -qb side && (P="$T/up"; put evil) && g_up add -A && g_up commit -qm e && g_up tag origin/main &&
    g_up push -q origin refs/tags/origin/main && g fetch -q origin refs/tags/origin/main:refs/tags/origin/main && g_up checkout -q main
}
t2 "a pushed tag called origin/main is not main" "tagged; $moved" eval 'opens && [ ! -e "$P/evil" ]'
t2 "an unreachable origin never falls back to the old copy, and its address is not printed" \
  "$moved"'; g fetch -q; g remote set-url origin https://user:s3cret@127.0.0.1:1/x.git' local_only "$NO_FETCH"
no_main='git -C "$T/origin.git" update-ref -d refs/heads/main'
t2 "an origin with no main is refused" "put mine; commit; $no_main" local_only "$NO_FETCH"

copy() { rm -rf "${P:?}" && git clone -q --template= "$@" "file://$T/origin.git" "$P" 2>/dev/null && g checkout -qb item/F1 && put mine && commit; }
deeper='upstream "put one"; upstream "put two"'
for kind in '--depth=1' '--depth=1 --no-single-branch' '--single-branch'; do
  t2 "a clone made with $kind gets main and its whole history" "$deeper; copy $kind; upstream 'put three'" \
    eval 'opens && [ "$(git -C "$P" rev-parse --is-shallow-repository)" = false ]'
done
t2 "a shallow clone of an origin with no main is refused" \
  "$deeper; copy --depth=1 --no-single-branch"'; git -C "$T/origin.git" branch -q other main; '"$no_main" local_only "$NO_FETCH"
shallow_origin() {
  git clone -q --bare --template= --depth=1 "file://$T/origin.git" "$T/short.git" && rm -rf "${T:?}/origin.git" &&
    mv "$T/short.git" "$T/origin.git" && copy --depth=1
}
t2 "a history that stays partial is refused" "$deeper; shallow_origin" local_only "$PARTIAL"
t2 "a branch that shares no history with main is refused" 'g_up checkout -q --orphan lone; upstream "put lone"' refuses "$UNRELATED"

ignore() { mkdir -p "$P/.git/info"; local f; for f; do echo "$f" >> "$P/.git/info/exclude"; done; }
t2 "an ignored file that main adds is refused" 'upstream "put local.env"; ignore local.env; put local.env mine' refuses "$IGNORED"
t2 "an ignored file where main adds a folder is refused" 'upstream "put cfg/a"; ignore cfg; put cfg mine' refuses "$IGNORED"
t2 "an ignored folder where main adds a file is refused" 'upstream "put cfg"; ignore cfg/; put cfg/a mine' refuses "$IGNORED"
swap='upstream "rm -r \"\${P:?}/dir\"; put dir now-a-file"'
t2 "a tracked folder that main turns into a file, holding an ignored file, is refused" "$swap; ignore dir/log; put dir/log" refuses "$IGNORED"
t2 "a tracked folder that main turns into a file is merged" "$swap" opens
t2 "a folder renamed here is followed to the ignored file main's addition would overwrite" \
  'upstream "put dir/added"; g mv dir moved; commit; ignore moved/added; put moved/added mine' refuses "$IGNORED"
odd=$'od\nd'
t2 "a path holding a newline is checked whole" 'upstream "put \"\$odd\""; ignore "od*" d; put "$odd" mine' refuses "$IGNORED"
hostile='claude/a$(touch${IFS}pwned)'
hostile_files() { put '$(touch pwned)' && put $'x\nMERGE: y'; }
t2 "hostile branch and file names stay text" \
  'on "$hostile"; mark items/F1 "$hostile"; commit; upstream hostile_files' \
  eval 'opens && [ ! -e "$P/pwned" ] && [ "$(head -1 "$P/.git/MERGE_MSG")" = "Merge origin/main $MAIN_ID into $hostile" ]'

locked() {
  local before rc
  chmod a-w "$P/$1" && before=$(state) && hand_over "$T" || return 1
  OUT=$(cd "$P" && GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0='*' ${UNPRIV[@]+"${UNPRIV[@]}"} bash "$MM" 2>&1); rc=$?
  take_back "$T"; chmod u+w "$P/$1"
  [ "$rc" = 2 ] && [ "$OUT" = "REFUSED: $LOCKED"$'\n'"$TERMINAL" ] && [ "$(state)" = "$before" ] || { echo "rc=$rc $OUT"; return 1; }
}
if permissions_bind "$W"; then
  t2 "a changed file that cannot be written is refused" 'upstream "put file theirs"' locked file
  t2 "a folder that main adds to and cannot be written is refused" 'upstream "put dir/more"' locked dir
  t2 "a marker folder that cannot be written is refused" 'upstream "put other"' locked docs/plan
else
  echo "skip: permissions do not bind here, so the unwritable cases did not run"
fi

hooks_on() {
  local h; for h in pre-merge-commit post-merge post-checkout reference-transaction post-index-change; do
    mkdir -p "$P/.git/hooks" && printf '#!/bin/sh\ntouch "%s"\n' "$T/hook-ran" > "$P/.git/hooks/$h" && chmod +x "$P/.git/hooks/$h"
  done
}
t2 "no git hook of the project runs" "$moved; hooks_on" eval 'opens && [ ! -e "$T/hook-ran" ]'
t2 "pull.twohead cannot drop main's change" "$moved; g config pull.twohead ours" eval 'opens && [ -f "$P/new-on-main" ]'
remembered() {
  g config rerere.enabled true; g config rerere.autoUpdate true; g fetch -q; g merge origin/main
  put file settled; g add file; g commit -qm settled; g reset -q --hard HEAD~1
}
t2 "a remembered answer does not hide a conflict" 'upstream "put file theirs"; put file ours; commit; remembered' opens 1
t2 "a configured refspec cannot move another branch" \
  "$moved"'; g config remote.origin.fetch +refs/heads/main:refs/heads/victim' eval 'opens && ! g rev-parse -q --verify refs/heads/victim'
namespaced() { git -C "$T/origin.git" update-ref refs/namespaces/n/refs/heads/main "$BASE_ID" && git -C "$T/origin.git" symbolic-ref refs/namespaces/n/HEAD refs/namespaces/n/refs/heads/main; }
t2 "GIT_NAMESPACE cannot swap main" "$moved; namespaced" eval 'GIT_NAMESPACE=n opens'
untraced() {
  GIT_TRACE="$T/tr" GIT_TRACE_PACKET="$T/tr" GIT_TRACE_CURL="$T/tr" GIT_TRACE2="$T/tr" GIT_TRACE2_EVENT="$T/tr" GIT_TRACE2_PERF="$T/tr" run
  [ "$RC" = 0 ] && [ ! -e "$T/tr" ]
}
t2 "no git trace file is written" "$moved" untraced
printf '#!/bin/sh\necho "$@" >> "%s"\nexit 1\n' "$W/ssh-args" > "$W/bin/ssh" && chmod +x "$W/bin/ssh"
ssh_gets() { : > "$W/ssh-args"; PATH="$W/bin:$PATH" local_only "$NO_FETCH" && grep -q -- "$1" "$W/ssh-args"; }
remote_ssh='g remote set-url origin git@example.invalid:x.git'
t2 "ssh is told not to ask for a password" "$remote_ssh" ssh_gets BatchMode=yes
t2 "the owner's own ssh command is kept" "$remote_ssh"'; g config core.sshCommand "ssh -o Own=1"' \
  eval 'ssh_gets Own=1 && ! grep -q BatchMode "$W/ssh-args"'
rewrite_self() { put "$MM" "$(printf 'echo replaced; exit 0\n%.0s' $(seq 400))"; }
t2 "a main that changes this script does not change the run" 'upstream rewrite_self' opens

crash() { BROKEN=$1 PATH="$W/bin:$PATH" "${@:2}"; }
nest() { git init -q --template= "$P/$1"; }
t2 "an ignored file inside an ignored folder that is its own repository is refused" \
  'upstream "put vendor/x"; ignore vendor/; nest vendor; put vendor/x mine' refuses "$IGNORED"
t2 "an ignored repository where main adds a file is refused" 'upstream "put vendor"; ignore vendor/; nest vendor; put vendor/a mine' refuses "$IGNORED"
t2 "a tracked folder holding its own repository is not turned into a file" "$swap; nest dir" refuses "$IGNORED"
renamed='upstream "g mv file File"; ignore File; ln "$P/file" "$P/File"'
t2 "a case-only rename on main passes where both names are one file" "$renamed" opens

split_setup() {
  upstream "put dir/y" && g fetch -q && g reset -q --hard origin/main && mkdir "$P/one" "$P/two" &&
    g mv dir/x one/x && g mv dir/y two/y && commit && upstream "put dir/z"
}
t2 "a folder rename split is refused before anything changes" split_setup \
  local_only 'main and this branch clash in a way that leaves no file to resolve, such as a split folder rename'
t2 "an ignored marker that git does not track is refused" \
  "$moved"'; g rm --cached -q docs/plan/APPROVED; ignore docs/plan/APPROVED; commit' \
  refuses 'docs/plan/APPROVED is here but git does not track it. Move it first'
FLAGGED='a file that main changes is marked assume-unchanged or skip-worktree here, so local edits to it cannot be seen. Clear the mark first'
theirs='upstream "put file theirs"'
for flag in assume-unchanged skip-worktree; do
  t2 "a file main changes that is marked $flag is refused" "$theirs; g update-index --$flag file; put file mine" refuses "$FLAGGED"
done
t2 "a marked file that main leaves alone is no bar" "$moved; g update-index --assume-unchanged file" opens
t2 "a file left out of a sparse checkout is no bar" "$theirs"'; g update-index --skip-worktree file; rm "${P:?}/file"' opens
fake_git() {
  mkdir -p "$W/$1" && printf '#!/bin/sh\n%s\nexec "%s" "$@"\n' "$2" "$REAL" > "$W/$1/git" && chmod +x "$W/$1/git"
}
fake_git old 'case " $* " in
  *" merge-tree -h "*) echo "usage: git merge-tree <base-tree> <branch1> <branch2>" >&2; exit 129 ;;
  *" merge-tree "*) echo "fatal: Not a valid object name" >&2; exit 128 ;;
esac'
unfetched() { [ "$(git -C "$P" rev-parse refs/remotes/origin/main)" = "$BASE_ID" ]; }
old_git() { PATH="$W/old:$PATH" refuses 'git 2.38 or later is needed' && unfetched; }
t2 "a git too old for the trial merge is refused before the fetch" "$moved" old_git
silent_git() { BROKEN='merge-tree -h' PATH="$W/bin:$PATH" refuses 'git 2.38 or later is needed' && unfetched; }
t2 "a git that does not say whether it has the trial merge is refused" "$moved" silent_git
t2 "a branch called HEAD on origin is not taken for main" \
  "$deeper"'; git -C "$T/origin.git" update-ref refs/heads/HEAD "$BASE_ID"; copy --depth=1 --no-single-branch; upstream "put three"' opens
replaced() {
  local evil; g checkout -qb side && put evil && g add evil && g commit -qm e && evil=$(git -C "$P" rev-parse HEAD) &&
    g checkout -q item/F1 && g update-ref "refs/replace/$MAIN_ID" "$evil"
}
t2 "a local replace ref cannot change what main's commit holds" "$moved; replaced" eval 'opens && [ ! -e "$P/evil" ] && [ -f "$P/new-on-main" ]'
t2 "with no origin, a folder of that name is not read" \
  "$moved"'; g remote remove origin; git clone -q --bare --template= "$T/origin.git" "$P/origin"; ignore origin/' local_only "$NO_FETCH"
set_hooks() {
  local event
  for event in reference-transaction post-index-change pre-merge-commit post-merge post-checkout pre-auto-gc; do
    g config "hook.on-$event.event" "$event" && g config "hook.on-$event.command" "touch '$T/hook-ran';:" || return 1
  done
  g config hook.a=b.event reference-transaction && g config hook.a=b.command "touch '$T/hook-ran';:" &&
    g config hook.reference-transaction.parallel true && g config hook.post-index-change.enabled true
}
t2 "no hook set in git's settings runs" "$moved; set_hooks" eval 'rm -f "${T:?}/hook-ran"; run; [ "$RC" = 0 ] && [ ! -e "$T/hook-ran" ]'

shallow="$deeper; copy --depth=1 --no-single-branch; upstream 'put three'"
fake_git moving "case \" \$* \" in *' --unshallow '*) '$REAL' \"\$@\" || exit; exec '$REAL' update-ref refs/remotes/origin/main \"\$EVIL\" ;; esac"
moved_ref() { local EVIL; EVIL=$(git -C "$P" rev-parse HEAD~1) && export EVIL && PATH="$W/moving:$PATH" opens; }
t2 "a branch that takes main's place in the fetch of every branch is not merged" "$shallow" moved_ref
fake_git second 'case " $* " in *" --unshallow "*) ;; *" fetch "*) exit 134 ;; esac'
second_fails() { PATH="$W/second:$PATH" local_only "$NO_FETCH"; }
t2 "git crashing in the second fetch of main is refused" "$shallow" second_fails

main_hooks() {
  local event
  for event in reference-transaction post-index-change; do
    printf '[hook "main-%s"]\n\tevent = %s\n\tcommand = "touch %s;:"\n' "$event" "$event" "$T/hook-ran"
  done > "$P/hooks.inc"
}
t2 "a hook that main brings into git's settings does not run" 'upstream main_hooks; g config include.path ../hooks.inc' \
  eval 'rm -f "${T:?}/hook-ran"; run; [ "$RC" = 0 ] && [ ! -e "$T/hook-ran" ]'
fake_git deaf 'case " $* " in *" --get-regexp "*) [ ! -e .git/MERGE_HEAD ] || exit 134 ;; esac'
deaf() { PATH="$W/deaf:$PATH" half 'A merge is open' 'is still there'; }
t2 "hook names that cannot be read after the merge fail it, and the marker is removed without git" "$moved" \
  eval 'PATH="$W/deaf:$PATH" half "A merge is open" "is not there"'
linked_plan='upstream "mv \"\$P/docs/plan\" \"\$P/realplan\"; ln -s ../realplan \"\$P/docs/plan\""'
unlinked() { PATH="$W/deaf:$PATH" half 'A merge is open' 'is still there' && [ -f "$P/realplan/APPROVED" ]; }
t2 "a marker behind a linked docs/plan is not removed without git" "$linked_plan" unlinked
linked_docs='upstream "mv \"\$P/docs\" \"\$P/realdocs\"; ln -s realdocs \"\$P/docs\""'
unlinked_docs() { PATH="$W/deaf:$PATH" half 'A merge is open' 'is still there' && [ -f "$P/realdocs/plan/APPROVED" ]; }
t2 "a marker behind a linked docs is not removed without git" "$linked_docs" unlinked_docs

returns() {
  local want=$1 head; head=$(git -C "$P" rev-parse HEAD); run --back-out
  [ "$RC" = 0 ] && [ "$OUT" = "BACKED OUT: this branch is at $head again, with docs/plan/APPROVED as committed on this branch" ] || { echo "rc=$RC $OUT"; return 1; }
  [ "$(state)" = "$want" ] && [ ! -e "$P/.git/MERGE_HEAD" ] && [ -z "$(git -C "$P" status --porcelain --untracked-files=no)" ] ||
    { echo 'not as before'; git -C "$P" status --porcelain; return 1; }
}
trip() {
  local before; before=$(state)
  opens "${1-0}" && eval "${2-}" && returns "$before"
}
stays() {
  local rc=$1 want=$2 before; before=$(state); run --back-out
  [ "$RC" = "$rc" ] && [ "$OUT" = "$want" ] || { echo "rc=$RC $OUT"; return 1; }
  [ "$(state)" = "$before" ] || { echo 'the project changed'; return 1; }
}
no_back() { stays 2 "REFUSED: $1"; }
failed_as() { echo "FAILED: $1. ${2-A merge is open}. docs/plan/APPROVED ${3-is not there}"; }
EDITED='git would not back out and changed nothing. Backing out deletes staged work, newly staged files too, so copy anything worth keeping first. If a file was edited after it was staged, stage it and try again'
UNDONE='git did not finish backing out'
IN_WAY='a file that git does not track stands where backing out would put one back. Move it first'
NOT_ONE='the open merge cannot be read as a merge of one commit'
NOT_MAINS='the open merge is not of origin'"'"'s main as last fetched, or git cannot tell'

clash='upstream "put file theirs; put dir/x theirs"; put file ours; put dir/x ours; commit'
t2 "a merge with no conflicts is backed out, and the plan gate opens again" 'approve; upstream "put new-on-main"' \
  eval 'trip && [ -n "$(cat "$P/docs/plan/APPROVED")" ] && [ -z "$(code_edit)" ]'
t2 "unresolved conflicts are backed out" "$clash" trip 2
t2 "half resolved conflicts are backed out" "$clash" trip 2 'put file settled; g add file; put dir/x half'
t2 "conflicts all resolved and staged are backed out" "$clash" trip 2 'put file settled; put dir/x settled; g add -A'
kept_new() {
  local before; before=$(state)
  opens 2 && put notes/new && put stray && ignore kept.env && put kept.env || return 1
  run --back-out
  [ "$RC" = 0 ] && [ "$(cat "$P/notes/new" "$P/stray" "$P/kept.env")" = $'notes/new\nstray\nkept.env' ] || { echo "rc=$RC $OUT"; return 1; }
  rm -r "${P:?}/notes" "${P:?}/stray" "${P:?}/kept.env" && [ "$(state)" = "$before" ]
}
t2 "untracked and ignored files made during conflict work survive" "$clash" kept_new
shapes='rm "${P:?}/file"; put moved file; chmod +x "$P/dir/x"; ln -s dir "$P/way"'
t2 "a rename, a mode change and a link from main are undone" "upstream '$shapes'" trip
t2 "a deletion from main is undone" 'upstream "rm \"\${P:?}/file\""' trip
t2 "a folder that main turned into a file comes back" "$swap" trip
t2 "a file that main turned into a folder comes back" 'upstream "rm \"\${P:?}/file\"; put file/in"' trip
t2 "a folder that main turned into a link comes back" 'upstream "rm -r \"\${P:?}/dir\"; ln -s docs \"\$P/dir\""' trip
t2 "a docs/plan that main turned into a link can be backed out" "$linked_plan" \
  eval 'before=$(state); run; [ "$RC" != 2 ] && returns "$before"'
t2 "a link that main brings in at a shared plan file can be backed out" 'upstream "ln -s nowhere \"\$P/docs/plan/plan.md\""' trip
grown() { printf 'echo tail\n' >> "$P/$MM"; }
t2 "a main that changes this script can be backed out" 'upstream grown' trip
replaced_marker() { put docs/plan/APPROVED theirs; }
t2 "an APPROVED that main changed comes back as it was" 'upstream replaced_marker' trip
t2 "an APPROVED that main brought is taken away again" 'g rm -q docs/plan/APPROVED; commit; g push -qf origin HEAD:refs/heads/main; g_up fetch -q; g_up reset -q --hard origin/main; upstream replaced_marker; rm -rf "${P:?}/docs/plan/APPROVED"' trip
t2 "backing out fetches nothing and needs no item" 'upstream "rm -r \"\${P:?}/docs/plan/items\""' \
  trip 0 'g remote set-url origin https://127.0.0.1:1/x.git'
subfolder_back() {
  g checkout -q main && put new-on-main && put ../root.txt && g -C "$W/mono" add -A && g commit -qm m && g push -q origin main && g checkout -q item/F1 || return 1
  local before; before=$(state)
  run; [ "$RC" = 0 ] || { echo "rc=$RC $OUT"; return 1; }
  returns "$before"
}
check "a merge in a project that is a subfolder of a repository is backed out" in_subfolder subfolder_back

edited='opens && put new-on-main late'
t2 "a file edited after it was staged stops it, and staging it lets it through" 'upstream "put new-on-main"' \
  eval 'before=$(state); '"$edited"' && stays 4 "$(failed_as "$EDITED")" && g add new-on-main && returns "$before"'
left_over() {
  opens && put file mine-now || return 1
  run --back-out
  [ "$RC" = 4 ] && [ "$OUT" = "$(failed_as 'the merge is backed out, but some files still differ from before it' 'No merge is open' 'is still there')" ] &&
    [ "$(cat "$P/file")" = mine-now ] || { echo "rc=$RC $OUT"; return 1; }
}
t2 "an edit that was never staged is kept, and the run does not claim success" 'upstream "put new-on-main"' left_over
gone='upstream "rm \"\${P:?}/file\""'
t2 "a new file where a deleted one comes back is kept" "$gone" eval 'opens && put file new && no_back "$IN_WAY"'
t2 "an ignored file where a deleted one comes back is kept" "$gone" eval 'opens && ignore file && put file new && no_back "$IN_WAY"'
t2 "an ignored file inside a folder that goes back to a file is kept" 'upstream "rm \"\${P:?}/file\"; put file/in"' \
  eval 'opens && ignore "*.log" && put file/x.log && no_back "$IN_WAY"'
t2 "a link to a folder where a deleted folder comes back is kept" 'upstream "rm -r \"\${P:?}/dir\""' \
  eval 'opens && ln -s docs "$P/dir" && no_back "$IN_WAY"'

new_main='upstream "put new-on-main"'
t2 "a conflicted file replaced by a new file where its folder was is kept" "$clash" \
  eval 'opens 2 && rm -r "${P:?}/dir" && put dir new && no_back "$IN_WAY" && [ "$(cat "$P/dir")" = new ]'
t2 "a conflicted file replaced by a folder is kept" "$clash" eval 'opens 2 && rm "${P:?}/file" && put file/new && no_back "$IN_WAY"'
t2 "a conflicted file replaced by a folder of ignored files is kept" "$clash" \
  eval 'opens 2 && ignore "*.log" && rm "${P:?}/file" && put file/x.log && no_back "$IN_WAY"'

harness_broken() {
  local f=$1 how=$2 line="MERGE: a harness script is in conflict or missing. Before backing out, run git checkout HEAD -- on: $1" before
  if [ "$how" = deleted ]; then upstream "g rm -q $f" && put mine && commit || return 1
  else upstream "sed -i '1a : theirs' \"\$P/$f\"" && sed -i '1a : ours' "$P/$f" && commit || return 1; fi
  before=$(state)
  if [ "$how" = deleted ]; then opens 0 "$line"; else opens 1 "$line"; fi || return 1
  [ "$how" != staged ] || g add -A || return 1
  run --back-out
  if [ "$f" = "$MM" ]; then [ "$RC" != 0 ]; else [ "$RC $OUT" = "2 REFUSED: $NOT_ROOT" ]; fi || { echo "rc=$RC $OUT"; return 1; }
  g checkout HEAD -- "$f" && returns "$before"
}
for script in .claude/hooks/item-dir.sh "$CLR" "$MM"; do
  for how in conflicted staged deleted; do
    t2 "${script##*/} $how by the merge is named, and backing out works after the step given" : harness_broken "$script" "$how"
  done
done

seen='put docs/plan/.progress-seen old; g add -f docs/plan/.progress-seen; commit; upstream "put new-on-main"'
hook_wrote() {
  opens && put docs/plan/.progress-seen new || return 1
  run --back-out
  [ "$RC" = 0 ] && [ "$(cat "$P/docs/plan/.progress-seen")" = new ] || { echo "rc=$RC $OUT"; return 1; }
}
t2 "a tracked progress file that the hook wrote to does not fail backing out" "$seen" hook_wrote

fake_git spoil "case \" \$* \" in *' --abort '*) echo spoilt >> file; exit 134 ;; esac"
t2 "an abort that changes a file and then fails does not claim nothing changed" "$new_main" \
  eval 'opens && { PATH="$W/spoil:$PATH" run --back-out; [ "$RC" = 4 ] && [ "$OUT" = "$(failed_as "$UNDONE")" ]; }'
fake_git moves "case \" \$* \" in *' --abort '*) '$REAL' \"\$@\" || exit; exec '$REAL' commit -q --allow-empty -m moved ;; esac"
t2 "a HEAD that moves while backing out is not success" "$new_main" \
  eval 'opens && { PATH="$W/moves:$PATH" run --back-out; [ "$RC" = 4 ] && [ "$OUT" = "$(failed_as "$UNDONE" "No merge is open" "is still there")" ]; }'

STASHED='the open merge holds stashed work (autostash), so this script did not make it and will not abort it'
t2 "a stash that git holds in no file is refused" "$new_main" \
  eval 'opens && CODE=0 crash MERGE_AUTOSTASH no_back "$STASHED"'
t2 "git crashing when looking for a stash is refused" "$new_main" eval 'opens && crash MERGE_AUTOSTASH no_back "$READ_OPEN"'
stashing='put file dirty && g merge --no-ff --no-commit --autostash origin/main && [ -e "$P/.git/MERGE_AUTOSTASH" ]'
t2 "a hand-made merge that stashed work away is refused" "$new_main; g fetch -q" \
  eval "$stashing"' && no_back "$STASHED"'

head_of() { cat "$P/.git/MERGE_HEAD"; }
bad_head() { opens && eval "$1" && no_back "$NOT_ONE"; }
t2 "a MERGE_HEAD with two lines is refused" "$new_main" bad_head 'echo "$BASE_ID" >> "$P/.git/MERGE_HEAD"'
t2 "a MERGE_HEAD that cannot be read is refused" "$new_main" bad_head 'rm "$P/.git/MERGE_HEAD" && mkdir "$P/.git/MERGE_HEAD"'
t2 "a MERGE_HEAD that is not an id is refused" "$new_main" bad_head 'echo refs/remotes/origin/main > "$P/.git/MERGE_HEAD"'
t2 "a MERGE_HEAD that is not a commit is refused" "$new_main" bad_head 'git -C "$P" rev-parse "HEAD^{tree}" > "$P/.git/MERGE_HEAD"'
t2 "a merge of another branch is refused" 'g checkout -qb side; put evil; commit; g checkout -q item/F1' \
  eval 'g merge --no-ff --no-commit side; no_back "$NOT_MAINS"'
t2 "with no fetched copy of main, it is refused" "$new_main" eval 'opens && g update-ref -d refs/remotes/origin/main && no_back "$NOT_MAINS"'
for other in rebase-merge/ rebase-apply/ sequencer/ CHERRY_PICK_HEAD REVERT_HEAD; do
  t2 "an open ${other%/} beside the merge is refused" "$new_main" \
    eval 'opens && case $other in */) mkdir "$P/.git/$other" ;; *) head_of > "$P/.git/$other" ;; esac; no_back "$OPEN"'
done
t2 "git settings left unreadable are refused truthfully" "$new_main" \
  eval 'opens && echo "<<<<<<<" >> "$P/.git/config" && run --back-out && [ "$RC $OUT" = "2 REFUSED: $NOT_ROOT" ]'
t2 "an item-dir.sh left in conflict is refused truthfully" "$new_main" \
  eval 'opens && echo "<<<<<<<" >> "$P/.claude/hooks/item-dir.sh" && no_back "$NOT_ROOT"'

quiet_hooks() {
  local before; before=$(state); ${1-opens} && rm -f "${T:?}/hook-ran" && run --back-out && [ ! -e "$T/hook-ran" ] && [ "$(state)" = "$before" ] ||
    { echo "rc=$RC $OUT"; return 1; }
}
t2 "no git hook or hook in git's settings runs while backing out" "$new_main; hooks_on; set_hooks" \
  quiet_hooks
t2 "a hook that main brings into git's settings does not run while backing out" 'upstream main_hooks; g config include.path ../hooks.inc' \
  quiet_hooks
dropped_hooks='main_hooks; commit; g push -qf origin HEAD:refs/heads/main; g_up fetch -q; g_up reset -q --hard origin/main; upstream ": > \"\$P/hooks.inc\""; g config include.path ../hooks.inc'
t2 "a hook that backing out restores to git's settings does not run" "$dropped_hooks" \
  quiet_hooks

deaf_open() { PATH="$W/deaf:$PATH" half 'A merge is open' 'is not there'; }
t2 "a hook restored to git's settings does not run when the marker is put back" "$dropped_hooks" quiet_hooks deaf_open

t2 "git crashing instead of backing out fails and changes nothing" "$new_main" \
  eval 'opens && crash --abort stays 4 "$(failed_as "$EDITED")"'
crashed_after() {
  opens && run_broken --abort || return 1
  [ "$RC" = 4 ] && [ "$OUT" = "$(failed_as "$UNDONE" 'No merge is open' 'is still there')" ] || { echo "rc=$RC $OUT"; return 1; }
}
run_broken() { BROKEN=$1 LATE=1 PATH="$W/bin:$PATH" run --back-out; }
t2 "git crashing after backing out is not reported as success" "$new_main" crashed_after
for step in cat-file:"$NOT_ONE" --is-ancestor:"$NOT_MAINS" --diff-filter=DU:'git cannot list what backing out would restore' \
  --porcelain:"$READ_STATUS"; do
  t2 "git crashing on ${step%%:*} leaves the merge open" "$new_main" eval 'opens && crash "${step%%:*}" no_back "${step#*:}"'
done
t2 "git crashing when listing the marker after backing out is not success" "$new_main" \
  eval 'opens && crash ls-files run --back-out; [ "$RC" != 0 ]'
fake_git mute_late 'case " $* " in *" --get-regexp "*) [ -e .git/MERGE_HEAD ] || exit 134 ;; esac'
t2 "hook names that cannot be read after backing out are not success" "$new_main" \
  eval 'opens && { PATH="$W/mute_late:$PATH" run --back-out; [ "$RC" = 4 ] && [ "$OUT" = "$(failed_as "$UNDONE" "No merge is open" "is still there")" ]; }'

after_t2() {
  local before; before=$(state)
  eval "$1" && returns "$before"
}
t2 "after a merge that crashed late, backing out works" "$new_main" after_t2 "LATE=1 crash merge half 'A merge is open' 'is not there'"
t2 "after a marker that could not be removed, backing out works" "$new_main" after_t2 "crash rm half 'A merge is open' 'is still there'"
unmuted() {
  local before; before=$(state)
  PATH="$W/deaf:$PATH" half 'A merge is open' 'is not there' && PATH="$W/deaf:$PATH" no_back "$READ_CONFIG" && returns "$before"
}
t2 "a marker removed without git comes back, once hook names can be read" "$new_main" unmuted
t2 "a changed marker removed without git comes back too" 'upstream replaced_marker' unmuted
t2 "git crashing when restoring the marker is not success" "$new_main" \
  eval 'PATH="$W/deaf:$PATH" run; crash checkout run --back-out; [ "$RC" = 4 ] && [ "$OUT" = "$(failed_as "$UNDONE" "No merge is open")" ]'

t2 "git crashing in the fetch is refused" "$moved" crash fetch local_only "$NO_FETCH"
t2 "git crashing when comparing is refused" "$moved" crash --is-ancestor refuses 'git cannot compare this branch with main'
t2 "git crashing in the trial merge is refused" "$moved" crash --no-messages refuses "$TRIAL"
t2 "git crashing when listing changes is refused" "$moved" crash diff-tree refuses "$TRIAL"
t2 "git crashing instead of merging fails" "$moved" crash merge half 'No merge is open' 'is still there'
t2 "git crashing after merging fails, and the marker is still removed" "$moved" eval "LATE=1 crash merge half 'A merge is open' 'is not there'"
t2 "a merge that exits 1 with no conflict fails" "$moved" eval "LATE=1 CODE=1 crash merge half 'A merge is open' 'is not there'"
t2 "a marker that cannot be removed fails" "$moved" crash rm half 'A merge is open' 'is still there'
t2 "git crashing after removing the marker fails" "$moved" eval "LATE=1 crash rm half 'A merge is open' 'is not there'"

FIXED="^(BACKED OUT: this branch is at [0-9a-f]{40} again, with docs/plan/APPROVED as committed on this branch|MERGE: main [0-9a-f]{40} is open in this branch, not committed\\. Conflicts: [0-9]+|MERGE: this branch (was at [0-9a-f]{40} before it|already holds main [0-9a-f]{40})|MERGE: docs/plan/APPROVED is removed\\. Code edits still need a live item and its own approval|REFUSED: main adds a file where an ignored file is here\\. Git would overwrite it\\. Move it first|REFUSED: the link check of docs/plan did not pass\\. Run it from the project root, and allow no link under docs/plan)\$"
NAMES=(file dir dir/x dir/y other $'ha\nrd' '$(touch pwned)' docs/plan/APPROVED vendor vendor/x)
edit_tree() {
  local n i name
  n=$((1 + RANDOM % 2))
  for ((i = 0; i < n; i++)); do
    pick "${NAMES[@]}"; name=$PICK
    case $((RANDOM % 6)) in
      4) rm -rf "${P:?}/${name:?}"; ln -s "$1" "$P/$name" 2>/dev/null ;;
      5) [ ! -f "$P/$name" ] || chmod +x "$P/$name" ;;
      0) rm -rf "${P:?}/${name:?}" ;;
      1) rm -rf "${P:?}/${name:?}"; put "$name" "$1" 2>/dev/null ;;
      *) put "$name" "$1-$RANDOM" 2>/dev/null ;;
    esac
  done
}
conflict_work() {
  local path
  case $((RANDOM % 4)) in
    1) path=$(git -C "$P" diff --name-only --diff-filter=U | head -1); [ -z "$path" ] || g add -A -- "$path" ;;
    2) g add -u ;;
    3) g add -u; put file settled; g add file ;;
  esac
}
prop_merge() {
  local c before secret nested nests=0 opened=0 clashed=0 held=0 refused_n=0
  for ((c = 1; c <= 48; c++)); do
    fresh; MAIN_ID=$BASE_ID
    [ $((RANDOM % 6)) = 0 ] || upstream 'edit_tree theirs'
    edit_tree ours
    [ $((RANDOM % 4)) != 0 ] || { upstream 'rm -rf "${P:?}/file"; put file theirs'; rm -rf "${P:?}/file"; put file ours; }
    nested=''
    [ $((RANDOM % 6)) != 0 ] || { nested=1; rm -rf "${P:?}/vendor"; upstream 'rm -rf "${P:?}/vendor"; put vendor/x theirs'; }
    commit
    secret=''
    if [ -n "$nested" ]; then
      ignore vendor; nest vendor && put vendor/x secret || return 1; secret=vendor/x; nests=$((nests+1))
    elif [ $((RANDOM % 2)) = 0 ]; then
      pick other $'ha\nrd' '$(touch pwned)' dir/y vendor/x vendor/x; secret=$PICK
      [ $((RANDOM % 3)) != 0 ] || upstream 'put "$secret" theirs' 2>/dev/null
      ignore other 'ha*' rd '$*' y vendor
      if [ ! -e "$P/$secret" ] && [ ! -L "$P/$secret" ] && { [ "$secret" != vendor/x ] || [ -e "$P/vendor" ] || [ -L "$P/vendor" ] || nest vendor; } && { put "$secret" secret; } 2>/dev/null; then
        [ -z "$(git -C "$P" status --porcelain)" ] || { rm -f "${P:?}/${secret:?}"; secret=''; }
      else secret=''; fi
    fi
    before=$(state); run
    ! grep -qvE "$FIXED" <<<"$OUT" || { echo "case $c prints other text: $OUT"; return 1; }
    [ ! -e "$P/pwned" ] && { [ -z "$secret" ] || [ "$(cat "$P/$secret")" = secret ]; } || { echo "case $c lost a file or ran a name: $OUT"; return 1; }
    case $RC in
      0|1) [ "$(cat "$P/.git/MERGE_HEAD")" = "$MAIN_ID" ] && marker_gone || { echo "case $c rc=$RC not the open merge: $OUT"; return 1; }
         if [ "$RC" = 0 ]; then opened=$((opened+1)); else clashed=$((clashed+1)); fi
         conflict_work
         returns "$before" >/dev/null && { [ -z "$secret" ] || [ "$(cat "$P/$secret")" = secret ]; } ||
           { echo "case $c did not back out: rc=$RC $OUT"; git -C "$P" status --porcelain; return 1; }
         ! grep -qvE "$FIXED" <<<"$OUT" || { echo "case $c prints other text: $OUT"; return 1; } ;;
      2|3) [ "$(state)" = "$before" ] && [ ! -e "$P/.git/MERGE_HEAD" ] || { echo "case $c rc=$RC changed the project: $OUT"; return 1; }
         if [ "$RC" = 2 ]; then refused_n=$((refused_n+1)); else held=$((held+1)); fi ;;
      *) echo "case $c rc=$RC: $OUT"; return 1 ;;
    esac
  done
  echo "merge property: $opened clean, $clashed with conflicts, $refused_n refused, $held already held, $nests with a nested repository"
  [ "$opened" -ge 5 ] && [ "$clashed" -ge 5 ] && [ "$refused_n" -ge 2 ] && [ "$held" -ge 2 ] && [ "$nests" -ge 2 ]
}
seed_rng 20261226
check "property: exit 0 or 1 leaves that commit open with no APPROVED, 2 or 3 changes nothing, merge then back out gives the start, no name is printed (48 cases)" prop_merge

echo "merge main: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
