#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PTY="$ROOT/tests/pty_run.py"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1
. "$ROOT/tests/_factory.sh" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT

mkfactory "$W/factory"; C="$W/factory/capabilities"; CAP="$C/cap.sh"
stub() {
  local n="$1" extra="${2:-}"; [ -n "$extra" ] || extra='{}'
  mkcap "$n" local "$(jq -cn --argjson e "$extra" '{commands:{install:["do.sh","install"],uninstall:["do.sh","uninstall"]}} * $e')"
  { echo '#!/usr/bin/env bash'
    echo "echo \"\$@\" >> '$W/$n.calls'; cat >> '$W/$n.stdin'"
    echo "[ -z \"\${FAIL_${n}:-}\" ] || exit 7"
    echo "echo ok >> '$W/$n.done'"; } > "$C/$n/do.sh"
}
QUESTIONS='{"setup":{"notes":["Billed to your API key."],"questions":[
  {"id":"key","type":"secret","ask":"API key"},
  {"id":"cap","type":"usd","ask":"Monthly cap","flag":"--month-usd","default":"20"},
  {"id":"src","type":"dir","ask":"Source folder","flag":"--source","default":"."},
  {"id":"start","type":"yesno","ask":"Start it now?","flag":"--no-start","default":"yes","when":"no"}]}}'
stub alpha "$QUESTIONS"; stub beta; stub gamma
mkcap runner none '{"commands":{"run":["do.sh"]}}'

P="$W/project"
fresh() { rm -rf "$P" "$W"/*.calls "$W"/*.stdin "$W"/*.done; mkdir -p "$P"; }
setup() { local in="$1"; shift; printf '%s' "$in" | bash "$CAP" setup --project "$P" "$@" >"$W/out" 2>&1; code=$?; }
shows() { grep -qF -- "$1" "$W/out"; }
lacks() { ! grep -qF -- "$1" "$W/out"; }
row() { grep -qE -- "^ +$1 +$2 +$3 " "$W/out"; }
called() { [ -e "$W/$1.calls" ]; }
none_called() { ! ls "$W"/*.calls >/dev/null 2>&1; }
untouched() { none_called && [ -z "$(ls -A "$P")" ]; }
recorded() { jq -r '.capabilities | keys[]' "$P/.armature/capabilities.local.json" 2>/dev/null | tr '\n' ' '; }

fresh; setup $'q\n'
check "lists installable capabilities with their state" row 1 alpha "not added"
check "  ...all of them" row 3 gamma "not added"
check "  ...but none that installs nothing" lacks runner
check "q installs nothing and exits 0" test "$code" = 0
check "  ...and changes nothing" untouched
fresh; setup ""
check "end of input installs nothing" untouched
fresh; setup $'9\nx\n2\ny\n'
check "an invalid choice asks again" shows "from 1 to 3"
check "  ...then installs the pick" test "$(recorded)" = "beta "
check "  ...exiting 0" test "$code" = 0
setup $'q\n'
check "a capability the project has is listed as added" row 2 beta added
fresh; setup $'2\nn\n'
check "answering no installs nothing" untouched
check "  ...after showing a summary" shows "Summary"
fresh; setup $'2 3\ny\n'
check "several picks are all installed" test "$(recorded)" = "beta gamma "
check "  ...and an installer with no secret gets no input" test ! -s "$W/beta.stdin"

fresh; setup $'1\nsk-secret-9\n\n\nn\ny\n'
check "the answers reach the installer as flags, with defaults" grep -qxF -- "install --month-usd 20 --source . --no-start" "$W/alpha.calls"
check "  ...and the secret on standard input only" grep -qxF sk-secret-9 "$W/alpha.stdin"
check "  ...never printed" lacks sk-secret-9
check "  ...notes are shown" shows "Billed to your API key."
check "  ...and the summary shows the answers" shows "Monthly cap: 20"
fresh; setup $'1\nk\n7.50\n\n\ny\n'
check "a yesno flag is left out when the answer does not match when" grep -qxF -- "install --month-usd 7.50 --source ." "$W/alpha.calls"
fresh; setup $'1\nk\n'
check "end of input during the questions installs nothing" untouched

fresh; setup $'2 3\ny\n' ; fresh; FAIL_beta=1 setup $'2 3\ny\n'
check "one failure does not stop the others" test "$(recorded)" = "gamma "
check "  ...and the exit code is 1" test "$code" = 1
check "  ...naming what was not installed" shows "not installed: beta"

jq '.requires = ["bash","no-such-tool"]' "$C/beta/capability.json" > "$W/m" && cp "$W/m" "$C/beta/capability.json"
fresh; setup $'2 3\nn\n'
check "a missing requirement is named" shows "missing: no-such-tool"
check "  ...offering the rest" shows "Continue with gamma only?"
check "  ...and no installs nothing" untouched
fresh; setup $'2 3\ny\ny\n'
check "yes continues with the rest" test "$(recorded)" = "gamma "
check "  ...and the exit code is 1" test "$code" = 1
fresh; setup $'2\ny\n'
check "with nothing left to install it stops, exit 1" test "$code" = 1
check "  ...changing nothing" untouched
jq '.requires = ["bash"]' "$C/beta/capability.json" > "$W/m" && cp "$W/m" "$C/beta/capability.json"

stub delta '{"commands":{"check":["check.sh"]}}'
printf 'echo "missing: Docker is not running"; cat >/dev/null; exit 1\n' > "$C/delta/check.sh"
fresh; setup $'3 2\ny\ny\n'
check "a check command's problems are shown" shows "missing: Docker is not running"
check "  ...without reading the answers" test "$(recorded)" = "beta "
rm -rf "$C/delta"

stub alpha "$(jq -c '.commands.current = ["current.sh"]' <<<"$QUESTIONS")"
printf 'cat >/dev/null; echo '\''{"key":true,"cap":"33","start":"no"}'\''\n' > "$C/alpha/current.sh"
fresh; setup $'1\nn\n\n\n\ny\n'
check "current answers are the defaults" grep -qxF -- "install --month-usd 33 --source . --no-start" "$W/alpha.calls"
check "  ...and a secret already set is kept unless replaced" test ! -s "$W/alpha.stdin"
fresh; setup $'1\ny\nsk-new\n\n\n\ny\n'
check "  ...or replaced when asked" grep -qxF sk-new "$W/alpha.stdin"
stub alpha "$(jq -c '.commands.current = ["current.sh"]' <<<"$QUESTIONS")"
for bad in "echo '{}'; echo '{}'" "echo '[]'" "echo text" ":" "echo '{}'; exit 3"; do
  printf '%s\n' "$bad" > "$C/alpha/current.sh"
  fresh; setup $'1 2\ny\nsk-9\n\n\n\ny\n'
  check "current answering [$bad] stops setup with nothing installed" untouched
  check "  ...saying so, with a non-zero exit" test "$code" = 2 -a "$(grep -c 'one JSON object' "$W/out")" = 1
done
stub alpha "$QUESTIONS"

fresh; mkdir -p "$P/.armature"; echo '{"not":"a record"}' > "$P/.armature/capabilities.local.json"; setup $'2\ny\n'
check "a malformed record is refused before anything runs" test "$code" = 2
check "  ...and nothing is called" none_called
printf 'n\n' | bash "$CAP" setup --project "$W/factory" >/dev/null 2>&1
check "the factory itself is refused" test "$?" = 2

fresh; python3 "$PTY" "Add which?" $'1\n' "(hidden): " $'sk-tty-77\n' "Monthly cap" $'\n' "Source folder" $'\n' "Start it now?" $'\n' "Install?" $'y\n' -- bash "$CAP" setup --project "$P" >"$W/out" 2>&1; code=$?
check "at a terminal setup installs" test "$code" = 0 -a "$(recorded)" = "alpha "
check "  ...the hidden secret reaching the installer" grep -qxF sk-tty-77 "$W/alpha.stdin"
check "  ...and never shown" lacks sk-tty-77

tree() { (cd "$P" && find . | LC_ALL=C sort); }
NAMES=(alpha beta gamma)
jq '.requires = ["bash"]' "$C/gamma/capability.json" > "$W/gamma.json"
seed_rng 20261222
CASES=100; held=0; installed=0; declined=0
for ((c = 0; c < CASES; c++)); do
  fresh
  unset FAIL_alpha FAIL_beta FAIL_gamma
  picks=""; input_picks=""; want=""; fails=0; miss=0
  for i in 0 1 2; do
    pick 0 1; [ "$PICK" = 1 ] || continue
    picks="$picks ${NAMES[i]}"; input_picks="$input_picks $((i + 1))"
  done
  [ -n "$picks" ] || { picks=" beta"; input_picks=2; }
  pick 0 0 1; miss="$PICK"
  if [ "$miss" = 1 ]; then jq '.requires += ["no-such-tool"]' "$W/gamma.json" > "$C/gamma/capability.json"; else cp "$W/gamma.json" "$C/gamma/capability.json"; fi
  for n in $picks; do
    pick 0 0 1; [ "$PICK" = 0 ] || export "FAIL_$n=1"
    [ "$n" = gamma ] && [ "$miss" = 1 ] && continue
    [ "$PICK" = 1 ] && fails=1 || want="$want$n "
  done
  input="$input_picks"$'\n'
  if [ "$miss" = 1 ] && [[ "$picks" == *gamma* ]]; then fails=1; [ "$picks" = " gamma" ] || input+=$'y\n'; fi
  [[ "$picks" != *alpha* ]] || input+=$'k\n\n\n\n'
  pick y y n "" eof; final="$PICK"
  case "$final" in eof) ;; *) input+="$final"$'\n' ;; esac
  before=$(tree)
  setup "$input"
  if [ "$final" = y ] && [ "$picks$miss" != " gamma1" ]; then
    installed=$((installed+1))
    got=$(recorded); done_names=""; for n in "${NAMES[@]}"; do [ ! -e "$W/$n.done" ] || done_names="$done_names$n "; done
    [ "$got" = "$want" ] && [ "$done_names" = "$want" ] && [ "$code" = "$fails" ] && held=$((held+1)) || echo "  picks$picks miss=$miss: recorded [$got] done [$done_names] want [$want] exit $code"
  else
    declined=$((declined+1))
    none_called && [ "$(tree)" = "$before" ] && held=$((held+1)) || echo "  picks$picks final=[$final]: something changed"
  fi
done
unset FAIL_alpha FAIL_beta FAIL_gamma
check "property: recorded is what installed, and without a yes nothing runs or changes ($held of $CASES; $installed yes, $declined not)" test "$held" = "$CASES" -a "$installed" -gt 20 -a "$declined" -gt 20

R="$W/real"; mkdir -p "$R"; git -C "$R" init -q
printf 'q\n' | bash "$ROOT/capabilities/cap.sh" setup --project "$R" >"$W/out" 2>&1
check "the real factory offers rag and active-security" bash -c "grep -qE ' rag +not added' '$W/out' && grep -qE ' active-security +not added' '$W/out'"
n=$(sed -nE 's/^ +([0-9]+) +active-security .*/\1/p' "$W/out")
printf '%s\ny\n' "$n" | bash "$ROOT/capabilities/cap.sh" setup --project "$R" >"$W/out" 2>&1; code=$?
check "setup installs the real active-security capability" test "$code" = 0 -a -f "$R/.github/active-security/run.sh"
check "  ...and records it" grep -q "\"active-security\"" "$R/.armature/capabilities.json"

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
