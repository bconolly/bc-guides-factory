#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LINT="${FSM_LINT:-$ROOT/scripts/fsm/lint.py}"
TABLE="$ROOT/docs/machines/task.json"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
lint() { python3 -I "$LINT" "$1" >"$W/out" 2>&1; }
fails_with() { local f="$1" want="$2"; lint "$f"; local rc=$?; [ "$rc" = 1 ] && grep -q "$want" "$W/out"; }
mutate() { jq -c "$1" "$TABLE" >"$W/m.json"; echo "$W/m.json"; }
usage_rc() { python3 -I "$LINT" >/dev/null 2>&1; [ $? = 2 ]; }

check "the shipped table lints clean with the summary line" bash -c 'python3 -I "$1" "$2" | grep -qx "ok: 5 states, 10 events, no unreachable state, no dead end, no ambiguity"' _ "$LINT" "$TABLE"
check "an unreachable state fails" fails_with "$(mutate '.states += ["lost"] | .terminal += ["lost"]')" "unreachable state 'lost'"
check "a dead end that is not terminal fails" fails_with "$(mutate '.terminal = []')" "dead end: 'done'"
check "two transitions for one state and event fail" fails_with "$(mutate '.events += [.events[0] | .to = "done"]')" "ambiguous"
check "an unknown role fails" fails_with "$(mutate '.events[0].roles += ["intruder"]')" "unknown role 'intruder'"
check "an unknown state fails" fails_with "$(mutate '.events[0].to = "nowhere"')" "unknown state 'nowhere'"
check "a missing target fails the schema" fails_with "$(mutate 'del(.events[0].to)')" "missing keys"
check "an owner-only event open to another role fails" fails_with "$(mutate '.events[1].roles += ["developer"]')" "owner_only"
check "a state name ending in a newline fails" fails_with "$(mutate '.states[0] += "\n" | .initial = .states[0]')" "valid names"
check "an event name ending in a newline fails" fails_with "$(mutate '.events[0].event += "\n"')" "event must be a valid name"
check "roles [owner] with owner_only false fails" fails_with "$(mutate '.events[1].owner_only = false')" "owner_only"
check "a terminal state with an outgoing event fails" fails_with "$(mutate '.events += [{from:"done",event:"reopen",to:"building",roles:["owner"],owner_only:true,guards:[]}]')" "terminal state 'done'"
check "an owner_only that is not a boolean fails" fails_with "$(mutate '.events[0].owner_only = "yes"')" "owner_only must be true or false"
check "an unknown event key fails" fails_with "$(mutate '.events[0].extra = 1')" "unexpected keys"
printf '{"machine": ' >"$W/bad.json"
check "malformed JSON fails" fails_with "$W/bad.json" "cannot read table"
python3 -c 'print("[" * 200000)' >"$W/deep.json"
check "deeply nested input fails cleanly without a traceback" bash -c 'out=$(python3 -I "$1" "$2" 2>&1); [ $? = 1 ] && grep -q "cannot read table" <<<"$out" && ! grep -q Traceback <<<"$out"' _ "$LINT" "$W/deep.json"
printf '{"machine":"a","machine":"b"}' >"$W/dup.json"
check "a duplicate JSON key fails" fails_with "$W/dup.json" "duplicate JSON key"
check "a missing file fails" fails_with "$W/none.json" "cannot read table"
check "no argument is a usage error" usage_rc
printf '{"machine":"x","initial":"__import__(\\"os\\").system(\\"touch %s/PWNED\\")","states":[],"terminal":[],"roles":[],"events":[]}' "$W" >"$W/code.json"
check "input is never evaluated as code" bash -c 'python3 -I "$1" "$2" >/dev/null; [ ! -e "$3/PWNED" ]' _ "$LINT" "$W/code.json" "$W"

SEED=${FSM_SEED:-$RANDOM$RANDOM}; RANDOM=$SEED; cases=0; bad=0
n=$(jq '.events | length' "$TABLE")
for i in $(seq 0 $((n - 1))); do
  role="r$RANDOM"; orphan="orphan$RANDOM"
  for m in "del(.events[$i].to)" \
           ".events += [.events[$i]]" \
           ".events[$i].roles += [\"$role\"]" \
           ".states += [\"$orphan\"] | .terminal += [\"$orphan\"]" \
           ".events += [{from:\"done\",event:\"e$RANDOM\",to:\"building\",roles:[\"owner\"],owner_only:true,guards:[]}]" \
           ".events[$i].roles -= [\"owner\"]" \
           ".events[$i].owner_only = \"yes\"" \
           ".events[$i].owner_only |= not" \
           ".events[$i].x$RANDOM = 1" \
           ".events[$i].event += \"\\n\"" \
           ".states[0] += \"\\n\" | .initial = .states[0]"; do
    cases=$((cases+1))
    lint "$(mutate "$m")" && { bad=$((bad+1)); echo "mutation passed lint: $m"; }
  done
done
lint "$TABLE" || bad=$((bad+1))
echo "property seed: $SEED (replay with FSM_SEED=$SEED)"
check "property ($cases cases, seed $SEED): the shipped table lints clean and every single mutation fails" [ "$bad" = 0 ]


FSM="${FSM_SH:-$ROOT/scripts/fsm/fsm.sh}"
export FSM_DB="$W/db/fsm.db"
H=$(printf 'a%.0s' {1..40}); H2=$(printf 'b%.0s' {1..40})
task() { "$FSM" transition task "$@"; }
REG=(T1 T2 T3 T4 T5 T6 T7 T8 T9 N1 N2 N3 N4 N5 C1 G1 P1 P2 W0 W1 W2 TL TM TN V1 V2 V3 V4 V5 Q1)
fresh() { rm -rf "$W/db"; "$FSM" init >/dev/null; local i; for i in "${REG[@]}"; do "$FSM" add task "$i" >/dev/null; done; }
dump() { [ -e "$FSM_DB" ] && python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); [print(r) for t in ("state","history") for r in c.execute("select * from "+t+" order by 1,2")]' "$FSM_DB" 2>/dev/null; return 0; }
refuses() { local b a rc; b=$(dump); "$FSM" "$@" >"$W/out" 2>&1; rc=$?; a=$(dump); [ $rc = 1 ] && grep -q '^refused:' "$W/out" && [ "$a" = "$b" ]; }
refuses_with() { local want="$1"; shift; refuses "$@" && grep -q "$want" "$W/out"; }
accepts() { "$FSM" "$@" >"$W/out" 2>&1; }
reviews() { task "$1" code_returned --role code-reviewer --attr code="$2" --attr head=$H && task "$1" security_returned --role security-reviewer --attr sec="$3" --attr head=$H && task "$1" reviewers_done --role developer --attr head=$H; }
to_reviewed() {
  task "$1" developer_returned --role developer --attr base=$H --attr turn=1 &&
  task "$1" reviewers_called --role developer &&
  reviews "$1" "$2" "$3"
} >/dev/null
review_cycle() { task "$1" "$2" --role "$3" --attr base=$H "${@:4}" && task "$1" reviewers_called --role developer && reviews "$1" CHANGES PASS; } >/dev/null
three_loops() { local k; for k in 1 2 3; do review_cycle "$1" developer_returned developer && task "$1" changes --role developer || return 1; done; } >/dev/null
legal_path() {
  task T1 developer_returned --role developer --attr base=$H --attr turn=1 &&
  task T1 reviewers_called --role developer &&
  reviews T1 PASS PASS &&
  task T1 both_pass --role developer --attr head=$H --note "all green"
}

fresh
legal=$(legal_path)
o=${#REG[@]}
check "a legal path runs building to done with a numbered history after the registrations" [ "$legal" = "task T1: building -> built (history #$((o+1)))
task T1: built -> reviewing (history #$((o+2)))
task T1: reviewing -> reviewing (history #$((o+3)))
task T1: reviewing -> reviewing (history #$((o+4)))
task T1: reviewing -> reviewed (history #$((o+5)))
task T1: reviewed -> done (history #$((o+6)))" ]
check "a finished item accepts no further event" refuses_with "not allowed from state 'done'" transition task T1 changes --role owner --attr turn=1
fresh
check "an event that is not allowed from the current state is refused" refuses_with "not allowed from state 'building'" transition task T1 reviewers_called --role developer
check "a role the table does not allow for the event is refused" refuses_with "may not fire" transition task T1 developer_returned --role judge --attr base=$H --attr turn=1
check "an owner-only event fired by the developer is refused" refuses_with "may not fire" transition task T1 developer_returned_turn4 --role developer --attr base=$H --attr turn=4 --attr quote=ok
to_reviewed T2 PASS PASS
check "owner_accepted by the developer is refused" refuses_with "may not fire" transition task T2 owner_accepted --role developer --attr quote=ok
check "owner_accepted by the owner with a quote is accepted" accepts transition task T2 owner_accepted --role owner --attr quote="approved by owner"
check "an unknown machine is refused" refuses_with "unknown machine" transition nope T1 x --role owner
check "an unknown event is refused" refuses_with "not allowed" transition task T1 nonexistent --role owner
check "an unknown role is refused" refuses_with "may not fire" transition task T1 developer_returned --role intruder --attr base=$H --attr turn=1
check "guard base_is_40_hex refuses a missing base" refuses_with "guard not met" transition task T3 developer_returned --role developer --attr turn=1
three_loops TL; three_loops TM
check "guard turn_at_most_4_or_owner_quote refuses the fourth developer return for the developer" refuses_with "guard not met" transition task TL developer_returned --role developer --attr base=$H
check "guard turn_at_most_4_or_owner_quote lets the owner pass with a quote" accepts transition task TL developer_returned --role owner --attr base=$H --attr quote=go
check "guard turn_is_4 refuses the turn-4 event before turn 4" refuses_with "turn_is_4" transition task T4 developer_returned_turn4 --role owner --attr base=$H --attr quote=go
check "guard owner_quote refuses a missing quote" refuses_with "owner_quote" transition task T4 developer_returned_turn4 --role owner --attr base=$H
check "the turn-4 event at the counted turn 4 with a quote is accepted" accepts transition task TM developer_returned_turn4 --role owner --attr base=$H --attr quote=go
task T5 developer_returned --role developer --attr base=$H --attr turn=1 >/dev/null; task T5 reviewers_called --role developer >/dev/null
check "a code-reviewer records only its own verdict and the item stays in reviewing" accepts transition task T5 code_returned --role code-reviewer --attr code=PASS --attr head=$H
check "the first reviewer's call alone leaves the item in reviewing" bash -c 'grep -q "reviewing -> reviewing" "$1"' _ "$W/out"
check "guard both_verdicts_recorded refuses reviewers_done with a missing sec verdict" refuses_with "both_verdicts_recorded" transition task T5 reviewers_done --role developer --attr head=$H
check "guard head_is_40_hex refuses reviewers_done without a head" refuses_with "head_is_40_hex" transition task T5 reviewers_done --role developer
check "a security-reviewer records only its own verdict" accepts transition task T5 security_returned --role security-reviewer --attr sec=PASS --attr head=$H
check "reviewers_done is refused to a reviewer role" refuses_with "may not fire" transition task T5 reviewers_done --role code-reviewer --attr head=$H
check "reviewers_done is refused when the given head differs from the recorded heads" refuses_with "both_verdicts_recorded" transition task T5 reviewers_done --role developer --attr head=$H2
check "reviewers_done takes head only, so a verdict on it is refused" refuses_with "not accepted" transition task T5 reviewers_done --role owner --attr head=$H --attr code=PASS
check "reviewers_done with both verdicts and equal heads moves to reviewed" accepts transition task T5 reviewers_done --role developer --attr head=$H
task T9 developer_returned --role developer --attr base=$H >/dev/null; task T9 reviewers_called --role developer >/dev/null
check "a code-reviewer cannot send sec" refuses_with "not accepted" transition task T9 code_returned --role code-reviewer --attr sec=PASS --attr head=$H
check "an owner without a code verdict on code_returned is refused" refuses_with "code_verdict_given" transition task T9 code_returned --role owner --attr head=$H
check "a code verdict without a head is refused" refuses_with "head_is_40_hex" transition task T9 code_returned --role code-reviewer --attr code=PASS
check "a security-reviewer cannot fire code_returned" refuses_with "may not fire" transition task T9 code_returned --role security-reviewer --attr code=PASS --attr head=$H
task T9 code_returned --role code-reviewer --attr code=PASS --attr head=$H >/dev/null; task T9 security_returned --role security-reviewer --attr sec=PASS --attr head=$H2 >/dev/null
check "reviewers_done is refused when the two recorded heads differ" refuses_with "both_verdicts_recorded" transition task T9 reviewers_done --role developer --attr head=$H
check "a reviewer may re-record its own verdict and head, then reviewers_done passes" bash -c '"$@" >/dev/null && "$1" transition task T9 reviewers_done --role developer --attr head='"$H2"' >/dev/null' _ "$FSM" transition task T9 code_returned --role code-reviewer --attr code=CHANGES --attr head=$H2
to_reviewed T6 CHANGES PASS; to_reviewed T7 PASS CHANGES; to_reviewed T8 PASS PASS
check "guard code_pass refuses a CHANGES code verdict" refuses_with "code_pass" transition task T6 both_pass --role developer --attr head=$H
check "guard sec_pass refuses a CHANGES sec verdict" refuses_with "sec_pass" transition task T7 both_pass --role developer --attr head=$H
check "guard head_unchanged refuses a different head" refuses_with "head_unchanged" transition task T8 both_pass --role developer --attr head=$H2
check "guard head_unchanged refuses a missing head" refuses_with "head_unchanged" transition task T8 both_pass --role developer
check "changes with the counted turn 1 returns the item to building" bash -c '"$@" | grep -q "^task T6: reviewed -> building (history #"' _ "$FSM" transition task T6 changes --role developer --attr turn=1

BAD=("'; DROP TABLE history;--" '$(touch '"$W"'/PWNED)' '`touch '"$W"'/PWNED`' '../x' $'a\nb' $'a\x1bb' 'a b' 'a|b' 'a&b' 'a"b' 'a\b')
inj_ok=1
for s in "${BAD[@]}"; do
  refuses transition "$s" T1 developer_returned --role developer || inj_ok=0
  refuses transition task "$s" developer_returned --role developer --attr base=$H --attr turn=1 || inj_ok=0
  refuses transition task T1 "$s" --role developer || inj_ok=0
  refuses transition task T1 developer_returned --role "$s" --attr base=$H --attr turn=1 || inj_ok=0
  refuses transition task T1 developer_returned --role developer --attr base="$s" --attr turn=1 || inj_ok=0
  refuses transition task T1 developer_returned --role developer --attr "$s=1" || inj_ok=0
done
check "injection strings in machine, id, event, role and attr are refused with no change" [ "$inj_ok" = 1 ]
note_ok=1
for s in $'a\nb' $'a\x1bb' $'a\tb' $'a\rb' $'a\x7fb' 'caf'$'\xc3\xa9'; do
  refuses transition task N1 developer_returned --role developer --attr base=$H --attr turn=1 --note "$s" || note_ok=0
done
check "control characters and non-ASCII in a note are refused" [ "$note_ok" = 1 ]
check "an injection-looking note is stored as plain data and nothing runs" bash -c '"$@" --note "x'"'"'; DROP TABLE history;-- \$(touch $0/PWNED)" >/dev/null && [ ! -e "$0/PWNED" ] && python3 -I -c "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); assert c.execute(\"select count(*) from history where note like \\\"%DROP TABLE%\\\"\").fetchone()[0]==1" "$FSM_DB"' "$W" "$FSM" transition task N2 developer_returned --role developer --attr base=$H --attr turn=1
tok_ok=1
for s in ghp_abcdefghijklmnop sk-abcdef123456 AKIAABCDEFGH "Bearer abc" "https://x.example/a?X-Amz-Signature=1" "$H" "$(printf 'a %.0s' {1..101})" "xoxb-123-456"; do
  refuses transition task N3 developer_returned --role developer --attr base=$H --attr turn=1 --note "$s" || tok_ok=0
  refuses transition task N3 developer_returned --role owner --attr base=$H --attr turn=4 --attr quote="$s" || tok_ok=0
done
check "token-shaped, key-shaped and over-long notes and quotes are refused" [ "$tok_ok" = 1 ]
check "a note of exactly 200 plain characters is accepted" accepts transition task N4 developer_returned --role developer --attr base=$H --attr turn=1 --note "$(printf 'a %.0s' {1..100})"
check "an unknown flag is refused" refuses_with "unknown flag" transition task N5 developer_returned --role developer --bogus x
check "a repeated --role is refused" refuses_with "twice" transition task N5 developer_returned --role developer --role owner
check "a repeated --note is refused" refuses_with "twice" transition task N5 developer_returned --role developer --note a --note b
check "a repeated attr key is refused" refuses_with "attr" transition task N5 developer_returned --role developer --attr turn=1 --attr turn=2
check "an unknown attr key is refused" refuses_with "attr" transition task N5 developer_returned --role developer --attr color=red
check "a missing --role is refused" refuses_with "usage" transition task N5 developer_returned
check "a flag with no value is refused" refuses_with "needs a value" transition task N5 developer_returned --role

check "a new database is 0600 in a 0700 directory" bash -c '[ "$(stat -c %a "$1")" = 600 ] && [ "$(stat -c %a "$(dirname "$1")")" = 700 ]' _ "$FSM_DB"
rm -rf "$W/db"; mkdir -p "$W/db"; head -c 4096 /dev/urandom >"$FSM_DB"; sum_before=$(cksum <"$FSM_DB")
check "a corrupt database file is refused and left untouched" bash -c 'sum=$1; shift; "$@" >"$0/out" 2>&1; [ $? = 1 ] && grep -q "^refused: database" "$0/out" && [ "$(cksum <"$FSM_DB")" = "$sum" ]' "$W" "$sum_before" "$FSM" transition task C1 developer_returned --role developer --attr base=$H --attr turn=1
check "an unwritable database path is refused" bash -c 'FSM_DB=/dev/null/x/fsm.db "$@" 2>&1 | grep -q "^refused: database"' _ "$FSM" transition task C1 developer_returned --role developer --attr base=$H --attr turn=1
rm -rf "$W/db"; mkdir -p "$W/db"; ln -s /dev/null "$FSM_DB"
check "a symlinked database path is refused" refuses_with "symlink" transition task C1 developer_returned --role developer --attr base=$H --attr turn=1
fresh; git init -q "$W/repo"
check "the default database lives in the git directory with mode 0600" bash -c 'cd "$1" && env -u FSM_DB "$2" init >/dev/null && env -u FSM_DB "$2" add task G1 >/dev/null && env -u FSM_DB "$2" transition task G1 developer_returned --role developer --attr base=$3 --attr turn=1 >/dev/null && [ "$(stat -c %a .git/fsm.db)" = 600 ]' _ "$W/repo" "$FSM" "$H"
mkdir -p "$W/nogit"
check "outside a git repository without FSM_DB the call is refused" bash -c 'cd "$1" && env -u FSM_DB GIT_CEILING_DIRECTORIES="$1/.." "$2" transition task G1 developer_returned --role developer 2>&1 | grep -q "^refused: not in a git repository"' _ "$W/nogit" "$FSM"
check "a missing python3 is a clear non-zero refusal" bash -c 'out=$(PATH="$1" "$2" "$3" transition task P1 x --role owner 2>&1); [ $? = 127 ] && grep -q "^refused: python3 is not installed" <<<"$out"' _ "$W/nopath" "$(command -v bash)" "$FSM"
check "the engine reuses NAME and IDENT from the linter instead of redeclaring them" bash -c '! grep -nE "^(NAME|IDENT)[[:space:]]*=[[:space:]]*re\.compile" "$1"; grep -q "^NAME, IDENT = LINT.NAME, LINT.IDENT" "$1"' _ "$ROOT/scripts/fsm/fsm.py"

fresh
sql() { python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute(sys.argv[2], tuple(sys.argv[3:])); c.commit()' "$FSM_DB" "$@"; }
attrs_of() { python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("select attrs from state where item=?",(sys.argv[2],)).fetchone()[0])' "$FSM_DB" "$1"; }

to_reviewed V1 CHANGES PASS
check "a developer re-sending code=PASS on both_pass is refused and cannot reach done" refuses_with "not accepted" transition task V1 both_pass --role developer --attr head=$H --attr code=PASS
check "a developer sending both verdicts on both_pass is refused" refuses_with "not accepted" transition task V1 both_pass --role developer --attr head=$H --attr code=PASS --attr sec=PASS
task V2 developer_returned --role developer --attr base=$H >/dev/null; task V2 reviewers_called --role developer >/dev/null
check "a code-reviewer sending sec= is refused" refuses_with "not accepted" transition task V2 code_returned --role code-reviewer --attr code=PASS --attr sec=PASS --attr head=$H
check "a security-reviewer sending code= is refused" refuses_with "not accepted" transition task V2 security_returned --role security-reviewer --attr code=PASS --attr sec=PASS --attr head=$H
check "a security-reviewer cannot write the code verdict even on its own event" refuses_with "not accepted" transition task V2 security_returned --role security-reviewer --attr code=PASS --attr head=$H
check "a developer pre-filling verdicts on developer_returned is refused" refuses_with "not accepted" transition task V3 developer_returned --role developer --attr base=$H --attr code=PASS --attr sec=PASS
check "a developer sending a quote is refused" refuses_with "may not write" transition task V3 developer_returned --role developer --attr base=$H --attr quote=go
to_reviewed V4 PASS PASS
check "owner_accepted needs a quote on this call" refuses_with "owner_quote" transition task V4 owner_accepted --role owner
task V5 developer_returned --role developer --attr base=$H >/dev/null; task V5 reviewers_called --role developer >/dev/null
reviews V5 PASS PASS >/dev/null; task V5 changes --role developer >/dev/null
task V5 developer_returned --role developer --attr base=$H2 >/dev/null; task V5 reviewers_called --role developer >/dev/null
check "verdicts from an earlier head are cleared when the item goes back to building" bash -c '! grep -qE "PASS|CHANGES" <<<"$1"' _ "$(attrs_of V5)"
task V5 code_returned --role code-reviewer --attr code=PASS --attr head=$H2 >/dev/null
check "a stale sec=PASS does not satisfy the verdict guard for a new head" refuses_with "both_verdicts_recorded" transition task V5 reviewers_done --role developer --attr head=$H2
task V5 security_returned --role security-reviewer --attr sec=CHANGES --attr head=$H2 >/dev/null; task V5 reviewers_done --role developer --attr head=$H2 >/dev/null
check "a stale PASS cannot satisfy both_pass after a new head" refuses_with "sec_pass" transition task V5 both_pass --role developer --attr head=$H2

three_loops TN; task TN developer_returned_turn4 --role owner --attr base=$H --attr quote=go >/dev/null; task TN reviewers_called --role developer >/dev/null
reviews TN CHANGES PASS >/dev/null
check "a fourth changes with a supplied turn=1 is refused" refuses_with "turn" transition task TN changes --role developer --attr turn=1
check "a fourth changes without a turn is refused by the counted turn" refuses_with "turn_at_most_3" transition task TN changes --role developer
check "a supplied turn that differs from the counted turn is refused" refuses_with "counted by the engine" transition task TN changes_turn4 --role owner --attr turn=2 --attr quote=go
check "the owner turn-4 changes event is accepted at the counted turn 4" accepts transition task TN changes_turn4 --role owner --attr quote=go
check "after the turn-4 changes a fifth developer return is refused even with an owner quote" refuses_with "turn_at_most_4_or_owner_quote" transition task TN developer_returned --role owner --attr base=$H --attr quote=go

NOPATH="$W/missing/db/fsm.db"
check "a missing database is refused with the init hint and nothing is created" bash -c 'FSM_DB=$1 "$2" transition task T1 developer_returned --role developer --attr base=$3 >"$4/o" 2>&1; [ $? = 1 ] && grep -qx "refused: database is missing; run fsm.sh init (new project) or fsm.sh rebuild" "$4/o" && [ ! -e "$1" ] && [ ! -e "$(dirname "$1")" ]' _ "$NOPATH" "$FSM" "$H" "$W"
check "add on a missing database is refused and creates nothing" bash -c 'FSM_DB=$1 "$2" add task T1 >/dev/null 2>&1; [ $? = 1 ] && [ ! -e "$1" ]' _ "$NOPATH" "$FSM"
mkdir -p "$W/zero"; : >"$W/zero/fsm.db"
check "a zero-byte database is refused and stays zero bytes" bash -c 'FSM_DB=$1 "$2" transition task T1 developer_returned --role developer --attr base=$3 >"$4/o" 2>&1; [ $? = 1 ] && grep -qx "refused: database file is empty; new project: fsm.sh init; otherwise remove it and run fsm.sh rebuild" "$4/o" && [ ! -s "$1" ]' _ "$W/zero/fsm.db" "$FSM" "$H" "$W"
check "init creates the database and a second init is harmless" bash -c 'FSM_DB=$1 "$2" init >/dev/null && FSM_DB=$1 "$2" init >/dev/null && [ "$(stat -c %a "$1")" = 600 ]' _ "$W/fresh/fsm.db" "$FSM"

check "a typo id is refused by transition because it was never registered" refuses_with "not registered" transition task S1-T22 developer_returned --role developer --attr base=$H
check "add registers an item in the initial state with a history row" bash -c '"$1" add task A1 | grep -q "^task A1: registered at building" && python3 -I -c "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); assert c.execute(\"select state from state where item=?\",(\"A1\",)).fetchone()[0]==\"building\"; assert c.execute(\"select event,to_state from history where item=?\",(\"A1\",)).fetchall()==[(\"add\",\"building\")]" "$FSM_DB"' _ "$FSM"
check "add of an existing id is refused" refuses_with "already registered" add task A1
check "add of an unknown machine is refused" refuses_with "unknown machine" add nope A1
check "add refuses a hostile id" refuses add task 'a;b'
check "a registered item can then be moved" accepts transition task A1 developer_returned --role developer --attr base=$H
sql "update state set attrs = ? where item = ?" "not json" Q1
check "recorded attrs that are not JSON give a clean refusal and no traceback" bash -c '"$@" >"$0/o" 2>&1; [ $? = 1 ] && grep -q "^refused: recorded attrs for" "$0/o" && ! grep -q Traceback "$0/o"' "$W" "$FSM" transition task Q1 developer_returned --role developer --attr base=$H
sql "update state set attrs = ? where item = ?" "[1]" Q1
check "recorded attrs that are not an object give a clean refusal and no traceback" bash -c '"$@" >"$0/o" 2>&1; [ $? = 1 ] && grep -q "^refused: recorded attrs for" "$0/o" && ! grep -q Traceback "$0/o"' "$W" "$FSM" transition task Q1 developer_returned --role developer --attr base=$H
check "the table is read by one shared read_table in the linter" bash -c 'grep -q "^def read_table" "$1/scripts/fsm/lint.py" && grep -q "LINT.read_table" "$1/scripts/fsm/fsm.py" && ! grep -q "object_pairs_hook" "$1/scripts/fsm/fsm.py" && [ "$(grep -c "object_pairs_hook" "$1/scripts/fsm/lint.py")" = 1 ]' _ "$ROOT"
fresh; sql "CREATE TRIGGER h_fail BEFORE INSERT ON history BEGIN SELECT RAISE(ABORT,'x'); END"
check "a failing history insert rolls the moved state row back on transition" refuses_with "database error" transition task T1 developer_returned --role developer --attr base=$H
check "a failing history insert rolls the new state row back on add" refuses_with "database error" add task NEW1

fresh; RANDOM=$SEED
mapfile -t EVENTS < <(jq -r '[.events[].event] | unique | .[]' "$TABLE"); EVENTS+=(bogus)
mapfile -t ROLES < <(jq -r '.roles[]' "$TABLE"); ROLES+=(intruder)
pick() { local -n a=$1; printf '%s' "${a[RANDOM % ${#a[@]}]}"; }
cur() { python3 -I -c 'import sqlite3,sys; r=sqlite3.connect(sys.argv[1]).execute("select state from state where item=?",(sys.argv[2],)).fetchone(); print(r[0] if r else "building")' "$FSM_DB" "$1" 2>/dev/null; }
PV=(PASS PASS CHANGES); HV=("$H" "$H" "$H2")
accepted=0; walk_bad=0; steps=150
walk() {
  local _ item ev role args keys b opts ropts
  for _ in $(seq "$1"); do
    item="W$((RANDOM % 3))"; ev=$(pick EVENTS); role=$(pick ROLES)
    if [ $((RANDOM % 3)) != 0 ]; then
      mapfile -t opts < <(jq -r --arg s "$(cur "$item")" '.events[] | select(.from == $s) | .event' "$TABLE")
      [ ${#opts[@]} -gt 0 ] && ev=$(pick opts)
      mapfile -t ropts < <(jq -r --arg e "$ev" '.events[] | select(.event == $e) | .roles[]' "$TABLE")
      [ ${#ropts[@]} -gt 0 ] && [ $((RANDOM % 5)) != 0 ] && role=$(pick ropts)
    fi
    args=(); keys=" $(jq -r --arg e "$ev" '[.events[] | select(.event == $e)] | .[0].guards | join(" ")' "$TABLE" 2>/dev/null) "
    [[ $keys == *base_is_40_hex* ]] && [ $((RANDOM % 6)) != 0 ] && args+=(--attr "base=$H")
    [[ $keys == *head_* ]] && [ $((RANDOM % 6)) != 0 ] && args+=(--attr "head=$(pick HV)")
    [[ $keys == *turn_* ]] && [ $((RANDOM % 2)) = 0 ] && args+=(--attr "turn=$((RANDOM % 5))")
    [[ $keys == *quote* ]] && [ $((RANDOM % 6)) != 0 ] && args+=(--attr "quote=go")
    [[ $keys == *code_verdict_given* ]] && [ $((RANDOM % 6)) != 0 ] && args+=(--attr "code=$(pick PV)")
    [[ $keys == *sec_verdict_given* ]] && [ $((RANDOM % 6)) != 0 ] && args+=(--attr "sec=$(pick PV)")
    b=$(dump)
    if "$FSM" transition task "$item" "$ev" --role "$role" "${args[@]}" >/dev/null 2>&1; then accepted=$((accepted+1))
    elif [ "$(dump)" != "$b" ]; then walk_bad=$((walk_bad+1)); fi
  done
}
walk $steps
hist=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("select count(*) from history where event != ?", ("add",)).fetchone()[0])' "$FSM_DB")
outside=$(python3 -I -c 'import sqlite3,sys,json; st=set(json.load(open(sys.argv[2]))["states"]); print(sum(1 for (s,) in sqlite3.connect(sys.argv[1]).execute("select state from state") if s not in st))' "$FSM_DB" "$TABLE")
check "property ($steps random calls, seed $SEED): states stay in the table, history length equals accepted calls ($accepted), every refused call changed nothing" bash -c '[ "$1" = 0 ] && [ "$2" = "$3" ] && [ "$4" = 0 ] && [ "$3" -gt 5 ]' _ "$outside" "$hist" "$accepted" "$walk_bad"

BADCH=(';' "'" '$' '`' '|' '&' '"' '(' ')' '<' '>' '\\' ' ' '/' '*' '?' '{' '}' '!' '#' '%' $'\n' $'\x1b' $'\t')
rnd() { local n=$((RANDOM % 6)) s=""; while [ $n -gt 0 ]; do s+=$(printf "\\x$(printf %02x $((97 + RANDOM % 26)))"); n=$((n-1)); done; printf '%s' "$s"; }
hostile() { printf '%s%s%s' "$(rnd)" "${BADCH[RANDOM % ${#BADCH[@]}]}" "$(rnd)"; }
hbad=0; hcases=0; fresh; task P2 developer_returned --role developer --attr base=$H --attr turn=1 >/dev/null
for _ in $(seq 60); do
  s=$(hostile); hcases=$((hcases+7))
  refuses transition "$s" P2 reviewers_called --role developer || hbad=$((hbad+1))
  refuses transition task "$s" reviewers_called --role developer || hbad=$((hbad+1))
  refuses transition task P2 "$s" --role developer || hbad=$((hbad+1))
  refuses transition task P2 reviewers_called --role "$s" || hbad=$((hbad+1))
  refuses transition task P2 reviewers_called --role developer --attr head="$s" || hbad=$((hbad+1))
  refuses transition task P2 reviewers_called --role developer --attr turn="$s" || hbad=$((hbad+1))
  c=$(printf '%s' "$s" | tr -dc $'\n\x1b\t'); [ -z "$c" ] && c=$'\x1b'
  refuses transition task P2 reviewers_called --role developer --note "$(rnd)$c$(rnd)" || hbad=$((hbad+1))
done
check "property ($hcases cases, seed $SEED): hostile strings in every argument are refused with no change" [ "$hbad" = 0 ]


EXP="$W/h.jsonl"
tamper() { python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("drop trigger history_no_update"); c.execute("drop trigger history_no_delete"); c.executescript(sys.argv[2]); c.commit()' "$FSM_DB" "$1"; }
seed_db() { rm -rf "$W/db"; "$FSM" init >/dev/null && "$FSM" add task A >/dev/null && "$FSM" add task B >/dev/null && to_reviewed A PASS PASS && "$FSM" export --out "$EXP" >/dev/null; }
vok() { "$FSM" verify --in "$EXP" >"$W/out" 2>&1 && grep -q '^ok: ' "$W/out"; }
vfail() { "$FSM" verify --in "$EXP" >"$W/out" 2>&1; [ $? = 1 ] && grep -q "$1" "$W/out" && ! grep -q Traceback "$W/out"; }
db_tamper_fails() { local s; seed_db && vok && tamper "$1" && s=$(cksum <"$FSM_DB") && vfail "$2" && [ "$(cksum <"$FSM_DB")" = "$s" ]; }
exp_tamper_fails() { seed_db && vok && bash -c "$1" _ "$EXP" && vfail "$2"; }
PYLIB='
import hashlib, json, sqlite3, sys
COLS = "seq,ts,machine,item,event,from_state,to_state,role,note,attrs,prev_hash,hash".split(",")
def digest(r): return hashlib.sha256(json.dumps([r[k] for k in COLS[:10]] + [r["prev_hash"]], separators=(",", ":")).encode()).hexdigest()
def read_rows(path): return [json.loads(l) for l in open(path)]
def write_rows(path, rows): open(path, "w").write("".join(json.dumps(r, separators=(",", ":")) + "\n" for r in rows))
def db_rows(db): return [dict(zip(COLS, r)) for r in sqlite3.connect(db).execute("select %s from history order by seq" % ",".join(COLS))]
def rehash(rows):
    for k, r in enumerate(rows, 1):
        r["seq"], r["prev_hash"] = k, rows[k - 2]["hash"] if k > 1 else "0" * 64
        r["hash"] = digest(r)
'
pyrun() { python3 -I -c "$PYLIB$1" "${@:2}"; }
reexport_raw() { pyrun 'write_rows(sys.argv[2], db_rows(sys.argv[1]))' "$FSM_DB" "$EXP"; }
FORGE_PY='
db, seq, field, value, relink = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4], sys.argv[5] == "relink"
rows = db_rows(db)
assert all(r["hash"] == digest(r) for r in rows), "documented hash formula does not match the stored hashes"
c = sqlite3.connect(db)
c.execute("drop trigger history_no_update")
rows[seq - 1][field] = value
for k in range(seq - 1, len(rows) if relink else seq):
    if k and relink: rows[k]["prev_hash"] = rows[k - 1]["hash"]
