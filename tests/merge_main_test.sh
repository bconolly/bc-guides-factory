#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1
W=$(mktemp -d) || exit 1; trap 'drop_scratch "$W"' EXIT
unset $(git rev-parse --local-env-vars) GIT_TEMPLATE_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
P="$W/p"; MM=.claude/skills/close-feature/merge-main.sh

g() { git -C "$P" "$@" >/dev/null 2>&1; }
commit() { g add -A && g commit -qm x --allow-empty; }
mark() { mkdir -p "$P/docs/plan/$1" && printf 'ok\nhash\nid\n%s\n' "${2-}" > "$P/docs/plan/$1/APPROVED"; }
on() { g checkout -qb "$1"; }

cl_install "$W/base" && mkdir -p "$W/base/${MM%/*}" && cp "$ROOT/template/$MM" "$W/base/$MM" || exit 1
git init -q --template= "$W/base" && git -C "$W/base" symbolic-ref HEAD refs/heads/main || exit 1
P="$W/base"; mark items/F1 item/F1; commit; P="$W/p"
fresh() { drop_scratch "$P"; cp -R "$W/base" "$P" && on item/F1; }

run() { OUT=$(cd "$P/${AT-.}" && bash "${AT:+../}$MM" "$@" 2>&1); RC=$?; }
ends() {
  local rc=$1 want=$2 before; shift 2
  before=$(tree_of "$P"); run "$@"
  [ "$RC" = "$rc" ] && [ "$OUT" = "$want" ] || { echo "rc=$RC $OUT"; return 1; }
  [ "$(tree_of "$P")" = "$before" ] || { echo 'the project changed'; return 1; }
}
says_no() { ends 2 "REFUSED: $@"; }
found() { ends 4 'FAILED: the fetch and merge step is not built yet. Nothing was changed' "$@"; }
case_() { local name=$1; fresh; eval "$2"; shift 2; check "$name" "$@"; }

ARG='the only argument this script takes is --back-out'
AT_ROOT='run it from the project root'
LOAD='cannot load hooks/item-dir.sh'
REPO='this folder is not in a git repository'
NO_BRANCH='no branch is checked out'
MAIN='this branch is main or master. Run it on the item'"'"'s own branch'
LINKS='a link is in the way under docs/plan, or the link check could not run'
NO_ITEM='this branch has no single item, live or archived'
LEGACY='there is no docs/plan/items folder, so this branch has no item'
OPEN='a merge, rebase, cherry-pick, revert or patch is already open. Finish or abort it first'
DIRTY='there are uncommitted or untracked files. Commit or move them first'
OPTIONS='this branch has a mergeOptions setting, which can change how the merge is done. Remove it first'
READ_BRANCH='git cannot read the branch of this folder'
READ_STATUS='git cannot tell whether there are uncommitted files'
READ_CONFIG='git cannot read its settings'

case_ "a live item's branch passes every check" : found
case_ "a branch named in a live item's marker passes" 'mark items/F1 claude/two-b; commit; on claude/two-b' found
archive() { mkdir -p "$P/docs/plan/archive" && mv "$P/docs/plan/items/F1" "$P/docs/plan/archive/F1" && commit; }
case_ "an archived item's branch passes" archive found
case_ "an archived item on a named branch passes" 'mark items/F1 claude/two-b; on claude/two-b; archive' found

case_ "an unknown argument is refused" : says_no "$ARG" --force
case_ "an empty argument is refused" : says_no "$ARG" ''
case_ "a second argument is refused" : says_no "$ARG" --back-out x
case_ "backing out fails closed" : ends 4 'FAILED: backing out is not built yet. Nothing was changed' --back-out
case_ "a run from below the project root is refused" : eval 'AT=docs says_no "$AT_ROOT"'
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

case_ "a branch with no item is refused" 'on claude/nothing' says_no "$NO_ITEM"
case_ "two archived items for one branch are refused" \
  'on claude/again; mark archive/A claude/again; mark archive/B claude/again; commit' says_no "$NO_ITEM"
case_ "a linked live item folder is refused" \
  'mv "$P/docs/plan/items/F1" "$P/real"; ln -s ../../../real "$P/docs/plan/items/F1"; commit' says_no "$NO_ITEM"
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

case_ "git location variables are cleared" 'git init -q "$W/other"' eval \
  'GIT_DIR="$W/other/.git" GIT_WORK_TREE="$W/other" GIT_INDEX_FILE="$W/other/index" found'
case_ "GIT_CONFIG cannot hide mergeOptions" 'g config branch.item/F1.mergeOptions "-s ours"' eval 'GIT_CONFIG=/dev/null says_no "$OPTIONS"'
case_ "settings passed in the environment still count" : eval \
  'GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=branch.item/F1.mergeOptions GIT_CONFIG_VALUE_0=--squash says_no "$OPTIONS"'
case_ "a fsmonitor command of the project does not run" \
  'printf "#!/bin/sh\ntouch \"%s\"\n" "$W/ran" > "$W/monitor"; chmod +x "$W/monitor"; g config core.fsmonitor "$W/monitor"' \
  eval 'found && [ ! -e "$W/ran" ]'

mkdir "$W/bin" && REAL=$(command -v git) || exit 1
printf '#!/bin/sh\ncase " $* " in *" $BROKEN "*) echo "raw git text" >&2; exit 134 ;; esac\nexec "%s" "$@"\n' "$REAL" > "$W/bin/git"
chmod +x "$W/bin/git"
broken() { BROKEN=$1 PATH="$W/bin:$PATH" says_no "$2"; }
case_ "git failing to list its variables is refused" : broken --local-env-vars 'git cannot be run'
case_ "git failing to read the branch is refused" : broken symbolic-ref "$READ_BRANCH"
case_ "git failing to read the files is refused" : broken status "$READ_STATUS"
case_ "git failing to read its settings is refused" : broken config "$READ_CONFIG"

finds() (
  cd "$P" && . .claude/hooks/item-dir.sh || exit 2
  item_resolve .
  case $item_state in item) exit 0 ;; legacy) exit 1 ;; esac
  item_named docs/plan/archive; [ -n "$item_named_id" ]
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
  commit
  [ $((RANDOM % 4)) != 0 ] || : > "$P/stray"
}
prop_item() {
  local c yes=0 no=0 dirty=0
  fresh
  for ((c = 1; c <= 80; c++)); do
    gen_case || { echo "case $c: cannot build it"; return 1; }
    if ! finds; then
      no=$((no+1)); [ -d "$P/docs/plan/items" ] && says_no "$NO_ITEM" >/dev/null || says_no "$LEGACY" >/dev/null
    elif [ -e "$P/stray" ]; then dirty=$((dirty+1)); says_no "$DIRTY" >/dev/null
    else yes=$((yes+1)); found >/dev/null
    fi || { echo "case $c on $(git -C "$P" branch --show-current): rc=$RC $OUT"; (cd "$P" && grep -r . docs/plan | cat -v); return 1; }
  done
  echo "item property: $yes found, $no refused for the item, $dirty found but not clean"
  [ "$yes" -ge 15 ] && [ "$no" -ge 15 ] && [ "$dirty" -ge 4 ]
}
seed_rng 20261226
check "property: an item is found exactly when item-dir.sh finds one, and nothing changes (80 cases)" prop_item

echo "merge main: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
