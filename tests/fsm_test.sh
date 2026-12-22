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
check "property (300 cases, seed $SEED): lint returns problems and never raises for any JSON value in any key, and never echoes a non-string value" python3 -I -B -c '
import importlib.util, json, random, sys
spec = importlib.util.spec_from_file_location("lint", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
base = json.load(open(sys.argv[2])); rng = random.Random(int(sys.argv[3]))
def value(depth=0):
    kind = rng.randrange(9 if depth < 6 else 6)
    if kind == 0: return None
    if kind == 1: return rng.choice([True, False])
    if kind == 2: return rng.choice([0, -1, 10**400, rng.randrange(10**6)])
    if kind == 3: return rng.random()
    if kind == 4: return rng.choice(["", "building", "x" * 5000, "a\nb", "\u00e9"])
    if kind == 5: return rng.choice(base["states"])
    if kind == 6: return [value(depth + 1) for _ in range(rng.randrange(4))]
    if kind == 7: return {rng.choice(["a", "from", "to"]): value(depth + 1) for _ in range(rng.randrange(3))}
    return rng.choice(base["states"])
def nest(n):
    v = []
    for _ in range(n): v = [v]
    return v
def check(doc):
    problems = m.lint(doc)
    assert isinstance(problems, list) and all(isinstance(p, str) for p in problems), doc
    return problems
for _ in range(300):
    doc = json.loads(json.dumps(base)); key = rng.choice(sorted(base))
    doc[key] = value()
    if rng.random() < 0.5:
        doc = json.loads(json.dumps(base))
        doc["events"][rng.randrange(len(doc["events"]))][rng.choice(["from", "to", "event", "roles", "owner_only", "guards"])] = value()
    check(doc)
for key in ("initial", "machine", "states", "terminal", "roles", "events"):
    doc = json.loads(json.dumps(base)); doc[key] = nest(5000); check(doc)
doc = json.loads(json.dumps(base)); doc["events"][0]["from"] = nest(5000); check(doc)
doc = json.loads(json.dumps(base)); doc["initial"] = 7; assert any("initial" in p for p in check(doc))
doc = json.loads(json.dumps(base)); doc["initial"] = ["building"]; assert any("initial" in p for p in check(doc))
doc = json.loads(json.dumps(base)); doc["initial"] = "x" * 5000; assert all(len(p) < 300 for p in check(doc))
doc = json.loads(json.dumps(base)); doc["initial"] = [12345]; assert not any("12345" in p for p in check(doc))
doc = json.loads(json.dumps(base)); doc["K" * 5000] = 1; assert all(len(p) < 300 for p in check(doc)) and check(doc)
doc = json.loads(json.dumps(base)); doc["events"][0]["K" * 5000] = 1; assert all(len(p) < 300 for p in check(doc)) and check(doc)
' "$LINT" "$TABLE" "$SEED"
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


engine_copy() { mkdir -p "$1/scripts" "$1/docs"; cp -r "$ROOT/scripts/fsm" "$1/scripts/fsm"; cp "$ROOT/scripts/secret-patterns.txt" "$1/scripts/"; cp -r "$ROOT/docs/machines" "$1/docs/machines"; mkdir -p "$1/.claude/hooks"; cp "$ROOT/.claude/hooks/progress-check.sh" "$1/.claude/hooks/"; }
export FSM_DB="$W/db/fsm.db"
mkdir -p "$W/nogit"
HR="$W/hrepo"
hgit() { git -C "$HR" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
rm -rf "$HR"; git init -q "$HR"; engine_copy "$HR"; FSM="${FSM_SH:-$HR/scripts/fsm/fsm.sh}"; hgit commit -q --allow-empty -m one; hgit commit -q --allow-empty -m two
BR0=$(hgit symbolic-ref --short HEAD); H=$(hgit rev-parse HEAD); H2=$(hgit rev-parse HEAD~1)
advance() { hgit commit -q --allow-empty -m next; hgit rev-parse HEAD; }
back() { hgit reset -q --hard "$H"; }
cd "$HR" || exit 1
task() { "$FSM" transition task "$@"; }
REG=(T1 T2 T3 T4 T5 T6 T7 T8 T9 N1 N2 N3 N4 N5 C1 G1 P1 P2 W0 W1 W2 TL TM TN V1 V2 V3 V4 V5 Q1 HX)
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
task T9 code_returned --role code-reviewer --attr code=PASS --attr head=$H >/dev/null; H3=$(advance); task T9 security_returned --role security-reviewer --attr sec=PASS --attr head=$H3 >/dev/null
check "reviewers_done is refused when the two recorded heads differ" refuses_with "both_verdicts_recorded" transition task T9 reviewers_done --role developer --attr head=$H3
check "a reviewer may re-record its own verdict and head, then reviewers_done passes" bash -c '"$@" >/dev/null && "$1" transition task T9 reviewers_done --role developer --attr head='"$H3"' >/dev/null' _ "$FSM" transition task T9 code_returned --role code-reviewer --attr code=CHANGES --attr head=$H3
back
to_reviewed T6 CHANGES PASS; to_reviewed T7 PASS CHANGES; to_reviewed T8 PASS PASS
check "guard code_pass refuses a CHANGES code verdict" refuses_with "code_pass" transition task T6 both_pass --role developer --attr head=$H
check "guard sec_pass refuses a CHANGES sec verdict" refuses_with "sec_pass" transition task T7 both_pass --role developer --attr head=$H
check "guard head_unchanged refuses a different head" refuses_with "head_unchanged" transition task T8 both_pass --role developer --attr head=$H2
check "guard head_unchanged refuses a missing head" refuses_with "head_unchanged" transition task T8 both_pass --role developer
state_of() { python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("select state from state where item=?", (sys.argv[2],)).fetchone()[0])' "$FSM_DB" "$1"; }
task Q1 developer_returned --role developer --attr base=$H --attr turn=1 >/dev/null; task Q1 reviewers_called --role developer >/dev/null
check "code_returned with a real commit that is not HEAD is refused and writes nothing" refuses_with "head_is_current" transition task Q1 code_returned --role code-reviewer --attr code=PASS --attr head=$H2
check "security_returned with a head that is not HEAD is refused and writes nothing" refuses_with "head_is_current" transition task Q1 security_returned --role security-reviewer --attr sec=PASS --attr head=$H2
check "code_returned with a 40-hex value that names no commit is refused" refuses_with "head_is_current" transition task Q1 code_returned --role code-reviewer --attr code=PASS --attr head=$(printf 'c%.0s' {1..40})
reviews Q1 PASS PASS >/dev/null
check "the review events at the real HEAD are accepted and the item is reviewed" [ "$(state_of Q1)" = reviewed ]
printf x > "$HR/code.txt"; hgit add code.txt; hgit commit -q -m "code change after review"
C=$(hgit rev-parse HEAD)
check "both_pass is refused when a later commit changed a file other than progress.md and deferred.md" refuses_with "head_changes_allowed" transition task Q1 both_pass --role developer --attr head=$H
check "a refused both_pass leaves the item in reviewed" [ "$(state_of Q1)" = reviewed ]
back
mkdir -p "$HR/docs/plan"; printf p > "$HR/docs/plan/progress.md"; printf d > "$HR/docs/plan/deferred.md"; hgit add docs/plan; hgit commit -q -m "progress only"
P=$(hgit rev-parse HEAD)
hgit reset -q --hard "$C"; hgit replace "$C" "$P"
check "a replace ref that swaps the code commit for a progress-only one does not make the head check pass" refuses_with "head_changes_allowed" transition task Q1 both_pass --role developer --attr head=$H
hgit replace -d "$C"; hgit reset -q --hard "$H"
hgit checkout -q --orphan alt; mkdir -p "$HR/docs/plan"; printf p > "$HR/docs/plan/progress.md"; hgit add docs/plan/progress.md; hgit commit -q -m "orphan with only progress.md"
check "both_pass is refused when HEAD was rewritten so the reviewed head is not an ancestor, even if only progress.md differs" refuses_with "not an ancestor" transition task Q1 both_pass --role developer --attr head=$H
hgit checkout -q -f "$BR0"; hgit branch -q -D alt; back
mkdir -p "$HR/docs/plan"; ln -s deferred.md "$HR/docs/plan/progress.md"; printf d > "$HR/docs/plan/deferred.md"; hgit add docs/plan; hgit commit -q -m "progress.md as a symlink"
check "both_pass is refused when a commit turns progress.md into a symlink" refuses_with "head_changes_allowed" transition task Q1 both_pass --role developer --attr head=$H
hgit reset -q --hard "$P"
check "both_pass is accepted when only progress.md and deferred.md changed after the head" accepts transition task Q1 both_pass --role developer --attr head=$H
back
task HX developer_returned --role developer --attr base=$H --attr turn=1 >/dev/null; task HX reviewers_called --role developer >/dev/null
engine_copy "$W/nogit"
check "a git failure refuses the move and writes nothing: the engine's own directory is not a repository" env W="$W" FSM="$W/nogit/scripts/fsm/fsm.sh" GIT_CEILING_DIRECTORIES="$W" bash -c "$(declare -f refuses refuses_with dump); refuses_with '^refused: git ' transition task HX code_returned --role code-reviewer --attr code=PASS --attr head=$H"
DEC="$W/decoy"; git init -q "$DEC"; git -C "$DEC" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q --allow-empty -m decoy; DH=$(git -C "$DEC" rev-parse HEAD)
check "the real repository's HEAD is checked when the engine runs from another repository with GIT_DIR and its kin set to it" bash -c 'cd "$1" && GIT_DIR="$1/.git" GIT_WORK_TREE="$1" GIT_INDEX_FILE="$1/.git/index" GIT_OBJECT_DIRECTORY="$1/.git/objects" GIT_CONFIG_COUNT=0 "$2" transition task HX code_returned --role code-reviewer --attr code=PASS --attr head="$3"' _ "$DEC" "$FSM" "$H"
check "the decoy repository's HEAD is not accepted as the head" bash -c 'cd "$1" && GIT_DIR="$1/.git" GIT_WORK_TREE="$1" "$2" transition task HX security_returned --role security-reviewer --attr sec=PASS --attr head="$3" 2>&1 | grep -q head_is_current' _ "$DEC" "$FSM" "$DH"
check "the build-slice skill's head check names the same paths as the engine" bash -c 'skill=$(grep -m1 "Head check, before any" "$1/.claude/skills/build-slice/SKILL.md" | sed "s/.*It must name only//; s/\. Otherwise.*//" | grep -o "\`[^\`]*\`" | tr -d "\`" | sort); eng=$(python3 -I -B -c "import importlib.util,sys; s=importlib.util.spec_from_file_location(\"f\",sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); print(\"\n\".join(sorted(m.HEAD_CHECK_ALLOWED)))" "$1/scripts/fsm/fsm.py"); [ -n "$skill" ] && [ "$skill" = "$eng" ]' _ "$ROOT"
check "git is run by one runner and one commit resolver, not copies" bash -c '[ "$(grep -c "^def _git" "$1")" = 1 ] && [ "$(grep -c "\"rev-parse\", \"--verify\"" "$1")" = 1 ]' _ "$ROOT/scripts/fsm/fsm.py"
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
SP="$ROOT/scripts/secret-patterns.txt"; VERD="$ROOT/tests/fixtures/secret-verdicts.txt"
seeded_ok=1
while IFS=$'\t' read -r v s; do
  [ "$v" = 1 ] || continue
  refuses transition task N3 developer_returned --role developer --attr base=$H --attr turn=1 --note "$s" || seeded_ok=0
done < <(grep -E '^[01]	' "$VERD")
check "every seeded string the shared patterns match is refused as a note" [ "$seeded_ok" = 1 ]
cat > "$W/verdicts.py" <<'PY'
import random, re, subprocess, sys
sp, verd, seed = sys.argv[1], sys.argv[2], int(sys.argv[3])
lines = [l for l in open(sp).read().splitlines() if l and not l.startswith("#")]
pats = [re.compile(l) for l in lines]
env = {"LC_ALL": "C", "PATH": "/usr/bin:/bin"}
def grep_hits(pattern, strings):
    open(sys.argv[4], "w").write("".join(s + "\n" for s in strings))
    r = subprocess.run(["grep", "-nE", "-e", pattern, sys.argv[4]], capture_output=True, text=True, env=env)
    return {int(l.split(":", 1)[0]) - 1 for l in r.stdout.splitlines()}
rows = [l.split("\t", 1) for l in open(verd).read().splitlines() if l[:2] in ("0\t", "1\t")]
strings = [r[1] for r in rows]
want = {i for i, r in enumerate(rows) if r[0] == "1"}
assert {i for i, s in enumerate(strings) if any(p.search(s) for p in pats)} == want, "python disagrees with the recorded verdicts"
assert grep_hits("|".join(lines), strings) == want, "grep -E disagrees with the recorded verdicts"
rng = random.Random(seed)
frags = ["ghp_", "gh", "o_", "sk-", "AKIA", "xoxb-", "github_pat_", "-----BEGIN ", " PRIVATE KEY-----", "RSA ", "a", "Z", "9", "_", "-", " ", "=", "q"]
gen = ["".join(rng.choice(frags) for _ in range(rng.randrange(1, 14))) for _ in range(150)]
gen += [rng.choice(["ghp_", "sk-", "AKIA", "xoxp-", "github_pat_"]) + "".join(rng.choice("aZ09_-") for _ in range(rng.randrange(0, 40))) for _ in range(150)]
for line, p in zip(lines, pats):
    py = {i for i, s in enumerate(gen) if p.search(s)}
    assert grep_hits(line, gen) == py, "python and grep -E disagree on: " + line
print(len(gen) * len(pats), "string and pattern pairs agree")
PY
check "property (300 strings per pattern, seed $SEED): Python and grep -E give the same verdict as each other and as the recorded verdicts for every pattern" python3 -I -B "$W/verdicts.py" "$SP" "$VERD" "$SEED" "$W/gen.txt"
NP="$W/nopat"; rm -rf "$NP"; mkdir -p "$NP/scripts" "$NP/docs"; cp -r "$ROOT/scripts/fsm" "$NP/scripts/fsm"; cp -r "$ROOT/docs/machines" "$NP/docs/machines"; cp "$SP" "$NP/scripts/secret-patterns.txt"
NPDB="$W/npdb/fsm.db"; npfsm() { FSM_DB="$NPDB" "$NP/scripts/fsm/fsm.sh" "$@"; }
npnote() { npfsm transition task "$1" developer_returned --role developer --attr base=$H --attr turn=1 --note "all green" >"$W/out" 2>&1; }
np_refused() { ! npnote Z && grep -q "^refused: the secret-pattern file" "$W/out"; }
rm -rf "$W/npdb"; npfsm init >/dev/null; npfsm add task Y >/dev/null; npfsm add task Z >/dev/null
check "a note is accepted while the pattern file is in place" npnote Y
rm "$NP/scripts/secret-patterns.txt"
check "a missing pattern file refuses every note" np_refused
mkdir "$NP/scripts/secret-patterns.txt"
check "an unreadable pattern file (a directory) refuses every note" np_refused
rmdir "$NP/scripts/secret-patterns.txt"; printf '# only a comment\n\n' > "$NP/scripts/secret-patterns.txt"
check "a pattern file with no pattern refuses every note" np_refused
printf 'ok(\n' > "$NP/scripts/secret-patterns.txt"
check "a pattern file with an invalid pattern refuses every note" np_refused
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
H3=$(advance); task V5 code_returned --role code-reviewer --attr code=PASS --attr head=$H3 >/dev/null
check "a stale sec=PASS does not satisfy the verdict guard for a new head" refuses_with "both_verdicts_recorded" transition task V5 reviewers_done --role developer --attr head=$H3
task V5 security_returned --role security-reviewer --attr sec=CHANGES --attr head=$H3 >/dev/null; task V5 reviewers_done --role developer --attr head=$H3 >/dev/null
check "a stale PASS cannot satisfy both_pass after a new head" refuses_with "sec_pass" transition task V5 both_pass --role developer --attr head=$H3
back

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
    rows[k]["hash"] = digest(rows[k])
    c.execute("update history set %s where seq=?" % ", ".join(f + "=?" for f in COLS[1:]), [rows[k][f] for f in COLS[1:]] + [rows[k]["seq"]])
c.commit()'
forge() { pyrun "$FORGE_PY" "$FSM_DB" "$@"; }
forge_case() { seed_db && vok && forge "$1" "$2" "$3" "$4" && reexport_raw && vfail "$5"; }
check "a hash recomputed by hand with the wrong prev_hash fails verify at that seq" forge_case 4 prev_hash "$(printf 'f%.0s' {1..64})" norelink "seq 4: prev_hash"
check "a validly hashed and chained row by a role the table does not allow fails verify at that seq" forge_case 7 role judge relink "seq 7: event"
check "a validly hashed and chained row that does not follow the item's state fails verify at that seq" forge_case 4 item B relink "seq 4: item is not in state"
check "a validly hashed and chained row with an unknown target state fails verify at that seq" forge_case 7 to_state done relink "seq 7: event"
check "a validly hashed row whose stored attr value is outside its pattern fails verify at that seq" forge_case 3 attrs '{"base":"x\"; evil"}' relink "seq 3: attr base"
check "a validly hashed row with an attr name the table does not know fails verify at that seq" forge_case 3 attrs "{\"base\":\"$H\",\"evil\":\"x\"}" relink "seq 3: attr evil"

check "export then verify is ok and prints one summary line" bash -c 'FSM_DB=$2; export FSM_DB; rm -rf "$(dirname "$2")"; "$1" init >/dev/null && "$1" add task A >/dev/null && "$1" export --out "$3" >/dev/null && [ "$(wc -l <"$3")" = 1 ] && [ "$("$1" verify --in "$3" | wc -l)" = 1 ] && "$1" verify --in "$3" | grep -q "^ok: 1 history rows"' _ "$FSM" "$FSM_DB" "$EXP"
check "export is JSONL with canonical keys and a 64-hex hash chained from the fixed constant" bash -c 'head -n1 "$2" | jq -e "keys_unsorted == [\"seq\",\"ts\",\"machine\",\"item\",\"event\",\"from_state\",\"to_state\",\"role\",\"note\",\"attrs\",\"prev_hash\",\"hash\"] and (.prev_hash == (\"0\" * 64)) and (.hash | test(\"^[0-9a-f]{64}\$\"))" >/dev/null' _ x "$EXP"
check "each row hash equals SHA-256 over the documented JSON array and links to the row before" python3 -I -c '
import hashlib, json, sys
prev = "0" * 64
for line in open(sys.argv[1]):
    r = json.loads(line)
    body = [r[k] for k in ("seq","ts","machine","item","event","from_state","to_state","role","note","attrs")] + [prev]
    assert r["prev_hash"] == prev and r["hash"] == hashlib.sha256(json.dumps(body, separators=(",", ":")).encode()).hexdigest(), r["seq"]
    prev = r["hash"]
assert prev != "0" * 64' "$EXP"
check "the export is mode 0644 and a second export gives identical bytes" bash -c 'cp "$2" "$3/first" && "$4" export --out "$2" >/dev/null && cmp -s "$3/first" "$2" && [ "$(stat -c %a "$2")" = 644 ]' _ x "$EXP" "$W" "$FSM"
check "an edited note fails verify at its seq and writes nothing" db_tamper_fails "update history set note='x' where seq=3" "seq 3"
check "an edited event fails verify even where the turn count would change" db_tamper_fails "update history set event='changes' where event='reviewers_done'" "seq 7"
check "a deleted row fails verify at the gap" db_tamper_fails "delete from history where seq=4" "seq 4"
check "a reordered pair of rows fails verify at the first moved row" db_tamper_fails "update history set seq=-1 where seq=3; update history set seq=3 where seq=4; update history set seq=4 where seq=-1" "seq 3"
check "an inserted row after the last fails verify" db_tamper_fails "insert into history values (8,'2026-01-01T00:00:00Z','task','A','add','-','building','owner','','{}','$(printf 'a%.0s' {1..64})','$(printf 'b%.0s' {1..64})')" "seq 8"
check "a state row changed directly with sqlite fails verify naming the item" db_tamper_fails "update state set state='done' where item='B'" "task B"
check "stored attrs that disagree with the history fail verify" db_tamper_fails "update state set attrs='{}' where item='A'" "task A"
check "a truncated export fails verify naming the missing seq" exp_tamper_fails 'head -n -1 "$1" >"$1.t" && mv "$1.t" "$1"' "seq 7: export is missing"
check "an export with an extra row fails verify" exp_tamper_fails 'tail -n1 "$1" >>"$1"' "seq 8"
check "an export row with an edited note fails verify at that seq" exp_tamper_fails 'sed -i "3s/\"note\":\"[^\"]*\"/\"note\":\"zz\"/" "$1"' "seq 3"
check "an export without its final newline fails verify" exp_tamper_fails 'printf %s "$(cat "$1")" >"$1.t" && mv "$1.t" "$1"' "newline"
check "a missing export fails verify" bash -c '"$1" verify --in "$2/nope.jsonl" >"$2/out" 2>&1; [ $? = 1 ] && grep -q "^refused: export" "$2/out"' _ "$FSM" "$W"
check "a symlinked export path is refused by verify" bash -c 'ln -sf "$2" "$3/link.jsonl"; "$4" verify --in "$3/link.jsonl" >"$3/out" 2>&1; [ $? = 1 ] && grep -q symlink "$3/out"' _ x "$EXP" "$W" "$FSM"
check "a symlinked export path is refused by export and the target is untouched" bash -c 's=$(cksum <"$1"); "$2" export --out "$3/link.jsonl" >"$3/out" 2>&1; [ $? = 1 ] && grep -q symlink "$3/out" && [ "$(cksum <"$1")" = "$s" ]' _ "$EXP" "$FSM" "$W"
check "an export path in a missing directory is refused and nothing is created" bash -c '"$1" export --out "$2/no/dir/x.jsonl" >/dev/null 2>&1; [ $? = 1 ] && [ ! -e "$2/no" ]' _ "$FSM" "$W"
export_refused_on_bad_chain() { seed_db && tamper "update history set note='x' where seq=3" && rm -f "$EXP" || return 1; "$FSM" export --out "$EXP" >"$W/out" 2>&1; [ $? = 1 ] && grep -q "seq 3" "$W/out" && [ ! -e "$EXP" ]; }
check "export refuses a database that fails its own chain and writes no file" export_refused_on_bad_chain
seed_db; head -c 4096 /dev/urandom >"$W/notdb"; cp "$W/notdb" "$W/notdb.orig"
check "a non-SQLite database fails verify and is left untouched" bash -c 'FSM_DB=$1 "$2" verify --in "$3" >"$4/out" 2>&1; [ $? = 1 ] && grep -q "^refused: database" "$4/out" && cmp -s "$1" "$5"' _ "$W/notdb" "$FSM" "$EXP" "$W" "$W/notdb.orig"
check "a missing database fails verify and creates nothing" bash -c 'FSM_DB=$1 "$2" verify --in "$3" >"$4/out" 2>&1; [ $? = 1 ] && grep -q "^refused: database is missing" "$4/out" && [ ! -e "$1" ] && [ ! -e "$(dirname "$1")" ]' _ "$W/gone/fsm.db" "$FSM" "$EXP" "$W"
check "a missing database fails export and creates nothing" bash -c 'FSM_DB=$1 "$2" export --out "$4/y.jsonl" >/dev/null 2>&1; [ $? = 1 ] && [ ! -e "$4/y.jsonl" ] && [ ! -e "$1" ]' _ "$W/gone/fsm.db" "$FSM" x "$W"

rebuilt_equals() { local before after; seed_db && before=$(dump) && rm -rf "$W/db" && "$FSM" rebuild --in "$EXP" >"$W/out" 2>&1 && after=$(dump) && [ -n "$before" ] && [ "$before" = "$after" ] && vok && [ "$(stat -c %a "$FSM_DB")" = 600 ] && [ "$(stat -c %a "$W/db")" = 700 ]; }
check "a rebuilt database equals the original (state and history), passes verify and is 0600 in a 0700 directory" rebuilt_equals
check "a rebuilt database accepts the next transition and chains from the last hash" bash -c '"$1" transition task A both_pass --role developer --attr head='"$H"' >/dev/null && "$1" export --out "$2" >/dev/null && "$1" verify --in "$2" | grep -q "^ok: 8 history rows"' _ "$FSM" "$EXP"
rebuild_refuses() { local s; seed_db && s=$(cksum <"$FSM_DB") || return 1; "$FSM" rebuild --in "$EXP" >"$W/out" 2>&1; [ $? = 1 ] && grep -q "$1" "$W/out" && [ "$(cksum <"$FSM_DB")" = "$s" ]; }
check "rebuild is refused when a database already exists and changes nothing" rebuild_refuses "already exists"
rebuild_tampered() { seed_db && rm -rf "$W/db" && bash -c "$1" _ "$EXP" || return 1; "$FSM" rebuild --in "$EXP" >"$W/out" 2>&1; [ $? = 1 ] && grep -q "$2" "$W/out" && [ ! -e "$W/db" ]; }
check "rebuild is refused on an export with an edited note and creates nothing" rebuild_tampered 'sed -i "3s/\"note\":\"[^\"]*\"/\"note\":\"zz\"/" "$1"' "seq 3"
check "rebuild is refused on an export with a deleted row and creates nothing" rebuild_tampered 'sed -i 3d "$1"' "seq 3"
check "rebuild is refused on an export that is not JSON and creates nothing" rebuild_tampered 'echo "{nope" >>"$1"' "seq 8"
illegal_but_hashed() {
  seed_db && rm -rf "$W/db" || return 1
  pyrun '
rows = read_rows(sys.argv[1]); r = rows[-1]; r["to_state"] = "done"; r["event"] = "owner_accepted"; r["hash"] = digest(r)
write_rows(sys.argv[1], rows)' "$EXP" || return 1
  "$FSM" rebuild --in "$EXP" >"$W/out" 2>&1; [ $? = 1 ] && grep -q "seq 7" "$W/out" && [ ! -e "$W/db" ]
}
check "rebuild is refused on an export row with an illegal transition even when its hash is valid" illegal_but_hashed
check "rebuild refuses a missing export and creates nothing" bash -c 'rm -rf "$2/db"; "$1" rebuild --in "$2/none.jsonl" >/dev/null 2>&1; [ $? = 1 ] && [ ! -e "$2/db" ]' _ "$FSM" "$W"
check "an unknown flag on export, verify or rebuild is refused" bash -c 'for c in export verify rebuild; do "$1" $c --bogus x >/dev/null 2>&1; [ $? = 1 ] || exit 1; "$1" $c --in a --in b >/dev/null 2>&1; [ $? = 1 ] || exit 1; done' _ "$FSM"
check "a path with a control character is refused" bash -c '"$1" verify --in "$(printf "a\nb")" >/dev/null 2>&1; [ $? = 1 ]' _ "$FSM"
mkdir -p "$W/tree/scripts" "$W/tree/docs/plan"; cp -r "$ROOT/scripts/fsm" "$W/tree/scripts/fsm"; cp "$ROOT/scripts/secret-patterns.txt" "$W/tree/scripts/"; cp -r "$ROOT/docs/machines" "$W/tree/docs/machines"
default_path_case() { seed_db && "$W/tree/scripts/fsm/fsm.sh" export >/dev/null && [ -f "$W/tree/docs/plan/fsm-history.jsonl" ] && "$W/tree/scripts/fsm/fsm.sh" verify | grep -q "^ok: "; }
check "the default export path is docs/plan/fsm-history.jsonl under the repo root and verify reads it" default_path_case
check "rebuild is refused on an export line with a duplicate JSON key and creates nothing" rebuild_tampered 'sed -i "1s/^{/{\"seq\":1,/" "$1"' "seq 1"
check "rebuild is refused on an export with CRLF line ends and creates nothing" rebuild_tampered 'sed -i "s/\$/\r/" "$1"' "seq 1"
rebuild_keeps_empty() { seed_db && rm -rf "$W/db" && mkdir -p "$W/db" && : >"$FSM_DB" && "$FSM" rebuild --in "$EXP" >"$W/out" 2>&1; [ $? = 1 ] && grep -q "already exists" "$W/out" && [ ! -s "$FSM_DB" ]; }
check "rebuild never replaces an existing file, even a zero-byte one" rebuild_keeps_empty
tampered_refuses() { seed_db && tamper "$1" && refuses_with "verify failed" "${@:2}"; }
check "transition is refused on a database with an edited history row and nothing changes" tampered_refuses "update history set note='x' where seq=2" transition task B developer_returned --role developer --attr base=$H
check "add is refused on a database with an edited history row and nothing changes" tampered_refuses "update history set note='x' where seq=2" add task C
check "transition is refused on a database with an edited state row and nothing changes" tampered_refuses "update state set state='done' where item='A'" transition task B developer_returned --role developer --attr base=$H
check "add is refused on a database with an edited state row and nothing changes" tampered_refuses "update state set state='done' where item='A'" add task C
check "a temp file the export did not create is never unlinked" python3 -I -B -c '
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
target = sys.argv[2]; tmp = "%s.tmp%d" % (target, os.getpid())
open(tmp, "w").write("theirs")
try: m._write_atomic(target, "x")
except m.Refused: pass
else: sys.exit("expected a refusal")
assert open(tmp).read() == "theirs" and not os.path.exists(target)' "$ROOT/scripts/fsm/fsm.py" "$W/foreign.jsonl"

BR="$W/brepo"; FSM_MAIN=$FSM; FSM="$BR/scripts/fsm/fsm.sh"
gitc() { git -C "$BR" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
rm -rf "$BR" "$W/db"; engine_copy "$BR"; mkdir -p "$BR/docs/plan"; git init -q "$BR"
gitc commit -q --allow-empty -m "no history yet"
"$FSM" init >/dev/null; "$FSM" add task A >/dev/null
review_cycle A developer_returned developer; task A changes --role developer >/dev/null
task A developer_returned --role developer --attr base=$H >/dev/null; task A reviewers_called --role developer >/dev/null; reviews A PASS PASS >/dev/null
"$FSM" export >/dev/null; gitc add docs/plan/fsm-history.jsonl; gitc commit -q -m "history with two review cycles"
bok() { "$FSM" verify --base "$1" >"$W/out" 2>&1 && grep -q '^ok: ' "$W/out"; }
bfail() { "$FSM" verify --base "$1" >"$W/out" 2>&1; [ $? = 1 ] && grep -q "$2" "$W/out" && ! grep -q Traceback "$W/out"; }
"$FSM" add task B >/dev/null; "$FSM" export >/dev/null
check "verify --base accepts a history that only appended to the committed one" bok HEAD
check "verify --base treats a ref without the export file as an empty history" bok HEAD~1
check "verify --base refuses an unknown ref" bfail nosuchref "not a commit"
bad_refs() { local r; for r in -x --output=x 'a b' 'HEAD:docs' '$(touch x)' 'a;b' $'a\nb'; do bfail "$r" "^refused: base" || return 1; done; }
check "verify --base refuses a ref that starts with a dash or has unsafe characters" bad_refs
check "--base is only accepted by verify" bash -c 'for c in export rebuild; do "$1" $c --base HEAD >/dev/null 2>&1; [ $? = 1 ] || exit 1; done' _ "$FSM"
pyrun 'rows = read_rows(sys.argv[1]); del rows[1:7]; rehash(rows); write_rows(sys.argv[1], rows)' "$BR/docs/plan/fsm-history.jsonl"
rm -rf "$W/db"; "$FSM" rebuild >/dev/null 2>&1
check "a legal review cycle deleted from the database, re-hashed and re-exported passes plain verify" bash -c '"$1" verify >/dev/null' _ "$FSM"
check "the same deletion fails verify --base the commit that holds the earlier history" bfail HEAD "seq 2: .* not a prefix"
FSM=$FSM_MAIN

fifo_refused() { rm -rf "$W/db"; mkdir -p "$W/db"; mkfifo "$FSM_DB"; timeout 10 "$FSM" verify --in "$EXP" >"$W/out" 2>&1; [ $? = 1 ] && grep -q "^refused: database" "$W/out"; }
check "a FIFO at the database path is refused without hanging" fifo_refused
seed_db
check "an existing database with a loose mode is tightened to 0600 on write" bash -c 'chmod 644 "$2" && "$3" add task Z9 >/dev/null && [ "$(stat -c %a "$2")" = 600 ]' _ x "$FSM_DB" "$FSM"
seed_db
check "the schema version is recorded and an unknown version is refused" bash -c 'v=$(python3 -I -c "import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute(\"pragma user_version\").fetchone()[0])" "$1"); [ "$v" = 1 ] && python3 -I -c "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute(\"pragma user_version=99\")" "$1" && "$2" add task Z8 >"$3/out" 2>&1; [ $? = 1 ] && grep -q "schema version" "$3/out"' _ "$FSM_DB" "$FSM" "$W"
rm -rf "$W/db"; mkdir -p "$W/db"; python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("create table state (machine text, item text, state text, attrs text)"); c.execute("create table history (seq integer primary key, note text)"); c.commit()' "$FSM_DB"
check "a database from before the hash chain is refused by add, verify and init" bash -c 'for a in "add task Z7" "verify --in $2" "init"; do "$1" $a >"$3/out" 2>&1; [ $? = 1 ] && grep -q "schema version" "$3/out" || exit 1; done' _ "$FSM" "$EXP" "$W"


mutate_export() { pyrun '
import random
rng = random.Random(int(sys.argv[2]))
rows = read_rows(sys.argv[1])
i = rng.randrange(len(rows)); kind = rng.choice(["field", "field", "field", "delete", "swap", "dup"])
if kind == "field":
    k = rng.choice(list(rows[i])); v = rows[i][k]
    rows[i][k] = v + 1 if isinstance(v, int) else (v[:-1] + ("0" if v[-1] != "0" else "1") if k in ("hash", "prev_hash") else v + "x")
elif kind == "delete": del rows[i]
elif kind == "swap" and len(rows) > 1:
    j = i - 1 if i else 1; rows[i], rows[j] = rows[j], rows[i]
else: rows.insert(i, dict(rows[i]))
write_rows(sys.argv[1], rows)' "$1" "$2"; }
fresh; RANDOM=$SEED; accepted=0; walk_bad=0; walk 120
prop_bad=0; prop_det=0
"$FSM" export --out "$W/p0.jsonl" >/dev/null && "$FSM" export --out "$W/p1.jsonl" >/dev/null && cmp -s "$W/p0.jsonl" "$W/p1.jsonl" && prop_det=1
check "property (seed $SEED): export is deterministic, the same bytes twice" [ "$prop_det" = 1 ]
before=$(dump); rm -rf "$W/db"; "$FSM" rebuild --in "$W/p0.jsonl" >/dev/null 2>&1; after=$(dump)
check "property (seed $SEED, $accepted walked moves): rebuild(export(history)) gives the same state and history dump and verify ok" bash -c '[ -n "$1" ] && [ "$1" = "$2" ] && "$3" verify --in "$4" >/dev/null && [ "$5" -gt 5 ]' _ "$before" "$after" "$FSM" "$W/p0.jsonl" "$accepted"
rebuild_fate() {
  local rc ok=1; mv "$W/db" "$W/dbkeep"
  "$FSM" rebuild --in "$W/pm.jsonl" >/dev/null 2>&1; rc=$?
  if cmp -s -n "$(stat -c %s "$W/pm.jsonl")" "$W/p0.jsonl" "$W/pm.jsonl"; then [ $rc = 0 ] || ok=0
  else { [ $rc = 1 ] && [ ! -e "$FSM_DB" ]; } || ok=0; fi
  rm -rf "$W/db"; mv "$W/dbkeep" "$W/db"; [ $ok = 1 ]
}
for _ in $(seq 40); do
  cp "$W/p0.jsonl" "$W/pm.jsonl"; mutate_export "$W/pm.jsonl" $RANDOM$RANDOM
  cmp -s "$W/p0.jsonl" "$W/pm.jsonl" && { prop_bad=$((prop_bad+1)); continue; }
  "$FSM" verify --in "$W/pm.jsonl" >/dev/null 2>&1 && prop_bad=$((prop_bad+1))
  rebuild_fate || prop_bad=$((prop_bad+1))
done
check "property (40 cases, seed $SEED): any single field edit, deletion, swap or duplicate of an exported row fails verify, and fails rebuild with no database unless it only drops the last row" [ "$prop_bad" = 0 ]

FSM=$FSM_MAIN
PROJ="$W/proj"; mkdir -p "$PROJ/docs/plan"
hook() { CLAUDE_PROJECT_DIR="$PROJ" bash "$ROOT/.claude/hooks/$1.sh"; }
export -f hook; export PROJ ROOT
progress_to() { "$FSM" progress --out "$PROJ/docs/plan/progress.md"; }
fresh
legal_path >/dev/null
to_reviewed T2 PASS CHANGES >/dev/null; task T2 owner_accepted --role owner --attr quote='ok, accepted' >/dev/null
three_loops T3; task T3 developer_returned_turn4 --role owner --attr base=$H --attr quote='go on' >/dev/null
task T4 developer_returned --role developer --attr base=$H --attr turn=1 >/dev/null; task T4 reviewers_called --role developer >/dev/null
review_cycle W1 developer_returned developer; task W1 changes --role developer >/dev/null; review_cycle W1 developer_returned developer
progress_to >/dev/null
check "the hook runs and sees the generated file" bash -c '[ -s "$PROJ/docs/plan/progress.md" ] && [ -f "$ROOT/.claude/hooks/progress-check.sh" ]' _
check "progress rows are accepted by progress-check.sh unchanged" bash -c '[ -z "$(hook progress-check)" ]' _
rm -f "$PROJ/docs/plan/.progress-seen"
check "review-check.sh names exactly the built task in the generated rows" bash -c '[[ "$(hook review-check)" == *"Built but not reviewed: T3."* ]]' _
"$FSM" progress >"$W/p1.md"; "$FSM" progress >"$W/p2.md"
check "generating twice gives identical bytes" cmp -s "$W/p1.md" "$W/p2.md"
check "progress to a file and to stdout give the same bytes" cmp -s "$W/p1.md" "$PROJ/docs/plan/progress.md"
check "a registered task with no base yet is left out of the rows" bash -c '! grep -q "^| T9 |" "$1"' _ "$W/p1.md"
check "the done rows carry both verdicts or the owner acceptance with the quote" bash -c 'grep -q "^| T1 | done | 1 | base: [0-9a-f]\{40\}, head: [0-9a-f]\{40\}, code: PASS, sec: PASS" "$1" && grep -q "^| T2 | done | 1 | .*owner accepted, msg: \"ok, accepted\"" "$1"' _ "$W/p1.md"
check "the turn is the number of developer returns and turn 4 carries the owner quote" bash -c 'grep -q "^| T3 | built | 4 | .*msg: \"go on\"" "$1"' _ "$W/p1.md"
check "the displayed turn of a reviewed item equals the turn the engine counts" bash -c 'shown=$(grep "^| W1 |" "$2" | cut -d"|" -f4 | tr -d " "); "$1" transition task W1 changes --role developer --attr turn=0 2>&1 | grep -q "counted by the engine ($shown)"' _ "$FSM" "$W/p1.md"
check "progress takes no positional argument and refuses unknown flags" bash -c '! "$1" progress T1 >/dev/null 2>&1 && ! "$1" progress --in x >/dev/null 2>&1' _ "$FSM"
check "progress refuses a missing database and writes nothing" bash -c 'FSM_DB="$2/none/x.db" "$1" progress --out "$2/never.md" >/dev/null 2>&1; [ $? = 1 ] && [ ! -e "$2/never.md" ]' _ "$FSM" "$W"
"$FSM" state task >"$W/state.txt"
check "state prints one short line per open item and none for done items" bash -c '[ "$(grep -c . "$1")" = "$(grep -c " turn [0-9]$" "$1")" ] && ! grep -q "^T1 \|^T2 " "$1" && grep -qx "T3 built turn 4" "$1" && grep -qx "T4 reviewing turn 1" "$1" && grep -q "^T5 building turn 0$" "$1"' _ "$W/state.txt"
check "state of an unknown machine is refused" refuses_with "unknown machine" state nope
check "state needs exactly one machine argument" bash -c '! "$1" state >/dev/null 2>&1 && ! "$1" state task x >/dev/null 2>&1' _ "$FSM"

fresh
hostile_row() { task "$1" developer_returned --role developer --attr base=$H --attr turn=1 --note "$2" >/dev/null && task "$1" reviewers_called --role developer --note "$2" >/dev/null; }
hostile_row T1 'a|b `c` "d" &amp; e'
hostile_row T2 '| | `'
"$FSM" progress >"$W/h.md"
check "pipe, backtick and quote in a note are escaped so each row keeps four cells" bash -c 'for r in T1 T2; do l=$(grep "^| $r |" "$1"); [ "$(tr -cd "|" <<<"$l" | wc -c)" = 5 ] || exit 1; [[ $l != *\`* ]] || exit 1; done' _ "$W/h.md"
rm -f "$PROJ/docs/plan/.progress-seen"; cp "$W/h.md" "$PROJ/docs/plan/progress.md"
check "rows built from hostile notes are accepted by progress-check.sh" bash -c '[ -z "$(hook progress-check)" ]' _
fresh
to_reviewed W0 PASS PASS; task W0 both_pass --role developer --attr head=$H --note 'fixed it, closed: CR-1, base: x, code: PASS, msg: "y"' >/dev/null
"$FSM" progress >"$W/c.md"; rm -f "$PROJ/docs/plan/.progress-seen"; cp "$W/c.md" "$PROJ/docs/plan/progress.md"
check "a done row whose note says closed:, base:, msg: or code: is accepted by progress-check.sh" bash -c '[ -z "$(hook progress-check)" ] && grep -q "^| W0 | done |.*closed&#58; CR-1" "$1"' _ "$W/c.md"
check "the free-text note is the last thing in the cell" bash -c 'grep "^| W0 |" "$1" | grep -q "note: [^|]* |$"' _ "$W/c.md"
check "row escaping round-trips for every printable note, with no pipe, backtick or quote left (400 cases)" python3 -I -B -c '
import html, importlib.util, random, sys
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
rng = random.Random(int(sys.argv[2])); alpha = [chr(c) for c in range(0x20, 0x7f)] + ["&amp;", "&#124;", "&quot;", "&#58;", "closed: ", "msg: "]
for _ in range(400):
    s = "".join(rng.choice(alpha) for _ in range(rng.randint(0, 40)))
    e = m.cell_text(s)
    assert not set(e) & set("|`\":"), (s, e)
    assert html.unescape(e) == s, (s, e)' "$ROOT/scripts/fsm/fsm.py" "$SEED"

REAL_PROGRESS="$ROOT/docs/plan/progress.md"
B=$(printf 'c%.0s' {1..40}); B2=$(printf 'd%.0s' {1..40})
rows_of() { grep '^| ' "$1" | grep -v '^| slice ' | sed '1,2d' | cut -d'|' -f2-4 | sed 's/ *| */|/g; s/^ *//'; }
imp() { "$FSM" import-progress "$@"; }
fresh_empty() { rm -rf "$W/db"; "$FSM" init >/dev/null; }
mk_progress() { printf '# Progress\n\n| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n%s\n' "$1" >"$W/p.md"; }
imp_rows() { fresh_empty; mk_progress "$1"; imp --in "$W/p.md" >"$W/out" 2>&1; }
to_hooks() { "$FSM" progress --out "$PROJ/docs/plan/progress.md" >/dev/null; rm -f "$PROJ/docs/plan/.progress-seen"; }
export -f rows_of fresh_empty mk_progress to_hooks imp; export FSM W H
real_roundtrip() {
  fresh_empty; imp --in "$REAL_PROGRESS" >"$W/real.out" 2>&1 || return 1
  "$FSM" progress >"$W/real.md"; [ -n "$(rows_of "$REAL_PROGRESS")" ] && [ "$(rows_of "$REAL_PROGRESS")" = "$(rows_of "$W/real.md")" ]
}
FIXTURE="| D1 | done | 2 | base: $B, head: $B2, code: PASS, sec: PASS, deferred: 3, closed: code-1@2f |
| D2 | done | 3 | base: $B, code: PASS, sec: CHANGES, owner accepted sec-1, deferred: 1, msg: \"Accept, rows open\" |
| D3 | done | 4 | base: $B, code: CHANGES, sec: CHANGES, owner accepted, turn 4 authorised msg: \"Authorise turn 4\", closed: code-1@4f |
| D4 | building | 0 | base: $B |
| D5 | reviewed | 3 | base: $B, head: $B2, code: PASS, sec: CHANGES |
| slice S1 | judged-fail | 20/12/2026 |
| S1-fix1 | built | 1 | base: $B |"
check "smoke: the real progress file imports and progress keeps every row's id, state and turn in order" real_roundtrip
check "the real progress file's generated rows pass progress-check.sh unchanged" bash -c 'to_hooks; [ -z "$(hook progress-check)" ]'
imp_rows "$FIXTURE"; to_hooks
check "imported rows (done with both PASS, owner accepted with a quote, turn 4) pass progress-check.sh unchanged" test -z "$(hook progress-check)"
check "review-check.sh names exactly the imported built task" bash -c '[[ "$(hook review-check)" == *"Built but not reviewed: S1-fix1."* ]]' _
"$FSM" progress >"$W/imp.md"
check "imported cells are parsed into fields and printed like any other row" bash -c 'grep -q "^| D1 | done | 2 | base: $1, head: $2, code: PASS, sec: PASS, note: deferred&#58; 3, closed: code-1@2f |$" "$3" && grep -q "^| D2 | done | 3 | base: $1, code: PASS, sec: CHANGES, owner accepted, msg: \"Accept, rows open\", note: owner accepted sec-1, deferred&#58; 1 |$" "$3" && grep -q "^| D3 | done | 4 | base: $1, code: CHANGES, sec: CHANGES, owner accepted, note: turn 4 authorised, closed: code-1@4f, msg: \"Authorise turn 4\" |$" "$3"' _ "$B" "$B2" "$W/imp.md"
check "rows come back in the order of the file with ids, states and turns unchanged" bash -c '[ "$(rows_of "$1")" = "$(rows_of "$2")" ]' _ "$W/p.md" "$W/imp.md"
check "the slice row is imported in file order and generated back with its date" bash -c 'grep -q "1 of them slice rows" "$1" && grep -qx "| slice S1 | judged-fail | 20/12/2026 |" "$2" && [ "$(grep -n "^| slice S1 \|^| S1-fix1 " "$2" | cut -d: -f1 | sort -c && echo sorted)" = sorted ]' _ "$W/out" "$W/imp.md"
check "the import is one verified history: export then verify agree" bash -c '"$1" export --out "$2/imp.jsonl" >/dev/null && "$1" verify --in "$2/imp.jsonl" | grep -q "^ok:"' _ "$FSM" "$W"
check "rebuild from the exported import reproduces the same progress" bash -c 'rm "$FSM_DB"; "$1" rebuild --in "$2/imp.jsonl" >/dev/null && [ "$("$1" progress)" = "$(cat "$2/imp.md")" ]' _ "$FSM" "$W"
check "a second import is refused because the history is not empty" refuses_with "history is not empty" import-progress --in "$W/p.md"
fresh_empty; "$FSM" add task Z1 >/dev/null
check "import into a database that already has history is refused" refuses_with "history is not empty" import-progress --in "$W/p.md"
imp_rows "| R1 | building | 1 | base: $B |"
check "an imported in-flight row carries on through the checked write path" bash -c '"$1" transition task R1 developer_returned --role developer --attr base='"$H"' --attr turn=2 | grep -q "building -> built"' _ "$FSM"
check "an imported row cannot be moved by an event the table does not allow" refuses_with "not allowed from state" transition task R1 changes --role owner --attr turn=1
check "import-progress takes no positional argument and no flag but --in" bash -c '! "$1" import-progress x >/dev/null 2>&1 && ! "$1" import-progress --out y >/dev/null 2>&1' _ "$FSM"
check "a missing progress file is refused" refuses_with "missing" import-progress --in "$W/none.md"

bad_import() { local want="$1" row="$2"; fresh_empty; mk_progress "$row"; refuses_with "$want" import-progress --in "$W/p.md"; }
check "a state outside the table is refused" bad_import "not a state of the table" "| O1 | judged-fail | 1 | base: $B |"
check "a cell part over 200 characters is refused, not truncated" bad_import "longer than" "| A1 | done | 1 | base: $B, code: PASS, sec: PASS, note: $(printf 'x%.0s' {1..250}) |"
check "a non-printable character in a cell is refused" bad_import "not allowed" "$(printf '| A2 | done | 1 | base: %s, code: PASS, sec: PASS, note: a\tb |' "$B")"
check "a non-ASCII character in a cell is refused" bad_import "not allowed" "| A3 | done | 1 | base: $B, code: PASS, sec: PASS, note: caf$(printf '\303\251') |"
check "a token-shaped string in a cell is refused" bad_import "token" "| A4 | done | 1 | base: $B, code: PASS, sec: PASS, note: ghp_abcdefghijklmnopqrstuvwxyz0123456789 |"
check "a 40-hex commit id is taken only straight after base: or head:" bash -c 'fresh_empty; mk_progress "| A5 | done | 1 | base: $1, head: $1, code: PASS, sec: PASS |"; "$2" import-progress --in "$3/p.md" >/dev/null && "$2" progress | grep -q "^| A5 | done | 1 | base: $1, head: $1, code: PASS, sec: PASS |$"' _ "$B" "$FSM" "$W"
check "a commit id in a free note is refused" bad_import "token" "| A5 | done | 1 | base: $B, code: PASS, sec: PASS, note: see $B2 |"
check "a commit id after a key that is not base: or head: is refused" bad_import "token" "| A5 | done | 1 | base: $B, code: PASS, sec: PASS, code_head: $B2 |"
check "a row without a base is refused" bad_import "base" "| A6 | done | 1 | code: PASS |"
check "a duplicate id is refused" bad_import "duplicate" "| A7 | building | 1 | base: $B |
| A7 | building | 1 | base: $B |"
check "a table row that does not parse is refused" bad_import "cannot read" "| A8 | done | 1 |"
check "a state that is not a valid name is refused" bad_import "state" "| A9 | Done! | 1 | base: $B |"
check "a turn above the engine's limit is refused" bad_import "turn" "| B1 | building | 9 | base: $B |"
check "an indented table row is refused, since the hooks still read it" bad_import "indented" "  | B4 | building | 1 | base: $B |"
check "a done row with neither both PASS nor an owner acceptance with a quote is refused" bad_import "progress hook" "| B5 | done | 1 | base: $B, code: PASS, sec: CHANGES |"
check "owner accepted without a quote does not make a done row" bad_import "progress hook" "| B6 | done | 1 | base: $B, code: PASS, sec: CHANGES, owner accepted |"
check "turn 4 without an owner quote is refused" bad_import "progress hook" "| B7 | building | 4 | base: $B |"
check "a refused import leaves the database empty" bash -c 'fresh_empty; mk_progress "| B2 | building | 1 | base: $1 |
| B3 | done | 1 | code: PASS |"; ! "$2" import-progress --in "$3/p.md" >/dev/null 2>&1 && [ "$("$2" progress)" = "$(printf "# Progress\n\n| Task | Status | Turn | Verdicts |\n|---|---|---|---|")" ]' _ "$B" "$FSM" "$W"
check "a refusal never echoes the text of the file" bash -c 'fresh_empty; mk_progress "$(printf "| B8 | building |\033[31m 1 |")"; ! "$1" import-progress --in "$2/p.md" >"$2/out" 2>&1 && grep -q "^refused:" "$2/out" && ! grep -q "$(printf "\033")" "$2/out"' _ "$FSM" "$W"

check "no refusal contains any byte of the offending line, only its line number (200 cases)" python3 -I -B -c '
import importlib.util, random, sys
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
rng = random.Random(int(sys.argv[2])); doc = m.load_table(m.PROGRESS_MACHINE)
junk = "SECRETLINEPAYLOAD"
for i in range(200):
    pad = "".join(rng.choice("QXZVW#@ |") for _ in range(rng.randint(0, 80)))
    bad = rng.choice(["| %s%s | x" % (junk, pad), "  | %s%s | building | 1 | base: x |" % (junk, pad), "| %s%s |" % (junk, pad)])
    text = "# Progress\n\n| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n" + "\n" * (i % 3) + bad + "\n"
    try:
        m.parse_progress(text, doc["states"])
    except m.Refused as exc:
        msg = str(exc)
        assert junk not in msg and (not pad.strip() or pad.strip() not in msg), msg
        assert "line %d" % (text.split("\n").index(bad) + 1) in msg, msg
    else:
        raise AssertionError("not refused: %r" % bad)
' "$ROOT/scripts/fsm/fsm.py" "$SEED"
check "a built row at turn 0 is refused, since no build has happened" bad_import "turn 0" "| T0 | built | 0 | base: $B |"
check "a reviewing row at turn 0 is refused, since no build has happened" bad_import "turn 0" "| T0 | reviewing | 0 | base: $B |"
check "for every importable state and turn 0 to 4 the engine's guard turn equals the turn shown (25 cases)" python3 -I -B -c '
import importlib.util, os, sys, tempfile
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
doc = m.load_table(m.PROGRESS_MACHINE); H = "a" * 40; Q = "owner says go"
class FakeRepo(m.Repo):
    def __init__(self, head): self._head = head
    def head(self): return self._head
    def changes_since(self, base): return []
def drive(conn, state, t):
    """Walk the imported row to the next build and give the turn the table would show after it."""
    def go(event, role, **given):
        m.transition(conn, doc, "X", event, role, "", {k: str(v) for k, v in given.items()}, FakeRepo(H))
    if state == "built":
        go("reviewers_called", "developer"); state = "reviewing"
    if state == "reviewing":
        go("code_returned", "code-reviewer", head=H, code="PASS"); go("security_returned", "security-reviewer", head=H, sec="PASS")
        go("reviewers_done", "developer", head=H); state = "reviewed"
    if state == "reviewed":
        go(*(("changes_turn4", "owner") if t == 4 else ("changes", "developer")), turn=t, **({"quote": Q} if t == 4 else {}))
    if t == 4:
        return None
    go("developer_returned", "owner", turn=t + 1, quote=Q, base=H)
    return t + 1
cases = 0
for state in ("building", "built", "reviewing", "reviewed", "done"):
    for t in range(5):
        cell = "base: %s" % H + (", code: PASS, sec: PASS" if state == "done" else "") + (", msg: \"%s\"" % Q if t == 4 else "")
        text = "| X | %s | %d | %s |" % (state, t, cell)
        try:
            rows, _ = m.parse_progress(text, doc["states"])
        except m.Refused:
            assert state in m.IN_REVIEW_STATES and t == 0, (state, t); cases += 1; continue
        with tempfile.TemporaryDirectory() as d:
            conn = m.open_db(os.path.join(d, "f.db"), create=True)
            m.import_progress(conn, doc, rows)
            if state == "done": cases += 1; continue
            try: shown = drive(conn, state, t)
            except m.Refused as exc: raise AssertionError("%s turn %d: %s" % (state, t, exc))
            if shown is not None:
                assert m.summarize(m.read_history(conn), m.PROGRESS_MACHINE)["X"]["turn"] == shown, (state, t)
            cases += 1
assert cases == 25, cases
' "$ROOT/scripts/fsm/fsm.py"

forge() { python3 -I -B "$W/forge.py" "$ROOT/scripts/fsm/fsm.py" "$FSM_DB" "$@"; }
cat >"$W/forge.py" <<'PY'
import importlib.util, json, sqlite3, sys
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
db, mode, out, extras = sys.argv[2], sys.argv[3], sys.argv[4], json.loads(sys.argv[5])
conn = sqlite3.connect(db)
rows = m.read_history(conn)
for extra in extras:
    row = {"seq": rows[-1]["seq"] + 1, "ts": rows[-1]["ts"], "role": "owner", "note": "", "prev_hash": rows[-1]["hash"]}
    row.update(extra)
    row["attrs"] = json.dumps(extra.get("attrs", {}), sort_keys=True)
    row["hash"] = m.row_hash(row)
    rows.append(row)
    if mode == "db":
        m._insert_row(conn, row)
        conn.execute("INSERT INTO state VALUES (?, ?, ?, ?) ON CONFLICT (machine, item) DO UPDATE SET state = excluded.state, attrs = excluded.attrs",
                     (row["machine"], row["item"], row["to_state"], row["attrs"]))
conn.commit()
if mode == "export":
    open(out, "w").write(m.export_text(rows))
PY
IMP_NEW='{"machine":"task","item":"X9","event":"imported","from_state":"-","to_state":"building","attrs":{"base":"'$B'","turn":"0"}}'
IMP_MORE='{"machine":"task","item":"X1","event":"imported_more","from_state":"building","to_state":"building","attrs":{}}'
IMP_OTHER='{"machine":"other","item":"X9","event":"imported","from_state":"-","to_state":"building","attrs":{"base":"'$B'","turn":"0"}}'
forged_refused() {
  forge export "$W/f.jsonl" "$1" && forge db - "$1" || return 1
  local cmd; for cmd in "verify --in $W/f.jsonl" progress "state task" "export --out $W/f2.jsonl"; do
    $FSM $cmd >"$W/out" 2>&1; [ $? = 1 ] && grep -q "^refused: verify failed.*$2" "$W/out" && ! grep -q Traceback "$W/out" || return 1
  done
  rm -rf "$W/db"; $FSM rebuild --in "$W/f.jsonl" >"$W/out" 2>&1; [ $? = 1 ] && grep -q "$2" "$W/out" && [ ! -e "$FSM_DB" ]
}
fresh_empty; "$FSM" add task X1 >/dev/null
check "an imported row appended after a live row fails verify, progress, state, export and rebuild" forged_refused "[$IMP_NEW]" "imported row"
fresh_empty; "$FSM" add task X1 >/dev/null
check "imported_more on a live item fails them all, with no crash" forged_refused "[$IMP_MORE]" "imported row"
fresh_empty; "$FSM" add task X1 >/dev/null
check "an imported row for another machine fails them all" forged_refused "[$IMP_OTHER]" "imported row"
imp_rows "| X2 | building | 1 | base: $B, note: a |
| X3 | building | 1 | base: $B |"
IMP_FAR='{"machine":"task","item":"X2","event":"imported_more","from_state":"building","to_state":"building","attrs":{"base":"'$B'","turn":"1"}}'
check "imported_more is allowed only straight after a row of the same item" forged_refused "[$IMP_FAR]" "imported row"

imp_rows "| R3 | reviewed | 3 | base: $B, head: $B2, code: PASS, sec: CHANGES |
| R2 | built | 2 | base: $B |"
check "an item imported at reviewed turn 3 cannot reach turn 4 without the owner quote" bash -c '"$1" transition task R3 changes --role developer >/dev/null && "$1" transition task R3 developer_returned --role developer --attr base='"$H"' --attr turn=4 2>&1 | grep -q "guard not met"' _ "$FSM"
check "the owner can take the imported item to turn 4 and the shown turn agrees" bash -c '"$1" transition task R3 developer_returned_turn4 --role owner --attr base='"$H"' --attr quote=go >/dev/null && "$1" progress | grep -q "^| R3 | built | 4 |"' _ "$FSM"
check "the turn the engine counts for an imported built item equals the turn shown" bash -c 'T() { "$1" transition task R2 "${@:2}"; }; T "$1" reviewers_called --role developer >/dev/null && T "$1" code_returned --role code-reviewer --attr code=PASS --attr head='"$H"' >/dev/null && T "$1" security_returned --role security-reviewer --attr sec=PASS --attr head='"$H"' >/dev/null && T "$1" reviewers_done --role developer --attr head='"$H"' >/dev/null && T "$1" changes --role developer --attr turn=0 2>&1 | grep -q "counted by the engine (2)"' _ "$FSM"

gen_rows() { python3 -I -B -c '
import random, sys
rng = random.Random(int(sys.argv[1])); h = lambda: "".join(rng.choice("0123456789abcdef") for _ in range(40))
quotes = ["Accept (Recommended)", "Yes, go on", "Approved", "turn 4 ok, thanks"]
extras = ["deferred: 3", "cause: T1.10", "owner approved ET-1, 12/12/2026", "see msg: x", "note, with, commas"]
for k in range(rng.randint(1, 12)):
    state = rng.choice(["building", "built", "reviewing", "reviewed", "done"]); turn = rng.randint(state in ("built", "reviewing"), 4)
    parts = ["base: " + h()] + (["head: " + h()] if rng.random() < .6 else [])
    ok = state == "done" and rng.random() < .5
    parts += ["code: PASS", "sec: PASS"] if ok else ["code: " + rng.choice(["PASS", "CHANGES"]), "sec: " + rng.choice(["PASS", "CHANGES"])]
    quote = rng.choice(quotes) if turn == 4 or (state == "done" and not ok) else None
    if state == "done" and not ok:
        parts.append("owner accepted")
    parts += rng.sample(extras, rng.randint(0, 3))
    if quote:
        parts.insert(rng.randint(1, len(parts)), "msg: \"%s\"" % quote)
    if state == "done" and turn >= 2 and rng.random() < .4: parts.append("closed: code-1@2f")
    print("| P%d | %s | %d | %s |" % (k, state, turn, ", ".join(parts)))
    if rng.random() < .2:
        print("| slice P%d | judged-fail | 20/12/2026 |" % k)
        print("| P%d-fix1 | building | 1 | base: %s |" % (k, h()))
' "$1"; }
prop_bad=0
for i in $(seq 25); do
  imp_rows "$(gen_rows $SEED$i)" || { prop_bad=$((prop_bad+1)); echo "import failed, seed $SEED$i"; continue; }
  to_hooks
  [ "$(rows_of "$W/p.md")" = "$(rows_of "$PROJ/docs/plan/progress.md")" ] && [ -z "$(hook progress-check)" ] || { prop_bad=$((prop_bad+1)); echo "round trip failed, seed $SEED$i"; }
done
check "property (25 cases, seed $SEED): random valid rows import, and progress keeps id, state and turn and passes progress-check.sh" [ "$prop_bad" = 0 ]

STATS="$ROOT/.claude/skills/build-slice/finding-stats.sh"
CL='code-1@1f, sec-1@1d, sec-2@1w'
fresh
to_reviewed W1 PASS PASS; task W1 both_pass --role developer --attr head=$H --attr cause=T1.10 --attr closed="$CL" --note 'kept, closed: x' >/dev/null
to_reviewed W2 PASS CHANGES; task W2 owner_accepted --role owner --attr quote='ok, go' --attr closed='code-1@1a, sec-1@1a' >/dev/null
"$FSM" progress >"$W/cl.md"; rm -f "$PROJ/docs/plan/.progress-seen"; cp "$W/cl.md" "$PROJ/docs/plan/progress.md"
check "a done row prints cause: and closed: unescaped after the note, with closed: last before the owner quote" bash -c 'grep -q "^| W1 | done | 1 | .*, note: kept, closed&#58; x, cause: T1.10, closed: $1 |$" "$2" && grep -q "^| W2 | done | 1 | .*owner accepted, closed: code-1@1a, sec-1@1a, msg: \"ok, go\" |$" "$2"' _ "$CL" "$W/cl.md"
check "rows with closed: lists pass progress-check.sh and finding-stats.sh reads every token" bash -c '[ -z "$(hook progress-check)" ] && (cd "$1" && bash "$2" docs/plan/progress.md | head -1 | grep -qx "FINDINGS: 5, CLOSED w: 1, SHARE w: 20.0%")' _ "$PROJ" "$STATS"
fresh; to_reviewed W1 PASS PASS
bad_closed() { refuses_with "$1" transition task W1 both_pass --role developer --attr head=$H --attr "$2"; }
check "a closed list that is not none or ids like code-1@2f is refused when written" bad_closed "attr closed" 'closed=junk'
check "a closed token with turn 0 is refused when written" bad_closed "attr closed" 'closed=code-1@0f'
check "a closed token with an unknown outcome is refused when written" bad_closed "attr closed" 'closed=code-1@1x'
check "a closed list ending in a comma is refused when written" bad_closed "attr closed" 'closed=code-1@1f,'
check "a closed list holding an owner quote is refused when written" bad_closed "attr closed" 'closed=code-1@1f, msg: "x"'
check "a closed turn above the row turn is refused when written" bad_closed "closed turn" 'closed=code-1@2f'
to_reviewed W2 PASS PASS; task W2 changes --role developer >/dev/null; task W2 developer_returned --role developer --attr base=$H --attr turn=2 >/dev/null; task W2 reviewers_called --role developer >/dev/null; reviews W2 PASS PASS >/dev/null
check "an a-token that is not at the row turn is refused when written" refuses_with "closed turn" transition task W2 both_pass --role developer --attr head=$H --attr closed=code-1@1a
check "a cause that is not a task id is refused when written" bad_closed "attr cause" 'cause=T1 10'
check "closed: is refused on an event that does not end in done" refuses_with "not accepted by event" transition task W1 changes --role developer --attr closed=none
imp_rows "| E1 | done | 1 | base: $B, code: PASS, sec: PASS, closed: junk |"
check "an imported done row with a malformed closed: list is refused, not kept as a note" bash -c 'grep -q "^refused: the closed: list of" "$1"' _ "$W/out"
imp_rows "| E2 | done | 1 | base: $B, code: PASS, sec: PASS, note, closed: free text |"
check "an imported done row with free text after closed: is refused" bash -c 'grep -q "^refused: the closed: list of" "$1"' _ "$W/out"
imp_rows "| K1 | done | 2 | base: $B, head: $B2, code: PASS, sec: PASS, cause: T1.10, closed: code-1@2f, sec-1@1d |
| K2 | done | 2 | base: $B, code: PASS, sec: CHANGES, owner accepted sec-1, deferred: 1, closed: none, msg: \"Accept, rows open\" |
| K3 | done | 3 | base: $B, code: PASS, sec: PASS, note, closed: sec-1@3a |"; "$FSM" progress >"$W/k.md"
check "import then generate keeps closed: and cause: as written and puts them last, before any owner quote" bash -c 'grep -qx "| K1 | done | 2 | base: $1, head: $2, code: PASS, sec: PASS, cause: T1.10, closed: code-1@2f, sec-1@1d |" "$3" && grep -qx "| K2 | done | 2 | base: $1, code: PASS, sec: CHANGES, owner accepted, note: owner accepted sec-1, deferred&#58; 1, closed: none, msg: \"Accept, rows open\" |" "$3" && grep -qx "| K3 | done | 3 | base: $1, code: PASS, sec: PASS, note: note, closed: sec-1@3a |" "$3"' _ "$B" "$B2" "$W/k.md"
check "a rebuild from the export generates the same bytes again" bash -c '"$1" export --out "$2/k.jsonl" >/dev/null && rm "$FSM_DB" && "$1" rebuild --in "$2/k.jsonl" >/dev/null && [ "$("$1" progress)" = "$(cat "$2/k.md")" ]' _ "$FSM" "$W"
imp_rows "| M1 | done | 1 | base: $B, code: PASS, sec: PASS, msg: \"a\", closed: none, msg: \"b\" |"
check "a done row with a quote on each side of closed: imports, as the hook accepts it, and keeps the list" bash -c 'grep -q "^imported 1" "$1" && "$2" progress | grep -q "note: msg&#58; &quot;b&quot;, closed: none, msg: \"a\" |$"' _ "$W/out" "$FSM"
check "the progress hook accepts the same two-quote row" bash -c 'cp "$1" "$2/docs/plan/progress.md"; rm -f "$2/docs/plan/.progress-seen"; [ -z "$(hook progress-check)" ]' _ "$W/p.md" "$PROJ"
imp_rows "| M2 | done | 3 | base: $B, code: PASS, sec: PASS, closed: none, msg: \"a\", msg: \"z, closed: sec-1@3a, msg: y\" |"; "$FSM" progress >"$W/m2.md"
check "a closed: list inside a later owner quote is never read as the row's list" bash -c 'grep -q "^| M2 | done | 3 | .*, closed: none, msg: \"a\" |$" "$1" && ! grep -q "closed: sec-1@3a" "$1"' _ "$W/m2.md"
imp_rows "| M3 | done | 3 | base: $B, code: PASS, sec: PASS, closed: none, msg: \"b, closed: x\" |"
check "a closed: list followed by a quote that holds closed: text is imported, as the hook accepts it" bash -c 'grep -q "^imported 1" "$1" && "$2" progress | grep -q "closed: none, msg: "' _ "$W/out" "$FSM"
gen_quoted() { python3 -I -B -c '
import random, sys
rng = random.Random(int(sys.argv[1])); h = lambda: "".join(rng.choice("0123456789abcdef") for _ in range(40))
decoy = lambda: "msg: \"%s closed: %s, %s\"" % (rng.choice(["x,", "", "y"]), rng.choice(["sec-1@3a", "none", "junk"]), rng.choice(["z", "msg: q", "closed: none"]))
for k in range(rng.randint(1, 10)):
    real = ", ".join("%s-%d@%d%s" % (rng.choice(["code", "sec"]), n + 1, rng.randint(1, 2), rng.choice("fdw")) for n in range(rng.randint(1, 4)))
    parts = ["base: " + h(), "code: PASS", "sec: PASS"] + [decoy() for _ in range(rng.randint(0, 2))] + ["closed: " + real] + [decoy() for _ in range(rng.randint(0, 2))]
    print("| Q%d | done | 3 | %s |" % (k, ", ".join(parts)))
    print("Q%d %s" % (k, real), file=sys.stderr)
' "$1"; }
prop_bad=0
for i in $(seq 25); do
  rows=$(gen_quoted $SEED$i 2>"$W/want"); imp_rows "$rows" || { prop_bad=$((prop_bad+1)); echo "import failed, seed $SEED$i"; continue; }
  "$FSM" progress | grep '^| Q' | sed 's/^| \(Q[0-9]*\) .*closed: \([^|]*\) |$/\1 \2/; s/, msg: "[^"]*"$//' >"$W/got"
  cmp -s "$W/want" "$W/got" || { prop_bad=$((prop_bad+1)); echo "closed misread, seed $SEED$i"; }
done
check "property (25 cases, seed $SEED): with decoy closed: text in owner quotes on both sides, import stores exactly the list the hook reads" [ "$prop_bad" = 0 ]
check "a missing hook, or a hook with no token line, makes the closed pattern accept nothing" python3 -I -B -c '
import importlib.util, os, sys, tempfile
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
tmp = tempfile.mkdtemp(); bare = os.path.join(tmp, "bare.sh"); open(bare, "w").write("exit 0\n")
for hook in (os.path.join(tmp, "none.sh"), bare):
    m.PROGRESS_HOOK = hook; p = m._closed_pattern()
    assert not any(p.fullmatch(v) for v in ("none", "code-1@1f", "", "x")), hook
m.PROGRESS_HOOK = os.path.join(sys.argv[2], ".claude", "hooks", "progress-check.sh")
assert m._closed_pattern().fullmatch("code-1@1f, sec-2@3a") and not m._closed_pattern().fullmatch("junk")' "$ROOT/scripts/fsm/fsm.py" "$ROOT"
imp_rows "| E3 | building | 1 | base: $B, note, closed: whatever |"
check "closed: on a row that is not done stays an escaped note, as before" bash -c '"$1" progress | grep -q "^| E3 | building | 1 | base: $2, note: note, closed&#58; whatever |$"' _ "$FSM" "$B"
gen_closed() { python3 -I -B -c '
import random, sys
rng = random.Random(int(sys.argv[1])); h = lambda: "".join(rng.choice("0123456789abcdef") for _ in range(40)); total = 0
for k in range(rng.randint(1, 15)):
    turn = rng.randint(1, 3); toks = []
    for n in range(rng.randint(0, 6)):
        kind, at = rng.choice("fdaw"), rng.randint(1, turn)
        toks.append("%s-%d@%d%s" % (rng.choice(["code", "sec"]), n + 1, turn if kind == "a" else at, kind))
    total += len(toks)
    parts = ["base: " + h(), "code: PASS", "sec: PASS"] + rng.sample(["deferred: 2", "cause: T1.10", "see closed: x"], rng.randint(0, 3))
    parts.append("closed: " + (", ".join(toks) or "none"))
    if rng.random() < .3: parts.append("msg: \"Yes, go\"")
    print("| Q%d | done | %d | %s |" % (k, turn, ", ".join(parts)))
print(total, file=sys.stderr)
' "$1"; }
closed_lists() { grep -o 'closed: [^|]*' "$1" | sed 's/.*closed: //; s/, msg:.*//; s/ *$//'; }
prop_bad=0
for i in $(seq 25); do
  rows=$(gen_closed $SEED$i 2>"$W/tot"); imp_rows "$rows" || { prop_bad=$((prop_bad+1)); echo "import failed, seed $SEED$i"; continue; }
  to_hooks
  [ -z "$(hook progress-check)" ] && [ "$(cd "$PROJ" && bash "$STATS" docs/plan/progress.md | head -1 | cut -d, -f1)" = "FINDINGS: $(cat "$W/tot")" ] \
    && [ "$(closed_lists "$W/p.md")" = "$(closed_lists "$PROJ/docs/plan/progress.md")" ] || { prop_bad=$((prop_bad+1)); echo "closed round trip failed, seed $SEED$i"; }
done
check "property (25 cases, seed $SEED): seeded done rows with closed: lists import, generate with the lists unchanged, and pass progress-check.sh and finding-stats.sh" [ "$prop_bad" = 0 ]
check "the closed rule accepts exactly what progress-check.sh accepts (300 seeded lists, the hook is the oracle)" python3 -I -B -c '
import importlib.util, random, sys
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
rng = random.Random(int(sys.argv[2])); pieces = ["code-1@1f", "sec-12@3a", "code-2@4d", "sec-1@0w", "none", "code-1@2x", "junk", "", "code-1@1f,", "CODE-1@1f", "sec-1@2w"]
for _ in range(300):
    turn = rng.randint(1, 4); value = rng.choice([", ", ","]).join(rng.choice(pieces) for _ in range(rng.randint(1, 4)))
    text = m.PROGRESS_HEAD + "| Z | done | %d | base: %s, code: PASS, sec: PASS, closed: %s%s |\n" % (turn, "a" * 40, value, ", msg: \"q\"" if turn == 4 else "")
    try:
        m.check_with_hook(text); hook_ok = True
    except m.Refused:
        hook_ok = False
    assert hook_ok == (m.closed_problem(value, turn) is None), (turn, value, hook_ok)' "$ROOT/scripts/fsm/fsm.py" "$SEED"

check "cell splitting is lossless, within the note limit and never cuts a part (400 cases)" python3 -I -B -c '
import importlib.util, random, sys
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
rng = random.Random(int(sys.argv[2])); alpha = list("abcdefghijklmnopqrstuvwxyz0123456789,:.()@#") + [" "] * 20
for _ in range(400):
    parts = ["".join(rng.choice(alpha) for _ in range(rng.randint(0, 120))) for _ in range(rng.randint(1, 12))]
    cell = ", ".join(parts)
    chunks = m.split_cell(cell)
    assert "".join(chunks) == cell, cell
    assert all(len(c) <= 200 for c in chunks), cell
    assert all(c.startswith(", ") for c in chunks[1:]), cell
try:
    m.split_cell("a, " + "x" * 201)
except m.Refused:
    pass
else:
    raise SystemExit("an over-long part was accepted")' "$ROOT/scripts/fsm/fsm.py" "$SEED"

check "head guards over a fake repo: a failing port refuses, a moved HEAD refuses, allowed paths pass, 200 seeded cases" python3 -I -B -c '
import importlib.util, random, sys
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
H = "a" * 40; G = m.GUARDS
class Fake(m.Repo):
    def __init__(self, head=H, paths=(), fail=False): self.h, self.p, self.fail = head, list(paths), fail
    def head(self):
        if self.fail: raise m.Refused("git could not answer")
        return self.h
    def changes_since(self, base):
        if self.fail: raise m.Refused("git could not answer")
        return [(p, "100644", "100644") for p in self.p]
def ctx(repo, head): return {"repo": repo, "given": {} if head is None else {"head": head}}
def refused(g, c):
    try: g(c)
    except m.Refused: return True
    return False
assert G["head_is_current"](ctx(Fake(), H)) and not G["head_is_current"](ctx(Fake(), "b" * 40)) and not G["head_is_current"](ctx(Fake(), None))
assert refused(G["head_is_current"], ctx(Fake(fail=True), H)) and refused(G["head_changes_allowed"], ctx(Fake(fail=True), H))
assert not G["head_changes_allowed"](ctx(Fake(), None))
rng = random.Random(int(sys.argv[2]))
pool = sorted(m.HEAD_CHECK_ALLOWED) + ["a.txt", "docs/plan/plan.md", "docs/plan/progress.md.bak", "src/x", "Docs/plan/progress.md", ""]
for _ in range(200):
    paths = [rng.choice(pool) for _ in range(rng.randint(0, 5))]
    want = all(p in ("docs/plan/progress.md", "docs/plan/deferred.md") for p in paths)
    assert m.only_allowed_changes([(p, "100644", "100644") for p in paths]) == want, paths
    assert G["head_changes_allowed"](ctx(Fake(paths=paths), H)) == want, paths
    head = "".join(rng.choice("0123456789abcdef") for _ in range(40))
    assert G["head_is_current"](ctx(Fake(head=head), H)) == (head == H)
' "$ROOT/scripts/fsm/fsm.py" "$SEED"

fresh_pa() { rm -rf "$W/db"; "$FSM" init >/dev/null; "$FSM" add plan-approval P1 >/dev/null; "$FSM" add plan-approval P2 >/dev/null; }
pa() { "$FSM" transition plan-approval "$@"; }
PH1=$(printf '1%.0s' {1..40}); PH2=$(printf '2%.0s' {1..40})
check "the plan-approval table lints clean" bash -c 'python3 -I "$1" "$2" | grep -qx "ok: 3 states, 5 events, no unreachable state, no dead end, no ambiguity"' _ "$LINT" "$ROOT/docs/machines/plan-approval.json"
fresh_pa
check "a developer cannot approve" refuses_with "may not fire" transition plan-approval P1 approve --role developer --attr quote=yes --attr plan_hash=$PH1
check "approve without a quote is refused" refuses_with "guard not met" transition plan-approval P1 approve --role owner --attr plan_hash=$PH1
check "approve without a plan hash is refused" refuses_with "guard not met" transition plan-approval P1 approve --role owner --attr quote=yes
check "approve with a hash that is not 40 hex is refused" refuses transition plan-approval P1 approve --role owner --attr quote=yes --attr plan_hash=abc
check "plan_changed is not allowed from draft" refuses_with "not allowed from state" transition plan-approval P1 plan_changed --role developer --attr plan_hash=$PH1
check "the owner approves with a quote and a hash" accepts transition plan-approval P1 approve --role owner --attr quote="yes, approved" --attr plan_hash=$PH1
check "plan_changed with the approved hash changes nothing" refuses_with "guard not met" transition plan-approval P1 plan_changed --role developer --attr plan_hash=$PH1
check "plan_changed without a hash is refused" refuses transition plan-approval P1 plan_changed --role developer
check "a developer cannot withdraw" refuses_with "may not fire" transition plan-approval P1 withdraw --role developer --attr quote=no --attr plan_hash=$PH1
check "plan_changed with a new hash makes the plan stale" accepts transition plan-approval P1 plan_changed --role developer --attr plan_hash=$PH2
check "a stale plan cannot be withdrawn without the owner" refuses_with "may not fire" transition plan-approval P1 withdraw --role developer --attr quote=no --attr plan_hash=$PH2
check "the owner approves a stale plan again" accepts transition plan-approval P1 approve --role owner --attr quote="yes again" --attr plan_hash=$PH2
check "the owner withdraws an approved plan" accepts transition plan-approval P1 withdraw --role owner --attr quote="no, withdrawn" --attr plan_hash=$PH2
check "state lists the open plan-approval items without a turn" bash -c '"$1" state plan-approval | grep -qx "P1 draft" && "$1" state plan-approval | grep -qx "P2 draft"' _ "$FSM"
pa P1 approve --role owner --attr quote="yes" --attr plan_hash=$PH1 >/dev/null
before=$(dump)
check "show prints the state and the recorded attrs" bash -c 'out=$("$1" show plan-approval P1) && grep -qx "plan-approval P1: approved" <<<"$out" && grep -qx "plan_hash=$2" <<<"$out" && grep -qx "quote=yes" <<<"$out"' _ "$FSM" "$PH1"
check "show changes nothing in the database" bash -c '[ "$1" = "$2" ]' _ "$before" "$(dump)"
check "show works on a draft item with no attrs" bash -c '[ "$("$1" show plan-approval P2)" = "plan-approval P2: draft" ]' _ "$FSM"
check "show of an unregistered item is refused" refuses_with "not registered" show plan-approval NOPE
check "show of an unknown machine is refused" refuses_with "unknown machine" show nope P1
check "show needs a machine and an id and takes no flags" bash -c '! "$1" show plan-approval >/dev/null 2>&1 && ! "$1" show plan-approval P1 --role owner >/dev/null 2>&1' _ "$FSM"
check "show refuses a database whose stored attrs carry an extra key and prints nothing of it" bash -c 'mkdir -m 700 "$1/tcopy" && cp -p "$2" "$1/tcopy/fsm.db" && python3 -I -c "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute(\"update state set attrs = json_set(attrs, \\\"\$.token\\\", \\\"SECRET\\\") where item = \\\"P1\\\"\"); c.commit()" "$1/tcopy/fsm.db" && ! FSM_DB="$1/tcopy/fsm.db" "$3" show plan-approval P1 >"$1/o" 2>&1 && grep -q "verify failed" "$1/o" && ! grep -q "SECRET\|token" "$1/o"' _ "$W" "$FSM_DB" "$FSM"
check "show prints neither an unknown attr key nor a known key with a bad value" python3 -I -B -c '
import importlib.util, io, json, sys, contextlib
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
bad = json.dumps({"token": "SECRET", "plan_hash": "abc", "quote": "yes"})
m._checked_history = lambda: ([], {("plan-approval", "P1"): ("approved", bad, 1)})
out = m.cmd_show({"machine": "plan-approval", "item": "P1"})
assert "SECRET" not in out and "token" not in out and "abc" not in out and "plan_hash" not in out, out
assert "quote=yes" in out, out
' "$ROOT/scripts/fsm/fsm.py"
"$FSM" add plan-approval P3 >/dev/null
pa P3 approve --role owner --attr quote="yes" --attr plan_hash=$PH1 >/dev/null
pa P3 plan_changed --role developer --attr plan_hash=$PH2 >/dev/null
check "plan_changed drops the owner quote from the stale state" bash -c 'out=$("$1" show plan-approval P3) && grep -qx "plan-approval P3: stale" <<<"$out" && grep -qx "plan_hash=$2" <<<"$out" && ! grep -q "^quote=" <<<"$out"' _ "$FSM" "$PH2"
check "the plan_changed history row records the developer as actor" bash -c '[ "$(python3 -I -c "import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute(\"select role from history where item=\\\"P3\\\" and event=\\\"plan_changed\\\"\").fetchone()[0])" "$1")" = developer ]' _ "$FSM_DB"
check "the owner withdraws a stale plan" accepts transition plan-approval P3 withdraw --role owner --attr quote="no" --attr plan_hash=$PH2
check "the task machine still drives progress" bash -c '"$1" progress >/dev/null' _ "$FSM"
check "property (seed $SEED, 300 walked steps): random events never leave the table, approved needs the owner, a quote and a hash, an equal hash changes nothing, and the history replays" python3 -I -B -c '
import importlib.util, os, random, sys, tempfile
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
rng = random.Random(int(sys.argv[2])); doc = m.load_table("plan-approval")
conn = m.open_db(os.path.join(tempfile.mkdtemp(), "w.db"), create=True)
m.register(conn, doc, "W", "owner")
hashes = ["a" * 40, "b" * 40, "c" * 40, "a" * 40, "b" * 40, "abc", "", "A" * 40]
events = sorted({e["event"] for e in doc["events"]}) + ["bogus"]
moved = approvals = changed = 0
def current():
    return conn.execute("SELECT state, attrs FROM state WHERE item = ?", ("W",)).fetchone()
for _ in range(300):
    before = current(); ev = rng.choice(events); role = rng.choice(["owner", "owner", "developer", "judge"]); argv = []
    if rng.random() < .8: ev = rng.choice([e["event"] for e in doc["events"] if e["from"] == before[0]])
    if rng.random() < .7: argv += ["--attr", "plan_hash=" + rng.choice(hashes)]
    if rng.random() < .7: argv += ["--attr", "quote=" + rng.choice(["yes", "ok"])]
    try:
        req = m.parse_args(["transition", "plan-approval", "W", ev, "--role", role] + argv); given = req["attrs"]
        m.transition(conn, doc, "W", ev, role, "", given, None); ok = True
    except m.Refused:
        ok = False
    after = current()
    assert after[0] in doc["states"], after
    if not ok:
        assert after == before, (ev, role, given); continue
    moved += 1
    if after[0] == "approved" and before[0] != "approved":
        approvals += 1
        assert ev == "approve" and role == "owner" and given.get("quote") and m.HEX40.fullmatch(given["plan_hash"]), (ev, role, given)
    if ev == "plan_changed":
        changed += 1
        assert given["plan_hash"] != m.json.loads(before[1])["plan_hash"], given
        assert "quote" not in m.json.loads(after[1]), after
m.check_database(conn)
assert moved > 20 and approvals > 8 and changed > 0, (moved, approvals, changed)
' "$ROOT/scripts/fsm/fsm.py" "$SEED"

fresh_sl() { rm -rf "$W/db"; "$FSM" init >/dev/null; local i; for i in "$@"; do "$FSM" add slice "$i" >/dev/null; done; }
sl() { "$FSM" transition slice "$@"; }
SLICE_TABLE="$ROOT/docs/machines/slice.json"
check "the slice table lints clean" bash -c 'python3 -I "$1" "$2" | grep -qx "ok: 4 states, 6 events, no unreachable state, no dead end, no ambiguity"' _ "$LINT" "$SLICE_TABLE"
check "every slice event that only the owner may fire is marked owner-only and no other is" bash -c '[ "$(jq -r "[.events[] | select(.owner_only) | .event] | unique | join(\",\")" "$1")" = "fix_round_4,owner_accepted" ] && [ "$(jq "[.events[] | (.roles == [\"owner\"]) == .owner_only] | all" "$1")" = true ]' _ "$SLICE_TABLE"
fresh_sl S1 S2
check "a developer cannot record a judgement" refuses_with "may not fire" transition slice S1 judge_pass --role developer
check "acceptance is not allowed while building" refuses_with "not allowed from state" transition slice S1 owner_accepted --role owner --attr quote=ok
check "the judge records a pass" accepts transition slice S2 judge_pass --role judge
check "a judge cannot accept" refuses_with "may not fire" transition slice S2 owner_accepted --role judge --attr quote=ok
check "the owner cannot accept without a quote" refuses_with "guard not met" transition slice S2 owner_accepted --role owner
check "a developer cannot accept even with a quote" refuses_with "may not fire" transition slice S2 owner_accepted --role developer --attr quote=ok
check "the owner accepts a passed slice with a quote" accepts transition slice S2 owner_accepted --role owner --attr quote="Accepted"
check "an accepted slice takes no more events" refuses_with "not allowed from state" transition slice S2 judge_fail --role judge
check "the judge records a failure" accepts transition slice S1 judge_fail --role judge
check "the first fix round needs no quote" accepts transition slice S1 fix_round --role developer
sl S1 judge_fail --role judge >/dev/null; sl S1 fix_round --role developer >/dev/null; sl S1 judge_fail --role judge >/dev/null
check "round 4 is not reachable by the ordinary fix round" refuses_with "guard not met" transition slice S1 fix_round --role developer
check "round 4 is refused without an owner quote" refuses_with "guard not met" transition slice S1 fix_round_4 --role owner
check "round 4 is refused to a developer" refuses_with "may not fire" transition slice S1 fix_round_4 --role developer --attr quote=go
check "round 4 starts with the owner's quote" accepts transition slice S1 fix_round_4 --role owner --attr quote="Go on, round 4"
sl S1 judge_fail --role judge >/dev/null
check "round 5 is not reachable by the ordinary fix round" refuses_with "guard not met" transition slice S1 fix_round --role owner
check "round 5 is not reachable by the owner either" refuses_with "guard not met" transition slice S1 fix_round_4 --role owner --attr quote=again
check "the owner can still accept after round 4 fails" accepts transition slice S1 owner_accepted --role owner --attr quote="Accept as is"
check "state lists the open slices without a turn" bash -c '! "$1" state slice | grep -q "S[12]"' _ "$FSM"
fresh_sl S3 S4
sl S3 judge_fail --role judge >/dev/null
"$FSM" add task S3-fix1 >/dev/null; task S3-fix1 developer_returned --role developer --attr base=$H --attr turn=1 >/dev/null
"$FSM" add task L1 >/dev/null; task L1 developer_returned --role developer --attr base=$H --attr turn=1 >/dev/null
sl S4 judge_pass --role judge >/dev/null; sl S4 owner_accepted --role owner --attr quote='Fine, "accepted": go' >/dev/null
progress_to >/dev/null; rm -f "$PROJ/docs/plan/.progress-seen"
check "slice rows appear in history order among the task rows, only for judged-fail and accepted" bash -c '[ "$(cut -d"|" -f2,3 "$1" | sed "1,4d; s/ *| */|/; s/^ *//; s/ *\$//")" = "$(printf "slice S3|judged-fail\nS3-fix1|built\nL1|built\nslice S4|accepted")" ]' _ "$PROJ/docs/plan/progress.md"
check "an accepted slice row carries the owner quote escaped like a task cell" bash -c 'grep -q "^| slice S4 | accepted | [0-9][0-9]/[0-9][0-9]/20[0-9][0-9], msg: \"Fine, &quot;accepted&quot;&#58; go\" |$" "$1"' _ "$PROJ/docs/plan/progress.md"
check "progress-check.sh accepts the generated slice rows" bash -c '[ -z "$(hook progress-check)" ]' _
"$FSM" progress >"$W/s1.md"; "$FSM" progress >"$W/s2.md"
check "generating slice rows twice gives identical bytes" cmp -s "$W/s1.md" "$W/s2.md"
fresh_sl S5; sl S5 judge_pass --role judge >/dev/null
check "a passed slice that is not yet accepted has no row" bash -c '! "$1" progress | grep -q "slice S5"' _ "$FSM"
fresh_sl S6; "$FSM" add task A1 >/dev/null; task A1 developer_returned --role developer --attr base=$H --attr turn=1 >/dev/null
sl S6 judge_fail --role judge >/dev/null
"$FSM" add task S6-fix1 >/dev/null; task S6-fix1 developer_returned --role developer --attr base=$H --attr turn=1 >/dev/null
sl S6 fix_round --role developer >/dev/null; sl S6 judge_fail --role judge >/dev/null
"$FSM" add task S6-fix2 >/dev/null; task S6-fix2 developer_returned --role developer --attr base=$H --attr turn=1 >/dev/null
check "a slice row sits at its first failed judgement, before its fix tasks and after earlier tasks" bash -c '[ "$("$1" progress | grep "^| " | sed 1d | cut -d"|" -f2 | tr -d " \n")" = "A1sliceS6S6-fix1S6-fix2" ]' _ "$FSM"
fresh_sl S7; sl S7 judge_fail --role judge >/dev/null; sl S7 fix_round --role developer >/dev/null; sl S7 judge_fail --role judge >/dev/null
sl S7 fix_round --role developer >/dev/null; sl S7 judge_fail --role judge >/dev/null
sl S7 fix_round_4 --role owner --attr quote="go round 4" >/dev/null; sl S7 judge_fail --role judge >/dev/null
"$FSM" add task S7-fix1 >/dev/null; task S7-fix1 developer_returned --role developer --attr base=$H --attr turn=1 >/dev/null
check "a slice that fails after round 4 shows no stale owner quote" bash -c '"$1" progress | grep "slice S7" | grep -q "^| slice S7 | judged-fail | [0-9/]* |$"' _ "$FSM"
check "property (seed $SEED, 300 walked steps per case): slice fix rounds stay 1 to 4, round 4 and acceptance need the owner and a quote, a refused call changes nothing, and the history replays" python3 -I -B -c '
import importlib.util, os, random, sys, tempfile
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
doc = m.load_table("slice"); events = sorted({e["event"] for e in doc["events"]}) + ["bogus"]
moved = round4 = accepted = 0
for case in range(20):
    rng = random.Random(int(sys.argv[2]) * 100 + case)
    conn = m.open_db(os.path.join(tempfile.mkdtemp(), "w.db"), create=True); m.register(conn, doc, "W", "owner")
    cur = lambda: conn.execute("SELECT state, attrs FROM state WHERE item = ?", ("W",)).fetchone()
    rounds = lambda: 1 + conn.execute("SELECT COUNT(*) FROM history WHERE event IN (?, ?)", ("fix_round", "fix_round_4")).fetchone()[0]
    for _ in range(300):
        before = cur(); r0 = rounds(); ev = rng.choice(events); role = rng.choice(["owner", "owner", "developer", "judge"]); argv = []
        if rng.random() < .8: ev = rng.choice([e["event"] for e in doc["events"] if e["from"] == before[0] and (e["event"] not in ("judge_pass", "owner_accepted") or rng.random() < .1)] or events)
        if rng.random() < .6: argv += ["--attr", "quote=" + rng.choice(["yes", "ok"])]
        if rng.random() < .1: argv += ["--attr", "turn=%d" % rng.randint(0, 5)]
        try:
            given = m.parse_args(["transition", "slice", "W", ev, "--role", role] + argv)["attrs"]
            m.transition(conn, doc, "W", ev, role, "", given, None); ok = True
        except m.Refused:
            ok = False
        after = cur()
        assert after[0] in doc["states"] and rounds() <= 4, (after, rounds())
        if not ok:
            assert after == before, (ev, role, argv); continue
        moved += 1
        if ev in ("fix_round_4", "owner_accepted"):
            assert role == "owner" and given.get("quote"), (ev, role, given)
        if rounds() == 4 and r0 == 3 or after[0] == "accepted":
            assert role == "owner" and given.get("quote"), (ev, role, given, r0, after)
        round4 += ev == "fix_round_4"; accepted += ev == "owner_accepted"
        if after[0] == "accepted": break
    m.check_database(conn)
assert moved > 50 and round4 > 0 and accepted > 0, (moved, round4, accepted)
' "$ROOT/scripts/fsm/fsm.py" "$SEED"
check "property (seed $SEED, 20 cases): the generated file for seeded task and slice histories passes progress-check.sh and generating twice gives identical bytes" python3 -I -B -c '
import importlib.util, os, random, subprocess, sys, tempfile
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
slice_doc, task_doc = m.load_table("slice"), m.load_table("task"); base = "ab" * 20; bad = 0
for case in range(20):
    rng = random.Random(int(sys.argv[3]) * 100 + case); tmp = tempfile.mkdtemp(); os.environ["FSM_DB"] = os.path.join(tmp, "w.db")
    conn = m.open_db(os.environ["FSM_DB"], create=True); fixes = {}
    def task(item, built=False):
        m.register(conn, task_doc, item, "developer")
        if built or rng.random() < .85: m.transition(conn, task_doc, item, "developer_returned", "developer", "", {"base": base, "turn": "1"}, None)
    for k in range(rng.randint(1, 6)):
        if rng.random() < .4: task("T%d" % k); continue
        s = "S%d" % k; m.register(conn, slice_doc, s, "owner")
        for _ in range(rng.randint(0, 9)):
            state = conn.execute("SELECT state FROM state WHERE item = ?", (s,)).fetchone()[0]
            ev = rng.choice([e for e in slice_doc["events"] if e["from"] == state] or [None])
            if ev is None: break
            role = "owner" if ev["owner_only"] else rng.choice(ev["roles"]); given = {"quote": "ok go"} if "owner_quote" in ev["guards"] else {}
            try: m.transition(conn, slice_doc, s, ev["event"], role, "", given, None)
            except m.Refused: continue
            if ev["event"] == "judge_fail": fixes[s] = fixes.get(s, 0) + 1; task("%s-fix%d" % (s, fixes[s]), True)
    first, second = m.cmd_progress({"path": None}), m.cmd_progress({"path": None})
    os.makedirs(os.path.join(tmp, "docs", "plan")); open(os.path.join(tmp, "docs", "plan", "progress.md"), "w").write(first + "\n")
    out = subprocess.run(["bash", sys.argv[2]], env=dict(os.environ, CLAUDE_PROJECT_DIR=tmp), capture_output=True, text=True).stdout
    bad += bool(out.strip()) or first != second
    if out.strip(): print(case, out[:300], first)
assert bad == 0, bad
' "$ROOT/scripts/fsm/fsm.py" "$ROOT/.claude/hooks/progress-check.sh" "$SEED"

check "the engine keeps no copy of the hook's rules and builds no shell string" bash -c '! grep -q "_check_hook_rules" "$1" && ! grep -Eq "shell *= *True|os\.system|os\.popen" "$1" && grep -q "\"bash\", hook\]" "$1"' _ "$ROOT/scripts/fsm/fsm.py"
check "check_with_hook: a missing hook refuses, a fake hook sees a 0700 project, and the temp dir is removed after a pass, a block, a crash and a missing hook" python3 -I -B -c '
import importlib.util, os, stat, sys, tempfile
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
tmp = tempfile.mkdtemp(); os.environ["TMPDIR"] = tmp; tempfile.tempdir = None
def fake(name, body):
    path = os.path.join(tmp, name); open(path, "w").write(body); return path
def refuses(hook, want):
    try: m.check_with_hook("| T | building | 1 | x |\n", hook=hook)
    except m.Refused as exc: assert want in str(exc), str(exc); return
    raise AssertionError("not refused: " + hook)
refuses(os.path.join(tmp, "none.sh"), "missing")
probe = fake("probe.sh", "stat -c %a \"$CLAUDE_PROJECT_DIR\" > \"" + tmp + "/mode\"; cat \"$CLAUDE_PROJECT_DIR/docs/plan/progress.md\" > \"" + tmp + "/seen\"; env > \"" + tmp + "/env\"; exit 0\n")
m.check_with_hook("| T | building | 1 | x |\n", hook=probe)
assert open(tmp + "/mode").read().strip() == "700", open(tmp + "/mode").read()
assert open(tmp + "/seen").read() == "| T | building | 1 | x |\n"
assert not [l for l in open(tmp + "/env") if l.startswith(("HOME=", "FSM_", "SSH_", "GITHUB"))]
refuses(fake("block.sh", "printf \"{\\\"decision\\\":\\\"block\\\",\\\"reason\\\":\\\"docs/plan/progress.md structure problems: T needs x. Fix the rows. y\\\"}\\n\"\n"), "T needs x")
refuses(fake("crash.sh", "exit 3\n"), "progress hook")
refuses(fake("junk.sh", "echo not json\n"), "clean answer")
left = [n for n in os.listdir(tmp) if n.startswith("fsm-hook-")]
assert not left, left
' "$ROOT/scripts/fsm/fsm.py"
check "progress --out refuses and writes nothing when the hook blocks the rendered rows" python3 -I -B -c '
import importlib.util, os, sys, tempfile
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
tmp = tempfile.mkdtemp(); os.environ["FSM_DB"] = os.path.join(tmp, "w.db"); m.open_db(os.environ["FSM_DB"], create=True).close()
blocker = os.path.join(tmp, "b.sh"); open(blocker, "w").write("printf \"{\\\"decision\\\":\\\"block\\\",\\\"reason\\\":\\\"structure problems: Q. Fix the rows\\\"}\"\n")
m.PROGRESS_HOOK = blocker; out = os.path.join(tmp, "p.md")
try: m.cmd_progress({"path": out})
except m.Refused as exc: assert "Q" in str(exc)
else: raise AssertionError("not refused")
assert not os.path.exists(out)
m.PROGRESS_HOOK = os.path.join(tmp, "gone.sh")
try: m.cmd_progress({"path": out})
except m.Refused as exc: assert "missing" in str(exc)
else: raise AssertionError("not refused")
' "$ROOT/scripts/fsm/fsm.py"
check "property (seed $SEED, 60 cases): the rows progress-check.sh blocks are exactly the rows import refuses, and what import accepts is generated back past the hook" python3 -I -B -c '
import importlib.util, os, random, subprocess, sys, tempfile
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
rng = random.Random(int(sys.argv[3])); tmp = tempfile.mkdtemp(); os.environ["FSM_DB"] = os.path.join(tmp, "w.db")
os.makedirs(os.path.join(tmp, "docs", "plan")); blocked = allowed = 0
def hook_blocks(text):
    open(os.path.join(tmp, "docs", "plan", "progress.md"), "w").write(text)
    out = subprocess.run(["bash", sys.argv[2]], env=dict(os.environ, CLAUDE_PROJECT_DIR=tmp), capture_output=True, text=True).stdout
    os.remove(os.path.join(tmp, "docs", "plan", ".progress-seen")) if os.path.exists(os.path.join(tmp, "docs", "plan", ".progress-seen")) else None
    return bool(out.strip())
def row(k, valid):
    state = rng.choice(["building", "built", "reviewing", "reviewed", "done", "done"]); turn = rng.randint(state in ("built", "reviewing"), 4)
    parts = ["base: " + ("a" * 40 if valid else rng.choice(["a" * 40, "a" * 40, "b" * 39]))]
    parts += ["code: PASS", "sec: PASS"] if valid else rng.choice([["code: PASS", "sec: PASS"], ["code: PASS", "sec: CHANGES"], []])
    if rng.random() < .4: parts.append("owner accepted")
    if rng.random() < .5: parts.append(rng.choice(["closed: none"] if valid else ["closed: code-1@1f", "closed: none", "closed: code-9@9f", "closed: junk"]))
    if rng.random() < .5: parts.append("msg: \"ok go\"")
    return "| R%d | %s | %d | %s |" % (k, state, turn, ", ".join(parts))
for case in range(60):
    text = m.PROGRESS_HEAD + "\n".join(row(k, case % 2 == 0) for k in range(rng.randint(1, 3))) + "\n"
    if os.path.exists(os.environ["FSM_DB"]): os.remove(os.environ["FSM_DB"])
    m.open_db(os.environ["FSM_DB"], create=True).close()
    src = os.path.join(tmp, "in.md"); open(src, "w").write(text)
    try: m.cmd_import_progress({"path": src}); refused = False
    except m.Refused as exc:
        refused = True; assert "progress hook" in str(exc) or "no base" in str(exc) or "closed: list" in str(exc), (str(exc), text)
    assert refused == hook_blocks(text), (refused, text)
    blocked += refused; allowed += not refused
    if not refused:
        assert not hook_blocks(m.cmd_progress({"path": None}) + "\n"), text
assert blocked > 10 and allowed > 10, (blocked, allowed)
' "$ROOT/scripts/fsm/fsm.py" "$ROOT/.claude/hooks/progress-check.sh" "$SEED"

VP="$W/vproj"; VDB="$W/vdb/fsm.db"; VPROG="$VP/docs/plan/progress.md"; VEXP="$VP/docs/plan/fsm-history.jsonl"
vfsm() { FSM_DB="$VDB" "$VP/scripts/fsm/fsm.sh" "$@"; }
fresh_vp() { rm -rf "$VP" "$W/vdb"; git init -q "$VP"; engine_copy "$VP"; mkdir -p "$VP/docs/plan"; vfsm init >/dev/null; }
vtask() { vfsm transition task "$@"; }
all_rows_of() { grep '^| ' "$1" | sed '1d' | cut -d'|' -f2-4 | sed 's/ *| */|/g; s/^ *//'; }
export -f vfsm fresh_vp vtask all_rows_of engine_copy; export VP VDB VPROG VEXP
fresh_vp
check "check on a project that has never written a view is refused for the missing export" bash -c 'vfsm check >"$0/o" 2>&1; [ $? = 1 ] && grep -q "^refused: export file is missing" "$0/o"' "$W"
check "check takes no argument and no flag" bash -c '! vfsm check x >/dev/null 2>&1 && ! vfsm check --in y >/dev/null 2>&1' _
vfsm add task V1 >/dev/null; vtask V1 developer_returned --role developer --attr base=$B --attr turn=1 >/dev/null
vfsm add slice V9 >/dev/null; vfsm transition slice V9 judge_pass --role judge >/dev/null; vfsm transition slice V9 owner_accepted --role owner --attr quote="Accept it" >/dev/null
check "add and transition rewrite the export so verify and check pass" bash -c 'vfsm verify | grep -q "^ok: 5 history rows" && vfsm check | grep -q "^ok: 5 history rows"' _
check "add and transition rewrite progress.md with the task row and the accepted slice row" bash -c '[ "$(cat "$VPROG")" = "$(vfsm progress)" ] && grep -q "^| V1 | built | 1 | base: " "$VPROG" && grep -q "^| slice V9 | accepted | [0-9/]*, msg: \"Accept it\" |$" "$VPROG"' _
check "a hand edit to progress.md fails check and names the file" bash -c 'cp "$VPROG" "$VPROG.bak"; printf "| V1 | done | 1 | base: x |\n" >>"$VPROG"; vfsm check >"$0/o" 2>&1; rc=$?; mv "$VPROG.bak" "$VPROG"; [ $rc = 1 ] && grep -q "progress.md differs" "$0/o" && vfsm check >/dev/null' "$W"
check "a hand edit to the export fails check" bash -c 'cp "$VEXP" "$VEXP.bak"; sed -i "s/V1/VX/" "$VEXP"; vfsm check >"$0/o" 2>&1; rc=$?; mv "$VEXP.bak" "$VEXP"; [ $rc = 1 ] && grep -q "verify failed" "$0/o" && vfsm check >/dev/null' "$W"
check "a missing progress.md fails check" bash -c 'mv "$VPROG" "$VPROG.bak"; vfsm check >"$0/o" 2>&1; rc=$?; mv "$VPROG.bak" "$VPROG"; [ $rc = 1 ] && grep -q "progress file is missing" "$0/o"' "$W"
vfsm add slice V8 >/dev/null; cp "$VPROG" "$W/before.md"
check "judge_fail with no fix task yet commits, rewrites the export, leaves progress.md and says view pending" bash -c 'vfsm transition slice V8 judge_fail --role judge >"$0/o" 2>"$0/e"; rc=$?; [ $rc = 0 ] && grep -q "building -> judged-fail" "$0/o" && grep -q "^view pending: .*V8" "$0/e" && cmp -s "$VPROG" "$0/before.md" && vfsm verify | grep -q "^ok: 7 history rows"' "$W"
check "check says the view is pending and fails while the fix task is missing" bash -c 'vfsm check >"$0/o" 2>&1; [ $? = 1 ] && grep -q "^refused: view pending: " "$0/o"' "$W"
vfsm add task V8-fix1 >/dev/null
check "registering the fix task is still pending because it has no row yet" bash -c 'vfsm check 2>&1 | grep -q "view pending"' _
vtask V8-fix1 developer_returned --role developer --attr base=$B --attr turn=1 >/dev/null
check "the first fix row rewrites progress.md with the slice row before it and check passes" bash -c 'vfsm check | grep -q "^ok: " && [ "$(grep -n "^| slice V8 \|^| V8-fix1 " "$VPROG" | cut -d: -f2 | cut -d"|" -f2 | tr -d " \n")" = "sliceV8V8-fix1" ]' _
check "a refused call rewrites nothing" bash -c 'cp "$VPROG" "$0/b.md"; cp "$VEXP" "$0/b.jsonl"; ! vfsm transition task V1 changes --role owner >/dev/null 2>&1; cmp -s "$VPROG" "$0/b.md" && cmp -s "$VEXP" "$0/b.jsonl"' "$W"
check "a project with no docs/plan directory commits and reports the views as pending" bash -c 'rm -rf "$VP/docs/plan"; vfsm add task V7 >"$0/o" 2>"$0/e"; rc=$?; mkdir -p "$VP/docs/plan"; [ $rc = 0 ] && grep -q "^view pending: " "$0/e"' "$W"

fresh_vp; cp "$REAL_PROGRESS" "$W/real-copy.md"
real_views() { vfsm import-progress --in "$W/real-copy.md" >"$W/rv.out" 2>&1 && vfsm export --out "$VEXP" >/dev/null && vfsm progress --out "$VPROG" >/dev/null; }
check "the copy of the real progress file imports with its slice rows, and the views are written" real_views
check "the real file's generated rows keep every id, state, turn and slice date in the same order" bash -c '[ -n "$(all_rows_of "$1")" ] && [ "$(all_rows_of "$1")" = "$(all_rows_of "$VPROG")" ] && [ "$(grep -c "^| slice " "$1")" = "$(grep -c "^| slice " "$VPROG")" ] && [ "$(grep -c "^| slice " "$1")" -ge 1 ]' _ "$W/real-copy.md"
check "check passes on the imported real file and fails once its generated progress.md is edited by hand" bash -c 'vfsm check | grep -q "^ok: " && printf "x\n" >>"$VPROG" && ! vfsm check >/dev/null 2>&1' _
check "an imported slice row carries on through the checked write path" bash -c 'fresh_vp; mk_progress "$(printf "| slice S3 | judged-fail | 01/02/2026 |\n| S3-fix1 | building | 0 | base: %s |" "$1")"; vfsm import-progress --in "$W/p.md" >/dev/null && vfsm transition slice S3 fix_round --role developer 2>&1 | grep -q "judged-fail -> building" && vfsm check | grep -q "^ok: "' _ "$B"
check "an imported slice row with a state the engine has no row for is refused" bash -c 'fresh_vp; mk_progress "| slice S4 | accepted walking skeleton | 01/02/2026, msg: \"ok\" |"; ! vfsm import-progress --in "$0/p.md" >"$0/o" 2>&1 && grep -q "^refused: " "$0/o"' "$W"
check "an imported slice row with a date that is not dd/mm/yyyy is refused" bash -c 'fresh_vp; mk_progress "| slice S4 | judged-fail | yesterday |"; ! vfsm import-progress --in "$0/p.md" >"$0/o" 2>&1 && grep -q "^refused: " "$0/o"' "$W"
check "a duplicate imported slice id is refused" bash -c 'fresh_vp; mk_progress "$(printf "| slice S5 | judged-fail | 01/02/2026 |\n| slice S5 | judged-fail | 02/02/2026 |\n| S5-fix1 | building | 0 | base: %s |" "$1")"; ! vfsm import-progress --in "$0/p.md" >"$0/o" 2>&1 && grep -q "duplicate id" "$0/o"' "$W" "$B"

slice_fix_import() { local fixes="$1" n; fresh_vp; mk_progress "$(printf "| slice S3 | judged-fail | 01/02/2026 |"; for n in $fixes; do printf "\n| S3-fix%s | built | 1 | base: %s |" "$n" "$B"; done)"; vfsm import-progress --in "$W/p.md" >/dev/null; }
export -f slice_fix_import; export B
check "one imported fix row lets a developer fix_round once more, then round 4 needs the owner" bash -c 'slice_fix_import 1 && vfsm transition slice S3 fix_round --role developer >/dev/null && vfsm transition slice S3 judge_fail --role judge >/dev/null && vfsm transition slice S3 fix_round --role developer 2>&1 | grep -q "guard not met" && vfsm transition slice S3 fix_round_4 --role owner 2>&1 | grep -q "guard not met"'
check "two imported fix rows refuse a developer fix_round at once and fix_round_4 needs the owner quote" bash -c 'slice_fix_import "1 2" && vfsm transition slice S3 fix_round --role developer 2>&1 | grep -q "guard not met" && vfsm transition slice S3 fix_round_4 --role developer --attr quote=go 2>&1 | grep -q "may not fire" && vfsm transition slice S3 fix_round_4 --role owner 2>&1 | grep -q "guard not met" && vfsm transition slice S3 fix_round_4 --role owner --attr quote="Go on" | grep -q "judged-fail -> building"'
check "three imported fix rows leave no round for the engine to start" bash -c 'slice_fix_import "1 2 3" && vfsm transition slice S3 fix_round --role developer 2>&1 | grep -q "guard not met" && vfsm transition slice S3 fix_round_4 --role owner --attr quote=go 2>&1 | grep -q "guard not met"'
check "a fix row beyond round 4 is refused at import" bash -c 'fresh_vp; mk_progress "$(printf "| slice S3 | judged-fail | 01/02/2026 |\n| S3-fix4 | built | 1 | base: %s |" "$B")"; ! vfsm import-progress --in "$W/p.md" >"$W/o" 2>&1 && grep -q "fix" "$W/o"'
check "a slice row that is judged-fail with an owner quote is refused at import" bash -c 'fresh_vp; mk_progress "| slice S6 | judged-fail | 01/02/2026, msg: \"x\" |"; ! vfsm import-progress --in "$W/p.md" >"$W/o" 2>&1 && grep -q "^refused: " "$W/o"'
check "an accepted slice row without an owner quote is refused at import" bash -c 'fresh_vp; mk_progress "| slice S6 | accepted | 01/02/2026 |"; ! vfsm import-progress --in "$W/p.md" >"$W/o" 2>&1 && grep -q "^refused: " "$W/o"'
SL_IMP='{"machine":"slice","item":"Y1","event":"imported","from_state":"-","to_state":"judged-fail","note":"01/02/2026","attrs":{"turn":"1"}}'
SL_MORE='{"machine":"slice","item":"Y1","event":"imported_more","from_state":"judged-fail","to_state":"judged-fail","note":", x","attrs":{"turn":"1"}}'
SL_BUILD='{"machine":"slice","item":"Y2","event":"imported","from_state":"-","to_state":"building","note":"01/02/2026","attrs":{"turn":"1"}}'
SL_NOQ='{"machine":"slice","item":"Y2","event":"imported","from_state":"-","to_state":"accepted","note":"01/02/2026","attrs":{"turn":"1"}}'
SL_QFAIL='{"machine":"slice","item":"Y2","event":"imported","from_state":"-","to_state":"judged-fail","note":"01/02/2026","attrs":{"turn":"1","quote":"x"}}'
SL_TURN='{"machine":"slice","item":"Y2","event":"imported","from_state":"-","to_state":"judged-fail","note":"01/02/2026","attrs":{"turn":"4"}}'
imp_rows "| X1 | building | 1 | base: $B |"
check "replay refuses imported_more on a slice item" forged_refused "[$SL_IMP,$SL_MORE]" "imported row"
imp_rows "| X1 | building | 1 | base: $B |"
check "replay refuses an imported slice row in a state the importer does not take" forged_refused "[$SL_BUILD]" "imported row"
imp_rows "| X1 | building | 1 | base: $B |"
check "replay refuses an imported accepted slice row without a quote" forged_refused "[$SL_NOQ]" "imported row"
imp_rows "| X1 | building | 1 | base: $B |"
check "replay refuses an imported judged-fail slice row with a quote" forged_refused "[$SL_QFAIL]" "imported row"
imp_rows "| X1 | building | 1 | base: $B |"
check "replay refuses an imported slice turn above 3" forged_refused "[$SL_TURN]" "imported row"
check "a database error after the commit is reported as view pending with exit 0" python3 -I -B -c '
import contextlib, importlib.util, io, os, sqlite3, sys, tempfile
spec = importlib.util.spec_from_file_location("fsm", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
tmp = tempfile.mkdtemp(); os.environ["FSM_DB"] = os.path.join(tmp, "db", "fsm.db")
m.EXPORT_DEFAULT = os.path.join(tmp, "h.jsonl"); m.PROGRESS_DEFAULT = os.path.join(tmp, "p.md")
assert m.main(["init"]) == 0
def boom(*a, **k): raise sqlite3.OperationalError("unable to open database file")
m._checked_history = boom
out, err = io.StringIO(), io.StringIO()
with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
    rc = m.main(["add", "task", "Q1"])
assert rc == 0 and "view pending" in err.getvalue() and "nothing was written" not in err.getvalue(), (rc, err.getvalue())
' "$ROOT/scripts/fsm/fsm.py"

cat >"$W/viewprop.py" <<'PY'
import contextlib, importlib.util, io, json, os, random, sys, tempfile
mode, path, seed = sys.argv[1], sys.argv[2], int(sys.argv[3])
spec = importlib.util.spec_from_file_location("fsm", path); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
tmp = tempfile.mkdtemp()
m.EXPORT_DEFAULT = os.path.join(tmp, "history.jsonl"); m.PROGRESS_DEFAULT = os.path.join(tmp, "progress.md")
HEX = lambda rng: "".join(rng.choice("0123456789abcdef") for _ in range(40))

def run(*argv):
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        rc = m.main(list(argv))
    return rc, out.getvalue(), err.getvalue()

def fresh(case):
    os.environ["FSM_DB"] = os.path.join(tmp, "db%d" % case, "fsm.db")
    assert run("init")[0] == 0
    for target in (m.EXPORT_DEFAULT, m.PROGRESS_DEFAULT):
        if os.path.exists(target):
            os.remove(target)

def cells(text):
    return [tuple(c.strip() for c in line.split("|")[1:4]) for line in text.splitlines()
            if line.startswith("| ") and not line.startswith("| Task ")]

def imported(case):
    rng = random.Random(seed * 1000 + case)
    entries = []
    for k in range(rng.randint(2, 9)):
        kind = rng.choice(["task", "fail", "ok"])
        day = "%02d/%02d/20%02d" % (rng.randint(1, 28), rng.randint(1, 12), rng.randint(20, 29))
        if kind == "task":
            state = rng.choice(["building", "built", "reviewing"]); turn = rng.randint(state != "building", 3)
            entries.append(("| T%d | %s | %d | base: %s |" % (k, state, turn, HEX(rng)), ("T%d" % k, state, str(turn))))
        elif kind == "fail":
            entries.append(("| slice S%d | judged-fail | %s |" % (k, day), ("slice S%d" % k, "judged-fail", day)))
        else:
            cell = '%s, msg: "Accept it %d"' % (day, k)
            entries.append(("| slice S%d | accepted | %s |" % (k, cell), ("slice S%d" % k, "accepted", cell)))
    fixes = {}
    for entry in [e for e in entries if e[1][1] == "judged-fail"]:
        sid = entry[1][0].split()[1]
        fixes[sid] = rng.randint(1, 3)
        for n in range(1, fixes[sid] + 1):
            fix = ("| %s-fix%d | building | 0 | base: %s |" % (sid, n, HEX(rng)), ("%s-fix%d" % (sid, n), "building", "0"))
            entries.insert(rng.randint(entries.index(entry) + 1, len(entries)), fix)
    src = os.path.join(tmp, "in%d.md" % case)
    open(src, "w").write(m.PROGRESS_HEAD + "".join(e[0] + "\n" for e in entries))
    fresh(case)
    m.cmd_import_progress({"path": src})
    assert cells(m.cmd_progress({"path": None})) == [e[1] for e in entries], (case, entries)
    turns = {r["item"]: json.loads(r["attrs"])["turn"] for r in m.read_history(m.open_db(m.db_path())) if r["machine"] == "slice" and r["event"] == "imported"}
    assert all(turns[sid] == str(n) for sid, n in fixes.items()), (case, turns, fixes)
    assert all(t == "0" for sid, t in turns.items() if sid not in fixes), (case, turns, fixes)
    return len([e for e in entries if e[1][0].startswith("slice")])

def walk(case, steps, each):
    rng = random.Random(seed * 1000 + case)
    fresh(case)
    tasks, slices, fixing, pending, fixtasks, n = {}, {}, {}, set(), set(), 0
    for _ in range(steps):
        opts = ["add_task", "add_slice"]
        opts += [("dev", t) for t, s in tasks.items() if s == "building" and t not in fixtasks]
        opts += [("call", t) for t, s in tasks.items() if s == "built"]
        opts += [("judge", s) for s, v in slices.items() if v == "building"]
        opts += [("accept", s) for s, v in slices.items() if v == "judged-pass"]
        opts += [("fix", s) for s in sorted(pending) if s not in fixing]
        opts += [("fixdev", s) for s in sorted(fixing)]
        pick = rng.choice(opts); n += 1
        if pick == "add_task":
            tasks["T%d" % n] = "building"; res = run("add", "task", "T%d" % n)
        elif pick == "add_slice":
            slices["S%d" % n] = "building"; res = run("add", "slice", "S%d" % n)
        elif pick[0] == "dev":
            tasks[pick[1]] = "built"
            res = run("transition", "task", pick[1], "developer_returned", "--role", "developer", "--attr", "base=" + HEX(rng))
        elif pick[0] == "call":
            tasks[pick[1]] = "reviewing"; res = run("transition", "task", pick[1], "reviewers_called", "--role", "developer")
        elif pick[0] == "judge":
            ev = rng.choice(["judge_pass", "judge_fail"]); slices[pick[1]] = "judged-pass" if ev == "judge_pass" else "judged-fail"
            pending |= {pick[1]} if ev == "judge_fail" else set()
            res = run("transition", "slice", pick[1], ev, "--role", "judge")
        elif pick[0] == "accept":
            slices[pick[1]] = "accepted"; res = run("transition", "slice", pick[1], "owner_accepted", "--role", "owner", "--attr", "quote=Accept it")
        elif pick[0] == "fix":
            fixing[pick[1]] = pick[1] + "-fix1"; fixtasks.add(fixing[pick[1]]); tasks[fixing[pick[1]]] = "building"
            res = run("add", "task", fixing[pick[1]])
        else:
            fix = fixing.pop(pick[1]); pending.discard(pick[1]); tasks[fix] = "built"
            res = run("transition", "task", fix, "developer_returned", "--role", "developer", "--attr", "base=" + HEX(rng))
        assert res[0] == 0, (pick, res)
        if each:
            rc, out, err = run("check")
            assert (rc == 1 and "view pending" in err) if pending else (rc == 0 and out.startswith("ok: ")), (pick, pending, out, err)
    return pending, fixing

def settle(pending, fixing):
    for s in sorted(pending):
        fix = fixing.get(s) or s + "-fix1"
        if s not in fixing:
            assert run("add", "task", fix)[0] == 0
        assert run("transition", "task", fix, "developer_returned", "--role", "developer", "--attr", "base=" + "a" * 40)[0] == 0

if mode == "import":
    total = sum(imported(case) for case in range(30))
    assert total > 20, total
elif mode == "walk":
    for case in range(8):
        walk(case, 18, True)
else:
    rng = random.Random(seed)
    for case in range(12):
        settle(*walk(case, 14, False))
        assert run("check")[0] == 0
        target = rng.choice([m.EXPORT_DEFAULT, m.PROGRESS_DEFAULT]); original = open(target).read(); lines = original.splitlines(True)
        how = rng.choice(["drop", "dup", "char", "append"]); at = rng.randrange(len(lines))
        if how == "drop":
            edited = "".join(lines[:at] + lines[at + 1:])
        elif how == "dup":
            edited = "".join(lines[:at + 1] + lines[at:])
        elif how == "char":
            pos = rng.randrange(len(original)); edited = original[:pos] + ("X" if original[pos] != "X" else "Y") + original[pos + 1:]
        else:
            edited = original + "x\n"
        open(target, "w").write(edited)
        rc, out, err = run("check")
        assert rc == 1 and "refused:" in err, (how, target, rc, err)
        open(target, "w").write(original)
        assert run("check")[0] == 0
PY
check "property (seed $SEED, 30 cases): import then generate keeps every row's id, state, turn and date, and the relative order of slice and fix rows" python3 -I -B "$W/viewprop.py" import "$ROOT/scripts/fsm/fsm.py" "$SEED"
check "property (seed $SEED, 8 walks of 18 writes): after every write check passes, or says view pending exactly while a failed slice has no fix row" python3 -I -B "$W/viewprop.py" walk "$ROOT/scripts/fsm/fsm.py" "$SEED"
check "property (seed $SEED, 12 cases): any dropped, duplicated, changed or appended line in progress.md or the export fails check, and restoring it passes" python3 -I -B "$W/viewprop.py" edit "$ROOT/scripts/fsm/fsm.py" "$SEED"

EXPF="$HR/docs/plan/fsm-history.jsonl"; VIEW="$HR/docs/plan/progress.md"; mkdir -p "$HR/docs/plan"
commit_of() { : "a commit holding the file as docs/plan/progress.md, made without moving HEAD or the working tree"; local b t; rm -f "$W/idx"; b=$(hgit hash-object -w "$1") && GIT_INDEX_FILE="$W/idx" hgit update-index --add --cacheinfo "100644,$b,docs/plan/progress.md" && t=$(GIT_INDEX_FILE="$W/idx" hgit write-tree) && hgit commit-tree "$t" -m rows; }
addc() { "$FSM" import-progress --add-missing "$1" --role owner --attr 'quote=take it in' >"$W/out" 2>&1; }
addm() { local c; c=$(commit_of "$1") && addc "$c"; }
record() { : "a verified record of the given rows plus one the engine wrote, so what is added follows a live row"; rm -f "$EXPF" "$VIEW"; imp_rows "$1" && "$FSM" add task LIVE >/dev/null && "$FSM" check >/dev/null; }
files() { cksum "$EXPF" "$VIEW" 2>/dev/null; }
owner_add_refused() { local f; f=$(files); refuses_with "$1" import-progress --add-missing "${@:2}" && [ "$(files)" = "$f" ]; }
add_refused() { owner_add_refused "$1" "$(commit_of "$W/p.md")" --role owner --attr quote=go; }
add_case() { record "$1" && mk_progress "$2" && add_refused "$3"; }
HELD="| H1 | done | 2 | base: $B, head: $B2, code: PASS, sec: PASS, deferred: 3, closed: code-1@2f |
| H2 | done | 3 | base: $B, code: PASS, sec: CHANGES, owner accepted sec-1, deferred: 1, msg: \"Accept, rows open\" |"
LONG="note: $(printf 'part one %.0s' {1..18}), $(printf 'part two %.0s' {1..18})"
NEW="| N1 | done | 1 | base: $B, code: PASS, sec: PASS, $LONG |
| slice S1 | judged-fail | 20/12/2026 |
| S1-fix1 | built | 1 | base: $B |"
record "$HELD"; cp "$EXPF" "$W/before.jsonl"; mk_progress "$HELD
$NEW"; addm "$W/p.md"; rc=$?
check "add-missing appends only the rows the record lacks and says how many" bash -c '[ "$1" = 0 ] && grep -q "^added 3 progress rows, 1 of them slice rows" "$2"' _ "$rc" "$W/out"
check "add-missing keeps every earlier history row and appends imported and imported_more rows only" python3 -I -c '
import json, sys
old, new = (open(p).read() for p in sys.argv[1:3])
assert new.startswith(old)
rows = [json.loads(x) for x in new[len(old):].splitlines()]
assert [(r["item"], r["event"]) for r in rows] == [("N1", "imported"), ("N1", "imported_more"), ("S1", "imported"), ("S1-fix1", "imported")], rows' "$W/before.jsonl" "$EXPF"
check "after add-missing check passes, with the new rows at the end of progress.md in file order" bash -c '"$1" check | grep -q "^ok:" && [ "$(tail -3 "$2" | cut -d"|" -f2 | tr -d " " | tr "\n" ,)" = "N1,sliceS1,S1-fix1," ]' _ "$FSM" "$VIEW"
cp "$VIEW" "$W/added.md"; F=$(files); D=$(dump)
addm "$W/p.md"; rc=$?
check "adding the same file again adds nothing and changes nothing" bash -c '[ "$1" = 0 ] && grep -q "^added 0 " "$2"' _ "$rc" "$W/out"
check "the second add left the database, the export and progress.md as they were" [ "$(dump)$(files)" = "$D$F" ]
addm "$VIEW"; rc=$?
check "the record's own progress.md adds nothing" bash -c '[ "$1" = 0 ] && grep -q "^added 0 " "$2"' _ "$rc" "$W/out"
check "a rebuild from the export after add-missing verifies and gives the same view" bash -c 'rm "$FSM_DB"; "$1" rebuild --in "$2" >/dev/null && "$1" verify >/dev/null && "$1" check >/dev/null && [ "$("$1" progress)" = "$(cat "$3")" ]' _ "$FSM" "$EXPF" "$W/added.md"
check "an added item carries on through the checked write path" bash -c '"$1" transition task S1-fix1 reviewers_called --role developer >/dev/null && "$1" check >/dev/null' _ "$FSM"
check "a held row that differs in its cell refuses the whole file" add_case "$HELD" "${HELD/deferred: 3/deferred: 4}
$NEW" "H1 differs"
check "a held row that differs in its state refuses the whole file" add_case "$HELD" "${HELD/H1 | done/H1 | building}
$NEW" "H1 differs"
check "a held row that differs in its turn refuses the whole file" add_case "$HELD" "${HELD/H2 | done | 3/H2 | done | 2}" "H2 differs"
check "a held item with no row in the view refuses a file that has one" add_case "$HELD" "| LIVE | building | 0 | base: $B |" "LIVE differs"
check "a file the progress hook blocks is refused" add_case "$HELD" "| N2 | done | 1 | base: $B, code: PASS, sec: CHANGES |" "progress hook"
check "a judged-fail slice whose only fix row is already earlier in the record is refused" add_case "| S2-fix1 | building | 1 | base: $B |" "| slice S2 | judged-fail | 20/12/2026 |
| S2-fix1 | building | 1 | base: $B |" "progress hook"
check "a new fix row for an open slice the record holds is refused, its fix rounds not being counted" add_case "| slice S3 | judged-fail | 20/12/2026 |
| S3-fix1 | building | 1 | base: $B |" "| S3-fix2 | building | 1 | base: $B |" "fix rounds of slice S3"
record "| S4-fix1 | building | 1 | base: $B |
| S4-fix2 | building | 1 | base: $B |"; mk_progress "| slice S4 | accepted | 20/12/2026, msg: \"yes\" |"; addm "$W/p.md"
check "an added slice counts the fix rows the record already holds" python3 -I -c 'import json,sys; assert [json.loads(r["attrs"])["turn"] for r in map(json.loads, open(sys.argv[1])) if r["item"] == "S4"] == ["2"]' "$EXPF"
record "$HELD"; printf 'x\n' >>"$EXPF"; mk_progress "$NEW"
check "add-missing is refused when the export does not match the record" add_refused "verify failed"
record "$HELD"; tamper "update history set note='x' where seq=1"; mk_progress "$NEW"
check "add-missing is refused when the history does not verify" add_refused "verify failed"
record "$HELD"; mk_progress "$NEW"; C=$(commit_of "$W/p.md")
check "add-missing needs a commit, and not --in as well" bash -c '! "$1" import-progress --add-missing >/dev/null 2>&1 && ! "$1" import-progress --in "$2" --add-missing "$3" --role owner --attr quote=go >/dev/null 2>&1' _ "$FSM" "$W/p.md" "$C"
check "add-missing without a role is refused" owner_add_refused "only the owner" "$C" --attr quote=go
check "add-missing by a role other than owner is refused" owner_add_refused "only the owner" "$C" --role developer --attr quote=go
check "add-missing without a quote is refused" owner_add_refused "only the owner" "$C" --role owner
check "add-missing with a blank quote is refused" owner_add_refused "only the owner" "$C" --role owner --attr 'quote= '
check "add-missing takes no attr but the quote" owner_add_refused "usage" "$C" --role owner --attr quote=go --attr base=$H
check "add-missing of an unknown commit is refused" owner_add_refused "not a commit" "$(printf '0%.0s' {1..40})" --role owner --attr quote=go
check "add-missing takes no file path" owner_add_refused "commit" "$W/p.md" --role owner --attr quote=go
cp "$W/p.md" "$VIEW.new"
check "add-missing does not read an uncommitted file named like a ref" owner_add_refused "not a commit" docs/plan/progress.md.new --role owner --attr quote=go
rm -f "$VIEW.new"
check "a commit without docs/plan/progress.md is refused" owner_add_refused "has no docs/plan/progress.md" "$H" --role owner --attr quote=go
check "the first import takes neither a role nor a quote" bash -c 'for a in "--role owner" "--attr quote=go"; do "$1" import-progress --in "$2" $a >"$3/out" 2>&1; [ $? = 1 ] && grep -q "^refused: usage" "$3/out" || exit 1; done' _ "$FSM" "$W/p.md" "$W"
record "$HELD"; mk_progress "| N3 | done | 2 | base: $B, code: PASS, sec: CHANGES, owner accepted, msg: \"Accept it\" |"; C=$(commit_of "$W/p.md"); mk_progress "| N4 | building | 1 | base: $B |"
"$FSM" import-progress --add-missing "${C:0:12}" --role owner --attr "quote=merge main" >"$W/out" 2>&1
check "each added row records the full commit and the owner quote, apart from the row's own acceptance quote" python3 -I -c '
import json, sys
rows = [json.loads(x) for x in open(sys.argv[1])]
got = [json.loads(r["attrs"]) for r in rows if r["item"] == "N3"]
assert got and all((a["added_from"], a["added_quote"], a["quote"]) == (sys.argv[2], "merge main", "Accept it") for a in got), got
assert not [r for r in rows if r["item"] == "N4" or (r["item"] != "N3" and "added_from" in r["attrs"])]' "$EXPF" "$C"
check "the engine's own transitions cannot set the added commit or quote" bash -c 'for a in added_from=$2 added_quote=go added=yes; do "$1" transition task LIVE developer_returned --role developer --attr base=$2 --attr $a >"$3/out" 2>&1; [ $? = 1 ] && grep -q "known key" "$3/out" || exit 1; done' _ "$FSM" "$H" "$W"
added_row() { printf '{"machine":"task","item":"%s","event":"imported","from_state":"-","to_state":"building","attrs":{"base":"%s","turn":"0"%s}}' "$1" "$B" "$2"; }
for marks in ',"added_quote":"go"' ",\"added_from\":\"$B\"" ',"added":"yes"'; do
  fresh_empty; "$FSM" add task X1 >/dev/null
  check "an added row lacking the source commit or quote fails verify ($marks)" forged_refused "[$(added_row X9 "$marks")]" "seq 2"
done
fresh_empty; "$FSM" add task X1 >/dev/null
check "a marked imported row for an item the record already has still fails verify" forged_refused "[$(added_row X1 ",\"added_from\":\"$B\",\"added_quote\":\"go\"")]" "imported row"
prop_bad=0; RANDOM=$SEED
for i in $(seq 20); do
  all=$(gen_rows $SEED$i)
  : 'the record prefix never ends on a judged-fail slice, whose fix row comes straight after'
  cut=$((RANDOM % $(wc -l <<<"$all") + 1)); [[ "$(sed -n "${cut}p" <<<"$all")" == "| slice "* ]] && cut=$((cut+1))
  record "$(head -n "$cut" <<<"$all")" || { prop_bad=$((prop_bad+1)); echo "record failed, seed $SEED$i, cut $cut"; continue; }
  cp "$EXPF" "$W/before.jsonl"; mk_progress "$all"
  addm "$W/p.md" && n=$(wc -c <"$W/before.jsonl") && cmp -s "$W/before.jsonl" <(head -c "$n" "$EXPF") &&
    "$FSM" check >/dev/null 2>&1 && [ "$(rows_of "$VIEW" | grep -v '^LIVE|' | sort)" = "$(rows_of "$W/p.md" | sort)" ] &&
    D=$(dump)$(files) && addm "$W/p.md" && grep -q "^added 0 " "$W/out" && [ "$(dump)$(files)" = "$D" ] ||
    { prop_bad=$((prop_bad+1)); echo "add-missing failed, seed $SEED$i, cut $cut"; cat "$W/out"; }
done
check "property (20 cases, seed $SEED): adding the rest of a file keeps earlier history rows, passes check, holds every row, and adding again changes nothing" [ "$prop_bad" = 0 ]

: 'an item the record holds unfinished and the commit has done: finished by an appended imported row'
NM="| NM-1 | building | 0 | base: $B |"
NMDONE="| NM-1 | done | 1 | base: $B, head: $B2, code: PASS, sec: CHANGES, owner accepted NM-1-sec-1, NM-1-sec-2, 22/12/2026, deferred: 5, $LONG, closed: code-1@1d, sec-1@1a, msg: \"Accept all five\" |"
record "$NM
$HELD"; cp "$EXPF" "$W/before.jsonl"; mk_progress "$NMDONE
$HELD
| N5 | building | 1 | base: $B |"; C=$(commit_of "$W/p.md"); addc "$C"; rc=$?
check "add-missing finishes an item the record holds unfinished, and says so" bash -c '[ "$1" = 0 ] && grep -qx "added 1 progress rows, 0 of them slice rows, finished 1 held unfinished" "$2"' _ "$rc" "$W/out"
check "finishing appends an imported row with the commit and quote and changes no earlier row" python3 -I -c '
import json, sys
old, new = (open(p).read() for p in sys.argv[1:3])
assert new.startswith(old)
rows = [json.loads(x) for x in new[len(old):].splitlines()]
got = [r for r in rows if r["item"] == "NM-1"]
a = json.loads(got[0]["attrs"])
assert (got[0]["event"], got[0]["from_state"], got[0]["to_state"], got[0]["role"]) == ("imported", "building", "done", "owner"), got
assert (a["added_from"], a["added_quote"], a["turn"], a["accepted"]) == (sys.argv[3], "take it in", "1", "yes"), a' "$W/before.jsonl" "$EXPF" "$C"
check "after finishing, check passes and the view holds the item done in its old place" bash -c '"$1" check | grep -q "^ok:" && [ "$(grep "^| " "$2" | sed -n 2p | cut -d"|" -f2-4)" = " NM-1 | done | 1 " ] && grep -q "^| NM-1 | done | 1 | .*msg: \"Accept all five\"" "$2" && ! "$1" state task | grep -q "^NM-1 "' _ "$FSM" "$VIEW"
cp "$VIEW" "$W/done.md"; F=$(files); D=$(dump); addc "$C"; rc=$?
check "finishing twice changes nothing" bash -c '[ "$1" = 0 ] && grep -qx "added 0 progress rows, 0 of them slice rows" "$2"' _ "$rc" "$W/out"
check "the second finish left the database, the export and progress.md as they were" [ "$(dump)$(files)" = "$D$F" ]
check "a rebuild after finishing verifies and gives the same view" bash -c 'rm "$FSM_DB"; "$1" rebuild --in "$2" >/dev/null && "$1" check >/dev/null && [ "$("$1" progress)" = "$(cat "$3")" ]' _ "$FSM" "$EXPF" "$W/done.md"
record "$HELD"; "$FSM" transition task LIVE developer_returned --role developer --attr base=$H >/dev/null && "$FSM" transition task LIVE reviewers_called --role developer >/dev/null
mk_progress "| LIVE | done | 1 | base: $H, head: $H, code: PASS, sec: PASS |"; addm "$W/p.md"
check "an item the engine itself moved, still in review, is finished too" bash -c '"$1" check | grep -q "^ok:" && "$1" show task LIVE | grep -qx "task LIVE: done"' _ "$FSM"

finish_case() { record "${3:-$NM}" && mk_progress "$2" && add_refused "$1"; }
ok_tail="head: $B2, code: PASS, sec: PASS"
check "finishing with another base is refused" finish_case "NM-1 differs" "| NM-1 | done | 1 | base: $B2, $ok_tail |"
check "finishing at a turn below the record's is refused" finish_case "NM-1 differs" "| NM-1 | done | 1 | base: $B, $ok_tail |" "| NM-1 | reviewed | 2 | base: $B |"
check "finishing at turn 0, with no build, is refused" finish_case "NM-1 differs" "| NM-1 | done | 0 | base: $B, $ok_tail |"
check "finishing with no verdicts is refused, though the owner is quoted" finish_case "NM-1 differs" "| NM-1 | done | 1 | base: $B, head: $B2, owner accepted, msg: \"ok\" |"
check "finishing with one verdict is refused" finish_case "NM-1 differs" "| NM-1 | done | 1 | base: $B, head: $B2, code: PASS, owner accepted, msg: \"ok\" |"
check "finishing with no head is refused" finish_case "NM-1 differs" "| NM-1 | done | 1 | base: $B, code: PASS, sec: PASS |"
check "finishing on a blank owner quote is refused" finish_case "NM-1 differs" "| NM-1 | done | 1 | base: $B, head: $B2, code: PASS, sec: CHANGES, owner accepted, msg: \" \" |"
check "moving an unfinished item to a state other than done is refused" finish_case "NM-1 differs" "| NM-1 | built | 1 | base: $B |"
check "a second difference refuses the whole file, the finishable item included" finish_case "H1 differs" "| NM-1 | done | 1 | base: $B, $ok_tail |
${HELD/deferred: 3/deferred: 4}" "$NM
$HELD"
check "an item already done here is not changed" finish_case "H1 differs" "${HELD/head: $B2/head: $B}" "$HELD"
check "a file holding both the record's row and a done row for one item is refused" finish_case "appears twice" "$NM
| NM-1 | done | 1 | base: $B, $ok_tail |"
check "a held slice is never finished this way" finish_case "S6 differs" "| slice S6 | accepted | 20/12/2026, msg: \"yes\" |
| S6-fix1 | building | 1 | base: $B |" "| slice S6 | judged-fail | 20/12/2026 |
| S6-fix1 | building | 1 | base: $B |"
check "a plan approval row is refused" finish_case "progress hook" "| plan | approved | owner |"

fin_row() { printf '{"machine":"%s","item":"%s","event":"imported","from_state":"%s","to_state":"%s","attrs":{"base":"%s","turn":"%s","head":"%s"%s}}' "${5:-task}" "$1" "$2" "$3" "$B" "$4" "$B2" "$6"; }
MARKS=",\"added_from\":\"$B\",\"added_quote\":\"go\""; VERD="$MARKS,\"code\":\"PASS\",\"sec\":\"PASS\""
forged_finish() { record "$NM
$HELD" && forged_refused "[$1]" "imported row"; }
check "a forged finishing row with no verdicts fails verify" forged_finish "$(fin_row NM-1 building done 1 task "$MARKS")"
check "a forged finishing row without the source commit and quote fails verify" forged_finish "$(fin_row NM-1 building done 1 task ',"code":"PASS","sec":"PASS"')"
check "a forged finishing row at turn 0 fails verify" forged_finish "$(fin_row NM-1 building done 0 task "$VERD")"
check "a forged finishing row from a state the item is not in fails verify" forged_finish "$(fin_row NM-1 built done 1 task "$VERD")"
check "a forged second imported row that does not finish fails verify" forged_finish "$(fin_row NM-1 building built 1 task "$VERD")"
check "a forged finishing row on an item already done fails verify" forged_finish "$(fin_row H1 done done 2 task "$VERD")"
check "a forged finishing row with another base fails verify" forged_finish "$(fin_row NM-1 building done 1 task "$VERD" | sed "s/$B\",\"turn/$B2\",\"turn/")"
record "| slice S7 | judged-fail | 20/12/2026 |
| S7-fix1 | building | 1 | base: $B |"
check "a forged finishing row for a slice fails verify" forged_refused "[$(fin_row S7 judged-fail accepted 1 slice "$MARKS")]" "imported row"
record "$NM"; "$FSM" transition task LIVE developer_returned --role developer --attr base=$B >/dev/null
check "a forged finishing row below the turn the engine counted fails verify" forged_refused "[$(fin_row LIVE built done 0 task "$VERD")]" "imported row"

: 'property: a file that finishes any of the unfinished rows of a record is taken in whole; one hostile change to a finishing row refuses it whole'
cat >"$W/finish.py" <<'PY'
import random, re, sys
rng = random.Random(int(sys.argv[1])); h = "".join(rng.choice("0123456789abcdef") for _ in range(40))
lines = open(sys.argv[2]).read().split("\n")
open_rows = [n for n, x in enumerate(lines) if re.match(r"\| (?!slice )\S+ \| (building|built|reviewing|reviewed) ", x)]
picked = rng.sample(open_rows, rng.randint(1, len(open_rows))) if open_rows else []
bad = list(lines)
for k, n in enumerate(picked):
    item, _, turn, cell = lines[n].strip("| ").split(" | ", 3)
    base = re.search(r"base: ([0-9a-f]{40})", cell).group(1); turn = max(1, int(turn))
    done = lambda b, t, v: "| %s | done | %d | base: %s, %s%s |" % (item, t, b, v, ', msg: "ok"')
    good = "head: %s, code: PASS, sec: %s, owner accepted" % (h, rng.choice(["PASS", "CHANGES"]))
    lines[n] = bad[n] = done(base, turn, good)
    if k == 0:
        bad[n] = rng.choice([done(h, turn, good), done(base, 0, good), done(base, turn, "head: %s, owner accepted" % h),
                             done(base, turn, "code: PASS, sec: PASS"), "| %s | built | %d | base: %s |" % (item, turn, h)])
open(sys.argv[3], "w").write("\n".join(lines)); open(sys.argv[4], "w").write("\n".join(bad))
print(len(picked))
PY
prop_bad=0; finished=0
for i in $(seq 20); do
  all=$(gen_rows $SEED$i)
  record "$all" || { prop_bad=$((prop_bad+1)); echo "record failed, seed $SEED$i"; continue; }
  n=$(python3 -I "$W/finish.py" "$SEED$i" "$W/p.md" "$W/good.md" "$W/bad.md"); [ "$n" -gt 0 ] || continue
  finished=$((finished+n)); cp "$EXPF" "$W/before.jsonl"; D=$(dump)$(files)
  ! addm "$W/bad.md" && grep -q "^refused:" "$W/out" && [ "$(dump)$(files)" = "$D" ] &&
    addm "$W/good.md" && grep -q "finished $n held unfinished" "$W/out" && cmp -s "$W/before.jsonl" <(head -c "$(wc -c <"$W/before.jsonl")" "$EXPF") &&
    "$FSM" check >/dev/null 2>&1 && [ "$(all_rows_of "$VIEW" | grep -v '^LIVE|' | sort)" = "$(all_rows_of "$W/good.md" | sort)" ] &&
    D=$(dump)$(files) && addm "$W/good.md" && grep -q "^added 0 " "$W/out" && [ "$(dump)$(files)" = "$D" ] ||
    { prop_bad=$((prop_bad+1)); echo "finish failed, seed $SEED$i"; cat "$W/out"; }
done
check "property (20 cases, seed $SEED): finishing keeps earlier rows, passes check, matches the file and is idempotent; a hostile finishing row refuses the whole file" bash -c '[ "$1" = 0 ] && [ "$2" -gt 10 ]' _ "$prop_bad" "$finished"

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
