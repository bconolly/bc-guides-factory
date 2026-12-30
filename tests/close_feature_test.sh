#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CC="$ROOT/template/.claude/skills/close-feature/close-check.sh"
APPROVAL="$ROOT/template/.claude/skills/plan-approval/SKILL.md"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1
W=$(mktemp -d); trap 'drop_scratch "$W"' EXIT
own_git_env

APPROVE=$(skill_cmd "$APPROVAL" "$ROOT_AT")
check "plan-approval documents one command for the root marker" test "$(grep -c . <<<"$APPROVE")" = 1
approve() { (cd "$P" && eval "$APPROVE"); }
ITEM_APPROVE=$(grep -o "printf '%s\\\\n%s\\\\n%s\\\\n%s\\\\n' [^\`]*> docs/plan/items/<id>/APPROVED" "$APPROVAL")
check "plan-approval documents one command for an item marker" test "$(grep -c . <<<"$ITEM_APPROVE")" = 1
approve_item() { local cmd=${ITEM_APPROVE//items\/<id>/$1}; cmd=${cmd//<id>/$2}; (cd "$P" && b=item/$2 && eval "$cmd"); }
sign() { approve_item archive/F1 "${sign_id:-F1}"; }

drow() { printf '| T1-code-%s | T1 | a.sh:1 odd | code | %s |' "$1" "$2"; }
rows() { local f=$1; shift; printf '%s\n' "$@" > "$f"; }
plan_is() {
  rows "$A/plan.md" "$PHEAD" "$@"
  [ ! -f "$A/APPROVED" ] || [ -L "$A/APPROVED" ] || sign
  [ -z "${drift:-}" ] || echo drift >> "$A/plan.md"
}
progress_is() { rows "$A/progress.md" "$GHEAD" "$@" ${design[@]+"${design[@]}"}; }
deferred_is() { rows "$A/deferred.md" "${dhead-$DHEAD}" "$@"; }
note() { printf '%s removed by owner: "%s"' "$1" "${2-drop it}"; }
removal() { deferred_is; progress_is "$@"; }

fresh() {
  drop_scratch "${W:?}/p"; P="$W/p"; A="$P/docs/plan/archive/F1"; mkdir -p "$A" "$P/docs/plan/items"
  local f; for f in intent architecture security; do echo "$f" > "$P/docs/plan/$f.md"; done
  cl_install "$P"
  sign_id=; drift=; unset dhead; design=('' "$DESIGN_LINE"); : > "$A/APPROVED"
  plan_is "$(prow T1)" "$(prow T2)"; progress_is "$(grow T1 done)" "$(grow T2 done)"
  deferred_is "$(drow 1 'fixed in T2')" "$(drow 2 'dropped by owner, msg: "no"')"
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
case_ "a feature with no deferred.md is refused" 'rm "${A:?}/deferred.md"' says 'archive/F1/deferred.md is missing'
case_ "CRLF rows with odd spacing and markdown pass" 'progress_is "$(grow "**T1**" "**done**")" "$(grow T2 done)"; sed -i "s/|/  |  /2g; s/\$/\r/" "$A/plan.md" "$A/progress.md"; sign; sed -i "s/\$/\r/" "$A/APPROVED"; sed -i "/^|-/!s/\$/\r/" "$A/deferred.md"' passes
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
case_ "any link in the archived folder is refused and named" 'ln -s /etc "$A/mockups"' says 'holds a symbolic link at docs/plan/archive/F1/mockups'
unlisted_refused() {
  fresh; mkdir -p "$W/fake" && printf '#!/bin/sh\nexit 1\n' > "$W/fake/find" && chmod +x "$W/fake/find" || return 1
  OUT=$(CLAUDE_PROJECT_DIR="$P" PATH="$W/fake:$PATH" bash "$CC" F1 2>&1); RC=$?
  [ "$RC" = 1 ] && grep -qx 'CLOSE: docs/plan/archive/F1 cannot be listed' <<<"$OUT" || { echo "rc=$RC $OUT"; return 1; }
}
check "an archived folder that cannot be listed is refused" unlisted_refused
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
  case_ "a changed $f.md makes no difference to the close check" 'echo more >> "$P/docs/plan/$f.md"' passes
  case_ "a missing shared $f.md is named" 'rm "${P:?}/docs/plan/${f:?}.md"' says "docs/plan/$f.md is missing"
  case_ "a linked shared $f.md is refused" 'move_link "$P/docs/plan/$f.md" "$P/m"' says "docs/plan/$f.md is missing, a link"
done
for edit in ': the root marker is absent' 'echo junk > "$P/docs/plan/APPROVED"' 'printf "x\0\n" > "$P/docs/plan/APPROVED"' 'ln -s nowhere "$P/docs/plan/APPROVED"'; do
  case_ "the root marker is not read: $edit" "$edit" passes
done
NONE='archive/F1/progress.md has no design accepted line: ask the owner about the shared design changes'
TWICE='archive/F1/progress.md has more than one design accepted line'
EMPTY='archive/F1/progress.md has a design accepted line with no words'
BADLINE='archive/F1/progress.md has a design accepted line that is not'
case_ "a missing design accepted line is named in full" 'design=(); progress_is "$(grow T1 done)" "$(grow T2 done)"' only "docs/plan/$NONE"
case_ "two design accepted lines are refused" 'design+=("$DESIGN_LINE"); progress_is "$(grow T1 done)" "$(grow T2 done)"' says "$TWICE"
case_ "a design accepted line with no words is refused" 'design=("design accepted, 30/12/2026: \" \""); progress_is "$(grow T1 done)" "$(grow T2 done)"' says "$EMPTY"
case_ "a malformed design accepted line is refused and not echoed" 'design=("design accepted: \"zebra\""); progress_is "$(grow T1 done)" "$(grow T2 done)"' \
  only "docs/plan/$BADLINE 'design accepted, <dd/mm/yyyy>: \"<words>\"'"
case_ "every reason is named, not only the first" 'design=(); progress_is "$(grow T1 built)"; deferred_is "$(drow 7 open)"; mkdir "$P/docs/plan/items/F1"; rm "${P:?}/docs/plan/intent.md" "${A:?}/APPROVED"' \
  says 'task T1 is built' 'task T2 has no row' 'T1-code-7 is open' 'items/F1 still exists' 'docs/plan/intent.md is missing' 'archive/F1/APPROVED is missing' "$NONE"

starved() { OUT=$(trap '' XFSZ; ulimit -f 0; CLAUDE_PROJECT_DIR="$P" BASH_COMPAT=50 bash "$CC" F1 2>&1); RC=$?; }
starved_refuses() { starved; [ "$RC" = 1 ] && grep -q 'T2 is building' <<<"$OUT" && grep -q 'T1-code-7 is open' <<<"$OUT" || { echo "rc=$RC $OUT"; return 1; }; }
starved_passes() { starved; [ "$RC" = 0 ] && [ "$OUT" = 'CLOSE CHECK: ok' ] || { echo "rc=$RC $OUT"; return 1; }; }
case_ "no temporary file can be written: a broken record is still refused" 'progress_is "$(grow T1 done)" "$(grow T2 building)"; deferred_is "$(drow 7 open)"' starved_refuses
case_ "no temporary file can be written: a good record still passes" : starved_passes
check "the script has no here-string, heredoc or process substitution" eval '! grep -qE "<<|<\(" "$CC"'
silent_awk() {
  mkdir -p "$W/bin"; printf '#!/bin/sh\nexit 0\n' > "$W/bin/awk"; chmod +x "$W/bin/awk"
  local PATH="$W/bin:$PATH"; says 'the task check did not finish' 'the finding check did not finish'
}
case_ "a check that prints nothing is not a pass" : silent_awk
broken_tr() {
  mkdir -p "$W/badtr"; printf '#!/bin/sh\nexit 1\n' > "$W/badtr/tr"; chmod +x "$W/badtr/tr"
  local PATH="$W/badtr:$PATH"; says 'archive/F1/progress.md holds a NUL byte'
}
case_ "a byte scan that cannot run is not a pass" : broken_tr

case_ "an empty deferred.md is refused" ': > "$A/deferred.md"' says 'deferred.md has no table header'
case_ "a deferred.md with no header is refused" 'dhead=; deferred_is' says 'deferred.md has no table header'
case_ "a UTF-16 deferred.md is refused" 'deferred_is "$(drow 7 open)"; sed -i "s/./&\x00/g" "$A/deferred.md"' says 'deferred.md holds a NUL byte' 'no table header'
case_ "a deferred.md with CR-only line ends is refused" 'deferred_is "$(drow 7 open)"; tr "\n" "\r" < "$A/deferred.md" > "$P/x"; cp "$P/x" "$A/deferred.md"' says 'deferred.md holds a NUL byte or a CR inside a line' 'no table header'

NBSP=$'\xc2\xa0'; BOM=$'\xef\xbb\xbf'
STRAY=('T1 code 7 | T1 | a | code | open |' '> | T9 | building | 1 | x |' "$NBSP| T9 | building | 1 | x |"
  "$BOM| T9 | building | 1 | x |" 'S1 fix1 | building | 1 | x |' 'repro: "a | b"' 'T2 removed by owner: "" | x')
for line in "${STRAY[@]}"; do
  case_ "a stray deferred.md line is refused: $line" 'deferred_is "$line"' says 'deferred.md line 3 holds | but does not start with it'
  case_ "a stray progress.md line is refused: $line" 'progress_is "$(grow T1 done)" "$(grow T2 done)" "" "$line"' says 'progress.md line 6 holds | but does not start with it'
done
case_ "repro lines and removal notes may hold a pipe" 'removal "$(grow T1 done)" "" "repro-before: \"a | b\"" "repro-after: \"c | d\"" "$(note T2 "e | f")"' passes T2
for f in APPROVED plan.md progress.md deferred.md; do
  case_ "a NUL byte in $f is refused" 'printf "x\0\n" >> "$A/$f"' says "archive/F1/$f holds a NUL byte"
  case_ "a CR inside a line of $f is refused" 'printf "x\ry\n" >> "$A/$f"' says "archive/F1/$f holds a NUL byte or a CR inside a line"
done
unhashed() {
  fresh; mkdir "$W/fakegit"
  fake_git "$W/fakegit" '*--stdin*' || return 1
  PATH="$W/fakegit:$PATH" passes; local rc=$?; rm -r "${W:?}/fakegit"; return "$rc"
}
check "the close check computes no hash of the shared files" unhashed

UNSIGNED='archive/F1/APPROVED does not match'
case_ "a task deleted from the plan after approval is noticed" 'rows "$A/plan.md" "$PHEAD" "$(prow T1)"' says "$UNSIGNED"
case_ "a marker for another id is refused" 'sign_id=F2; sign' says "$UNSIGNED"
case_ "a marker with no hash is refused" 'rows "$A/APPROVED" 01/01/2026' says "$UNSIGNED"
case_ "an approval of the changed plan passes" 'removal "$(grow T1 done)" "" "$(note T2)"; plan_is "$(prow T1)"' passes T2

reader_needed() {
  local k d say='CLOSE: cannot load build-slice/plan-slices.sh'
  fresh
  for k in whole missing broken empty inherited; do
    d="$W/reader-$k"; mkdir -p "$d/hooks" "$d/skills/close-feature" "$d/skills/build-slice" &&
      cp "$CC" "$d/skills/close-feature/" && cp "$ROOT/template/.claude/hooks/item-dir.sh" "$d/hooks/" &&
      cp "$ROOT/template/.claude/skills/build-slice/check-deferred.sh" "$d/skills/build-slice/" || return 1
    case $k in
      whole) cp "$ROOT/template/.claude/skills/build-slice/plan-slices.sh" "$d/skills/build-slice/" ;;
      broken) printf "IS_ID_AWK='x'\nf() {\n" > "$d/skills/build-slice/plan-slices.sh" ;;
      empty) : > "$d/skills/build-slice/plan-slices.sh" ;;
    esac
    OUT=$(IS_ID_AWK=$([ "$k" != inherited ] || echo x) CLAUDE_PROJECT_DIR="$P" bash "$d/skills/close-feature/close-check.sh" F1 2>&1); RC=$?
    if [ "$k" = whole ]; then [ "$RC" = 0 ] && [ "$OUT" = 'CLOSE CHECK: ok' ]; else [ "$RC" = 1 ] && [ "$OUT" = "$say" ]; fi || { echo "$k: rc=$RC $OUT"; return 1; }
  done
}
check "the close check refuses to run without the shared id rule" reader_needed

GATE="$ROOT/template/.claude/hooks/plan-gate.sh"
both() {
  local want=$1 out gate=1
  out=$(printf '{"tool_input":{"file_path":"%s/src/a.rs"}}' "$P" | CLAUDE_PROJECT_DIR="$P" bash "$GATE")
  [ -n "$out" ] || gate=0
  run F1
  [ "$gate" = 0 ] && [ "$RC" = "$want" ] || { echo "wanted close=$want and an open gate, gate=$gate close=$RC: $out $OUT"; return 1; }
}
gated() {
  local name=$1 want=$2 edit=$3 m
  fresh; git init -q -b item/F2 "$P"; mkdir "$P/docs/plan/items/F2"; cp "$A/plan.md" "$P/docs/plan/items/F2/"; approve_item items/F2 F2
  approve; m="$P/docs/plan/APPROVED"; eval "$edit"
  check "the gate stays open and the close check ignores a root marker $name" both "$want"
}
gated "as approved" 0 :
gated "with CRLF line ends" 0 'sed -i "s/\$/\r/" "$m"'
gated "with spaces and tabs around the hash" 0 'sed -i "2s/.*/ \t&  /" "$m"'
gated "with another hash" 0 'sed -i "2s/.*/abc/" "$m"'
gated "with the hash in upper case" 0 'sed -i "2s/.*/\U&/" "$m"'
gated "with the hash on line 1" 0 'sed -i 1d "$m"'
gated "with no line 2" 0 'sed -i 2d "$m"'
gated "older than a shared file" 0 'echo more >> "$P/docs/plan/security.md"'
gated "that is a link" 0 'move_link "$m" "$P/m"'
gated "that is missing" 0 'rm "$m"'

for word in state status; do
  case_ "a task row whose state is '$word' is not a header" 'progress_is "$(grow T1 done)" "$(grow T2 done)" "$(grow T9 "$word")"' says "task T9 is $word, not done"
done
case_ "a first row that only has a header's state is not a header" 'rows "$A/progress.md" "$(grow T9 state)" "$(grow T1 done)" "$(grow T2 done)"' says 'task T9 is state, not done'
case_ "the harness header spellings are skipped" 'rows "$A/progress.md" "| Task | Status | Turn | Verdicts |" "|---|---|---|---|" "$(grow T1 done)" "$(grow T2 done)" "" "$DESIGN_LINE"' passes

hostile_refused() {
  local id
  for id in '' . .. ../F1 F1/.. a/b 'a b' $'F1\nx' $'F1\e[2J' é '$(touch pwned)' '*' --root; do
    run "$id"; [ "$RC" = 1 ] && [ "$OUT" = 'CLOSE: give one item id of letters, digits, . _ or -, not starting with -' ] || { printf '%q rc=%s %s\n' "$id" "$RC" "$OUT"; return 1; }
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
    pick done done done done done done done done done done done done building built reviewing reviewed absent twice state; st=$PICK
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
  if rarely; then pick "${STRAY[@]}"; GL+=("$PICK"); want+=('progress.md line'); fi
  if rarely; then pick "${STRAY[@]}"; DL+=("$PICK"); want+=('deferred.md line'); fi
  if rarely; then dhead=; want+=('deferred.md has no table header'); fi
  if [ $((RANDOM % 8)) = 0 ]; then design=(); want+=('has no design accepted line'); fi
  if rarely; then drift=1; want+=("$UNSIGNED"); elif rarely; then sign_id=F2; want+=("$UNSIGNED"); fi
  write_rows
  if rarely; then pick progress.md deferred.md; printf 'x\0\n' >> "$A/$PICK"; want+=("$PICK holds a NUL byte"); fi
  if [ $((RANDOM % 8)) = 0 ]; then pick APPROVED plan.md progress.md deferred.md; rm "${A:?}/${PICK:?}"; want+=("archive/F1/$PICK is missing"); fi
  if [ $((RANDOM % 8)) = 0 ]; then mkdir "$P/docs/plan/items/F1"; want+=('items/F1 still exists'); fi
}
write_rows() {
  [ ! -f "$A/plan.md" ] || plan_is ${PL[@]+"${PL[@]}"}
  [ ! -f "$A/progress.md" ] || progress_is ${GL[@]+"${GL[@]}"} "" ${NL[@]+"${NL[@]}"}
  [ ! -f "$A/deferred.md" ] || deferred_is ${DL[@]+"${DL[@]}"}
}
write_rows_again() {
  local f nul=()
  for f in progress.md deferred.md; do ! grep -qs '^x' "$A/$f" || nul+=("$f"); done
  write_rows
  for f in ${nul[@]+"${nul[@]}"}; do printf 'x\0\n' >> "$A/$f"; done
}
rarely() { [ $((RANDOM % 30)) = 0 ]; }
expected() {
  local drop='^$'
  [ ${#want[@]} != 0 ] || return 0
  [ -f "$A/progress.md" ] && [ -f "$A/plan.md" ] || drop+='|^task |^progress\.md line'
  [ -f "$A/progress.md" ] || drop+='|^progress\.md holds|design accepted'
  [ -f "$A/deferred.md" ] || drop+='|^deferred\.md|^T1-code'
  [ -f "$A/plan.md" ] && [ -f "$A/APPROVED" ] || drop+='|F1/APPROVED does not match'
  printf '%s\n' "${want[@]}" | grep -vE -- "$drop"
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
    shuffle PL; shuffle GL; shuffle DL; shuffle NL; write_rows_again
    if [ $((c % 2)) = 0 ]; then starved; else run F1; fi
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
design_words() {
  local n=$((RANDOM % 8)) i; WORDS=''
  for ((i = 0; i < n; i++)); do pick "$@"; WORDS+=$PICK; done
}
design_line() {
  local date head tail
  printf -v date '%02d/%02d/%04d' $((1 + RANDOM % 28)) $((1 + RANDOM % 12)) $((2000 + RANDOM % 100))
  head="design accepted, $date: "
  pick '' '' ' ' $'\t' $'\r'; tail=$PICK
  design_words a Z 9 ' ' . , : "'" '"' '*' '$' é 'design accepted'
  pick yes ok 1 é; WORDS=${WORDS:0:RANDOM % (${#WORDS} + 1)}$PICK$WORDS
  case $1 in
    good) LINE="$head\"$WORDS\"$tail" ;;
    empty) design_words ' ' $'\t' '"'; LINE="$head\"$WORDS\"$tail" ;;
    bad) pick "design accepted: \"$WORDS\"" "design accepted $date: \"$WORDS\"" "design accepted, $date \"$WORDS\"" \
          "design accepted, ${date:1}: \"$WORDS\"" "design accepted, ${date:0:8}: \"$WORDS\"" "design accepted, ${date//\//-}: \"$WORDS\"" \
          "${head}${WORDS//\"/}" "${head}\"${WORDS//\"/}" "${head}${WORDS//\"/}\"" "${head}\"" "${head}\"$WORDS\" later" "$head" 'design accepted'; LINE=$PICK ;;
    *) pick " $head\"$WORDS\"" "- $head\"$WORDS\"" "Design accepted, $date: \"$WORDS\"" "see $head\"$WORDS\"" \
          "overlap F2 go ahead, $date: \"$WORDS\"" 'a note' ''; LINE=$PICK ;;
  esac
}
prop_design() {
  local c i n kind count only_kind want passed=0 refused=0
  fresh
  for ((c = 1; c <= 200; c++)); do
    design=(); count=0; only_kind=; pick 0 1 1 1 2 3; n=$PICK
    for ((i = 0; i < n; i++)); do
      pick good good good empty bad other; kind=$PICK; design_line "$kind"; design+=("$LINE")
      [ "$kind" = other ] || { count=$((count + 1)); only_kind=$kind; }
    done
    case $count:$only_kind in
      1:good) want= ;; 1:empty) want=$EMPTY ;; 1:bad) want=$BADLINE ;; 0:*) want=$NONE ;; *) want=$TWICE ;;
    esac
    progress_is "$(grow T1 done)" "$(grow T2 done)" ""; run F1
    if [ -z "$want" ]; then
      passed=$((passed + 1)); [ "$RC" = 0 ] && [ "$OUT" = 'CLOSE CHECK: ok' ]
    else
      refused=$((refused + 1)); [ "$RC" = 1 ] && [ "$(grep -c . <<<"$OUT")" = 1 ] && grep -qF -- "$want" <<<"$OUT"
    fi || { printf 'case %s rc=%s %s:' "$c" "$RC" "$OUT"; printf ' [%q]' ${design[@]+"${design[@]}"}; echo; return 1; }
  done
  echo "design line property: $passed passing and $refused refused cases"
  [ "$passed" -ge 30 ] && [ "$refused" -ge 60 ]
}
seed_rng 20261230
check "property: the close check passes exactly when one well-formed design accepted line with words is there (200 cases)" prop_design
seed_rng 20261225
check "property: exit 0 exactly when every condition holds, and each bad part is named (150 cases)" prop_exit
check "property: row order and a zero file-size limit never change the result (50 cases)" prop_order
check "property: a run changes no file (50 cases)" prop_read_only

echo "close feature: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
