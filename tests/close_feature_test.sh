#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CC="$ROOT/template/.claude/skills/close-feature/close-check.sh"
APPROVAL="$ROOT/template/.claude/skills/plan-approval/SKILL.md"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1
W=$(mktemp -d); trap 'drop_scratch "$W"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

APPROVE=$(grep -o "\`printf [^\`]*hash-object --stdin)\" > docs/plan/APPROVED\`" "$APPROVAL" | tr -d '`')
check "plan-approval documents one command for the root marker" test "$(grep -c . <<<"$APPROVE")" = 1
approve() { (cd "$P" && eval "$APPROVE"); }

PHEAD=$'# Plan\n\n## Slices and tasks\n\n| Task id | Name | Slice | AC ids | Files | Size | Properties |\n|---|---|---|---|---|---|---|'
GHEAD=$'| task | state | turn | verdicts |\n|---|---|---|---|'
DHEAD=$'| id | task | finding | reviewer | status |\n|----|------|---------|----------|--------|'
prow() { printf '| %s | name | S1 First slice | AC-1 | a | 1 | n/a |' "$1"; }
grow() { printf '| %s | %s | 1 | base: x, code: PASS, sec: PASS |' "$1" "$2"; }
drow() { printf '| T1-code-%s | T1 | a.sh:1 odd | code | %s |' "$1" "$2"; }
rows() { local f=$1; shift; printf '%s\n' "$@" > "$f"; }
plan_is() { rows "$A/plan.md" "$PHEAD" "$@"; }
progress_is() { rows "$A/progress.md" "$GHEAD" "$@"; }
deferred_is() { rows "$A/deferred.md" "$DHEAD" "$@"; }
note() { printf '%s removed by owner: "%s"' "$1" "${2-drop it}"; }
removal() { rm "${A:?}/deferred.md"; progress_is "$@"; }

fresh() {
  drop_scratch "${W:?}/p"; P="$W/p"; A="$P/docs/plan/archive/F1"; mkdir -p "$A" "$P/docs/plan/items"
  local f; for f in intent architecture security; do echo "$f" > "$P/docs/plan/$f.md"; done
  rows "$A/APPROVED" 01/01/2026 abc F1 item/F1
  plan_is "$(prow T1)" "$(prow T2)"; progress_is "$(grow T1 done)" "$(grow T2 done)"
  deferred_is "$(drow 1 'fixed in T2')" "$(drow 2 'dropped by owner, msg: "no"')"
  approve
}
run() { OUT=$(CLAUDE_PROJECT_DIR="$P" bash "$CC" "$@" 2>&1); RC=$?; }
passes() {
  local want='' id; for id; do want+="REMOVED: $id"$'\n'; done
  run F1; [ "$RC" = 0 ] && [ "$OUT" = "${want}CLOSE CHECK: ok" ] || { echo "rc=$RC $OUT"; return 1; }
}
says() {
  run F1
  [ "$RC" = 1 ] || { echo "rc=$RC $OUT"; return 1; }
  local want; for want; do grep -qF -- "$want" <<<"$OUT" || { echo "no '$want' in: $OUT"; return 1; }; done
}
case_() { local name=$1; shift; fresh; eval "$1"; shift; check "$name" "$@"; }
move_link() { mv "${1:?}" "${2:?}" && ln -s "$2" "$1"; }

case_ "a closed feature passes" : passes
case_ "a feature with no deferred.md passes" 'rm "${A:?}/deferred.md"' passes
case_ "CRLF rows with odd spacing and markdown pass" 'progress_is "$(grow "**T1**" "**done**")" "$(grow T2 done)"; sed -i "s/|/  |  /2g; s/\$/\r/" "$A/plan.md" "$A/progress.md" "$A/APPROVED" "$P/docs/plan/APPROVED"; sed -i "/^|-/!s/\$/\r/" "$A/deferred.md"' passes
case_ "slice rows and notes in progress.md are not task rows" 'progress_is "$(grow T1 done)" "$(grow T2 done)" "| slice S1 | judged-fail | msg: \"x\" |" "" "repro-before: \"a | b\""' passes
case_ "fenced rows and an example row in plan.md are not tasks" 'plan_is "$(prow "(example) T9")" "$(prow T1)" "$(prow T2)" "" "\`\`\`" "$(prow T8)" "\`\`\`"' passes

for st in building built reviewing reviewed blocked ''; do
  case_ "a task in state '$st' is named" 'progress_is "$(grow T1 done)" "$(grow T2 "$st")"' says 'task T2 is ' 'not done'
done
case_ "a plan task with no row is named" 'progress_is "$(grow T1 done)"' says 'task T2 has no row'
case_ "a fix task only in progress.md counts" 'progress_is "$(grow T1 done)" "$(grow T2 done)" "$(grow S1-fix1 building)"' says 'task S1-fix1 is building'
case_ "two rows for a task are refused" 'progress_is "$(grow T1 done)" "$(grow T2 done)" "$(grow T2 done)"' says 'task T2 has more than one row'
for st in building built reviewing reviewed blocked; do
  case_ "a removal note finishes a '$st' task and lists it" 'removal "$(grow T1 done)" "$(grow T2 "$st")" "" "$(note T2)"' passes T2
done
case_ "a removal note finishes a task with no row" 'removal "$(grow T1 done)" "" "$(note T2)"' passes T2
case_ "every removed task is listed once" 'removal "$(grow T1 built)" "" "$(note T2)" "$(note T1)" "$(note T2 again)"' passes T2 T1
case_ "a CRLF note with quotes and a pipe in the words counts" 'removal "$(grow T1 done)" "" "$(note T2 "the \"a | b\" step")"$'"'"'\r'"'"'' passes T2
case_ "the quoted words are never printed" 'removal "$(grow T1 done)" "" "$(note T2 $'"'"'x\e[2Jy'"'"')"' passes T2
case_ "a finding fixed in a removed task still blocks" 'progress_is "$(grow T1 done)" "" "$(note T2)"' says 'DEFERRED BAD: T1-code-1' 'REMOVED: T2'
BADNOTES=('T2 removed by owner: ""' 'T2 removed by owner: "  "' 'T2 removed by owner: drop it' 'T2 removed by owner: "drop it'
  'T2 removed by owner: drop it"' 'T2 removed by owner:' 'T2 removed by owner "drop it"' 'T2 removed by owner: "drop it" later'
  ' T2 removed by owner: "drop it"' '- T2 removed by owner: "drop it"' 'see T2 removed by owner: "drop it"' '**T2** removed by owner: "drop it"'
  'T2  removed by owner: "drop it"' 'T2 Removed by owner: "drop it"' 'T2! removed by owner: "drop it"')
only() { run F1; [ "$RC" = 1 ] && [ "$OUT" = "CLOSE: $1" ] || { echo "rc=$RC $OUT"; return 1; }; }
for bad in "${BADNOTES[@]}"; do
  case_ "not a removal note, and not echoed: $bad" 'removal "$(grow T1 done)" "$(grow T2 building)" "" "$bad"' only 'task T2 is building, not done'
done
case_ "a mistyped id leaves the real task blocking and is listed" 'progress_is "$(grow T1 done)" "" "$(note T3)"' says 'task T2 has no row' 'REMOVED: T3'
case_ "a note for a prefix of a task id does not count" 'plan_is "$(prow T1)" "$(prow T10)"; progress_is "$(grow T10 building)" "" "$(note T1)"' says 'task T10 is building'
case_ "a note for a longer id does not count" 'plan_is "$(prow T1)" "$(prow T10)"; progress_is "$(grow T1 building)" "" "$(note T10)"' says 'task T1 is building'
case_ "a note for an id in neither file is listed and does not block" 'progress_is "$(grow T1 done)" "$(grow T2 done)" "" "$(note FIX-2)"' passes FIX-2
case_ "a removed fix task only in progress.md is finished and listed" 'progress_is "$(grow T1 done)" "$(grow T2 done)" "$(grow S1-fix1 building)" "" "$(note S1-fix1)"' passes S1-fix1
case_ "a note above the table does not count" 'rows "$A/progress.md" "$(note T2)" "$GHEAD" "$(grow T1 done)"' says 'task T2 has no row'
case_ "a note inside the table does not count" 'progress_is "$(grow T1 done)" "$(note T2)" "$(grow T2 building)"' says 'task T2 is building'
case_ "a note with no table does not count" 'rows "$A/progress.md" "$(note T1)" "$(note T2)"' says 'task T1 has no row' 'task T2 has no row'
case_ "a removed task with two rows is still refused" 'progress_is "$(grow T1 done)" "$(grow T2 building)" "$(grow T2 building)" "" "$(note T2)"' says 'task T2 has more than one row' 'REMOVED: T2'
for st in open 'planned in T1'; do
  case_ "a removed task's '$st' finding still blocks" 'progress_is "$(grow T2 done)" "" "$(note T1)"; deferred_is "$(drow 7 "$st")"' says "T1-code-7 is ${st%% *}" 'REMOVED: T1'
done
case_ "a row with no leading pipe is refused" 'progress_is "$(grow T1 done)" "$(grow T2 done)" "T3 | building | 1 | x |"' says 'progress.md line 5'
case_ "a plan row with no leading pipe is refused" 'plan_is "$(prow T1)" "$(prow T2)" "T3 | name | S1 |"' says 'plan.md line 9'
case_ "a plan row with no readable id is refused" 'plan_is "$(prow T1)" "$(prow T2)" "$(prow "T3 and T4")"' says 'plan.md line 9'
case_ "a plan with no task is refused" 'plan_is' says 'plan.md names no task'
case_ "an open code fence in plan.md is refused" 'plan_is "$(prow T1)" "\`\`\`" "$(prow T2)"' says 'code block'
case_ "an empty progress.md names every task" ': > "$A/progress.md"' says 'task T1 has no row' 'task T2 has no row'

for st in open 'planned in T2'; do
  case_ "a '$st' finding is named" 'deferred_is "$(drow 7 "$st")"' says "T1-code-7 is ${st%% *}"
done
case_ "an unknown finding status is refused" 'deferred_is "$(drow 7 Open)"' says T1-code-7
case_ "a finding fixed in a task that is not done is refused" 'deferred_is "$(drow 7 "fixed in T9")"' says T1-code-7
case_ "a finding row with no leading pipe is refused" 'deferred_is "T1-code-7 | T1 | a | code | open |"' says 'deferred.md line 3'

case_ "open findings are named even with progress.md gone" 'deferred_is "$(drow 7 open)"; rm "${A:?}/progress.md"' says 'progress.md is missing' 'T1-code-7 is open'
for f in APPROVED plan.md progress.md; do
  case_ "a missing archived $f is named" 'rm "${A:?}/${f:?}"' says "archive/F1/$f is missing"
done
for f in APPROVED plan.md progress.md deferred.md; do
  case_ "a linked archived $f is refused" 'move_link "$A/$f" "$P/$f"' says "archive/F1/$f is missing, a link" 'holds a symbolic link'
  case_ "a folder in place of $f is refused" 'rm "${A:?}/${f:?}"; mkdir "$A/$f"' says "archive/F1/$f is missing"
done
case_ "a dangling deferred.md link is refused" 'rm "${A:?}/deferred.md"; ln -s nowhere "$A/deferred.md"' says 'deferred.md is missing, a link'
case_ "any link in the archived folder is refused" 'ln -s /etc "$A/mockups"' says 'holds a symbolic link'
if permissions_bind "$W"; then
  fresh; hand_over "$P"; chmod 000 "$A/progress.md"
  OUT=$(CLAUDE_PROJECT_DIR="$P" ${UNPRIV[@]+"${UNPRIV[@]}"} bash "$CC" F1 2>&1); RC=$?
  check "an unreadable progress.md is refused" eval '[ "$RC" = 1 ] && grep -q "progress.md is missing, a link, not a regular file or unreadable" <<<"$OUT"'
  take_back "$P"
fi
case_ "a feature that was never archived is named" 'mv "${A:?}" "$P/docs/plan/items/F1"' says 'items/F1 still exists' 'archive/F1 is not a folder'
case_ "a live folder left behind is named" 'mkdir "$P/docs/plan/items/F1"' says 'items/F1 still exists'
case_ "a dangling live link is named" 'ln -s nowhere "$P/docs/plan/items/F1"' says 'items/F1 still exists'
case_ "a linked archive folder is refused" 'move_link "$A" "$P/real"' says 'archive/F1 is not a folder of its own'
for d in docs docs/plan docs/plan/archive docs/plan/items; do
  case_ "a linked $d is refused" 'move_link "$P/$d" "$P/moved"' says "$d is a symbolic link"
done
case_ "an items/ that is not a folder is refused" 'rmdir "${P:?}/docs/plan/items"; : > "$P/docs/plan/items"' says 'docs/plan/items is not a folder'
case_ "no items/ folder is fine" 'rmdir "${P:?}/docs/plan/items"' passes

for f in intent architecture security; do
  case_ "a changed $f.md makes the root marker stale" 'echo more >> "$P/docs/plan/$f.md"' says 'APPROVED does not match the shared files'
done
case_ "a missing shared file is named" 'rm "${P:?}/docs/plan/security.md"' says 'docs/plan/security.md is missing'
case_ "a missing root marker is named" 'rm "${P:?}/docs/plan/APPROVED"' says 'docs/plan/APPROVED is missing'
case_ "a linked root marker is refused" 'move_link "$P/docs/plan/APPROVED" "$P/m"' says 'docs/plan/APPROVED is missing, a link'
case_ "every reason is named, not only the first" 'progress_is "$(grow T1 built)"; deferred_is "$(drow 7 open)"; mkdir "$P/docs/plan/items/F1"; echo x >> "$P/docs/plan/intent.md"; rm "${A:?}/APPROVED"' \
  says 'task T1 is built' 'task T2 has no row' 'T1-code-7 is open' 'items/F1 still exists' 'APPROVED does not match' 'archive/F1/APPROVED is missing'

hostile_refused() {
  local id
  for id in '' . .. ../F1 F1/.. a/b 'a b' $'F1\nx' $'F1\e[2J' é '$(touch pwned)' '*'; do
    run "$id"; [ "$RC" = 1 ] && [ "$OUT" = 'CLOSE: give one item id of letters, digits, . _ or -' ] || { printf '%q rc=%s %s\n' "$id" "$RC" "$OUT"; return 1; }
  done
  run; [ "$RC" = 1 ] || return 1
  run F1 F2; [ "$RC" = 1 ]
}
case_ "a hostile, missing or second id is refused without being echoed" : hostile_refused

gen_case() {
  local i n st id
  fresh; want=(); gone=(); PL=(); GL=(); DL=(); NL=()
  n=$((1 + RANDOM % 4))
  for ((i = 1; i <= n; i++)); do
    id=T$i; PL+=("$(prow "$id")")
    pick done done done done done done done done done done done done building built reviewing reviewed absent twice; st=$PICK
    if [ $((RANDOM % 6)) = 0 ]; then
      gone+=("$id"); NL+=("$(note "$id")")
      case $st in done|twice) ;; absent) continue ;; *) GL+=("$(grow "$id" "$st")"); continue ;; esac
    elif [ $((RANDOM % 8)) = 0 ]; then pick "${BADNOTES[@]}"; NL+=("${PICK//T2/$id}")
    fi
    case $st in
      absent) want+=("task $id has no row") ;;
      twice) GL+=("$(grow "$id" done)" "$(grow "$id" done)"); want+=("task $id has more than one row") ;;
      done) GL+=("$(grow "$id" done)") ;;
      *) GL+=("$(grow "$id" "$st")"); want+=("task $id is $st") ;;
    esac
  done
  GL+=("$(grow X done)")
  if [ $((RANDOM % 8)) = 0 ]; then gone+=(Z); NL+=("$(note Z)"); fi
  if [ $((RANDOM % 6)) = 0 ]; then
    pick building built reviewed; st=$PICK; GL+=("$(grow S1-fix1 "$st")")
    if [ $((RANDOM % 2)) = 0 ]; then gone+=(S1-fix1); NL+=("$(note S1-fix1)"); else want+=("task S1-fix1 is $st"); fi
  fi
  n=$((RANDOM % 4))
  for ((i = 1; i <= n; i++)); do
    pick 'fixed in X' 'dropped by owner, msg: "no"' 'fixed in X' 'dropped by owner, msg: "no"' 'fixed in X' open 'planned in X'; st=$PICK
    DL+=("$(drow "$i" "$st")")
    case $st in open|planned*) want+=("T1-code-$i is ${st%% *}") ;; esac
  done
  write_rows
  if [ $((RANDOM % 8)) = 0 ]; then pick APPROVED plan.md progress.md; rm "${A:?}/${PICK:?}"; want+=("archive/F1/$PICK is missing"); fi
  if [ $((RANDOM % 8)) = 0 ]; then mkdir "$P/docs/plan/items/F1"; want+=('items/F1 still exists'); fi
  if [ $((RANDOM % 8)) = 0 ]; then echo x >> "$P/docs/plan/intent.md"; want+=('APPROVED does not match'); fi
}
write_rows() {
  [ ! -f "$A/plan.md" ] || plan_is ${PL[@]+"${PL[@]}"}
  [ ! -f "$A/progress.md" ] || progress_is ${GL[@]+"${GL[@]}"} "" ${NL[@]+"${NL[@]}"}
  deferred_is ${DL[@]+"${DL[@]}"}
}
expected() {
  [ ${#want[@]} != 0 ] || return 0
  if [ -f "$A/plan.md" ] && [ -f "$A/progress.md" ]; then printf '%s\n' "${want[@]}"
  else printf '%s\n' "${want[@]}" | grep -v '^task '; fi
}
listed_as_expected() {
  local got exp=''
  got=$(grep '^REMOVED: ' <<<"$OUT" | sort)
  [ ! -f "$A/plan.md" ] || [ ! -f "$A/progress.md" ] || [ ${#gone[@]} = 0 ] || exp=$(printf 'REMOVED: %s\n' "${gone[@]}" | sort)
  [ "$got" = "$exp" ]
}
shuffle() { local -n list=$1; local i j t; for ((i = ${#list[@]} - 1; i > 0; i--)); do j=$((RANDOM % (i + 1))); t=${list[i]}; list[i]=${list[j]}; list[j]=$t; done; }
reasons() { sed 's/ line [0-9]*/ line/' <<<"$OUT" | sort; }

prop_exit() {
  local c line good=0 bad=0 removed=0
  for ((c = 1; c <= 150; c++)); do
    gen_case; run F1
    listed_as_expected || { echo "case $c: wrong removed list, wanted ${gone[*]-}: $OUT"; return 1; }
    if [ ${#want[@]} = 0 ]; then [ ${#gone[@]} = 0 ] || removed=$((removed + 1)); good=$((good + 1)); [ "$RC" = 0 ] || { echo "case $c refused: $OUT"; return 1; }; continue; fi
    bad=$((bad + 1)); [ "$RC" = 1 ] || { echo "case $c rc=$RC, wanted ${want[*]}: $OUT"; return 1; }
    while IFS= read -r line; do
      [ -z "$line" ] || grep -qF -- "$line" <<<"$OUT" || { echo "case $c: no '$line' in: $OUT"; return 1; }
    done <<<"$(expected)"
  done
  echo "exit property: $good passing ($removed with a removed task) and $bad refused cases"
  [ "$good" -ge 15 ] && [ "$bad" -ge 15 ] && [ "$removed" -ge 5 ]
}
prop_order() {
  local c first rc
  for ((c = 1; c <= 50; c++)); do
    gen_case; run F1; rc=$RC; first=$(reasons)
    shuffle PL; shuffle GL; shuffle DL; shuffle NL; write_rows
    run F1
    [ "$RC" = "$rc" ] && [ "$(reasons)" = "$first" ] || { echo "case $c: $first / $OUT"; return 1; }
  done
}
prop_read_only() {
  local c before
  for ((c = 1; c <= 50; c++)); do
    gen_case; before=$(tree_of "$P"); run F1
    [ "$(tree_of "$P")" = "$before" ] || { echo "case $c changed the project: $OUT"; return 1; }
  done
}
seed_rng 20261225
check "property: exit 0 exactly when every condition holds, and each bad part is named (150 cases)" prop_exit
check "property: row order never matters (50 cases)" prop_order
check "property: a run changes no file (50 cases)" prop_read_only

echo "close feature: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
