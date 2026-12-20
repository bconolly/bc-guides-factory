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

check "the shipped table lints clean with the summary line" bash -c 'python3 -I "$1" "$2" | grep -qx "ok: 5 states, 8 events, no unreachable state, no dead end, no ambiguity"' _ "$LINT" "$TABLE"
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

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
