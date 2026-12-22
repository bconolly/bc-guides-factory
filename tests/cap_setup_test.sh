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
    echo "echo \"\$@\" >> '$W/$n.calls'; printf '[%s]' \"\$@\" >> '$W/$n.argv'; cat >> '$W/$n.stdin'"
    echo "[ -z \"\${FAIL_${n}:-}\" ] || exit 7"
    echo "echo ok >> '$W/$n.done'"; } > "$C/$n/do.sh"
}
QUESTIONS='{"setup":{"notes":["Billed to your API key."],"questions":[
  {"id":"key","type":"secret","ask":"API key"},
  {"id":"cap","type":"usd","ask":"Monthly cap","flag":"--month-usd","default":"20"},
  {"id":"src","type":"dir","ask":"Source folder","flag":"--source","default":"."},
  {"id":"start","type":"yesno","ask":"Start it now?","flag":"--no-start","default":"yes","when":"no"}]}}'
stub_current() { stub alpha "$(jq -c '.commands.current = ["current.sh"]' <<<"$QUESTIONS")"; printf '%s\n' "$1" > "$C/alpha/current.sh"; }
stub alpha "$QUESTIONS"; stub beta; stub gamma
mkcap runner none '{"commands":{"run":["do.sh"]}}'

P="$W/project"
fresh() { rm -rf "$P" "$W"/*.calls "$W"/*.argv "$W"/*.stdin "$W"/*.done; mkdir -p "$P"; }
typed() { local in="$1"; shift; python3 "$PTY" READY "$in"$'\x04' -- bash -c 'stty -echo; echo READY; exec "$@"' _ bash "$@" >"$W/out" 2>&1; code=$?; }
setup() { local in="$1"; shift; typed "$in" "$CAP" setup --project "$P" "$@"; }
piped() { local in="$1"; shift; printf '%s' "$in" | timeout 20 bash "$CAP" setup --project "$P" "$@" >"$W/out" 2>&1; code=$?; }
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

stub_current 'cat >/dev/null; echo '\''{"key":true,"cap":"33","start":"no"}'\'
fresh; setup $'1\nn\n\n\n\ny\n'
check "current answers are the defaults" grep -qxF -- "install --month-usd 33 --source . --no-start" "$W/alpha.calls"
check "  ...and a secret already set is kept unless replaced" test ! -s "$W/alpha.stdin"
fresh; setup $'1\ny\nsk-new\n\n\n\ny\n'
check "  ...or replaced when asked" grep -qxF sk-new "$W/alpha.stdin"
for bad in "echo '{}'; echo '{}'" "echo '[]'" "echo text" ":" "echo '{}'; exit 3"; do
  stub_current "$bad"
  fresh; setup $'1 2\ny\nsk-9\n\n\n\ny\n'
  check "current answering [$bad] stops setup with nothing installed" untouched
  check "  ...saying so, with a non-zero exit" test "$code" = 2 -a "$(grep -c 'one JSON object' "$W/out")" = 1
done
stub alpha "$QUESTIONS"

fresh; mkdir -p "$P/.armature"; echo '{"not":"a record"}' > "$P/.armature/capabilities.local.json"; setup $'2\ny\n'
check "a malformed record is refused before anything runs" test "$code" = 2
check "  ...and nothing is called" none_called
typed $'n\n' "$CAP" setup --project "$W/factory"
check "the factory itself is refused" test "$code" = 2 -a "$(grep -c 'not the factory' "$W/out")" = 1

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

FLAGS=(--add alpha --secret-stdin alpha.key --yes)
refused() { test "$code" = 2 && shows "$1" && untouched; }

fresh; piped "" --add gamma --add beta --add gamma --yes
check "without a terminal, flags alone install the named capabilities" test "$code" = 0 -a "$(recorded)" = "beta gamma "
check "  ...each once, asking nothing" lacks "Add which?"
fresh; piped $'sk-flag-1\n' "${FLAGS[@]}" --set alpha.cap=7 --set alpha.start=n
check "answers by flag reach the installer, with defaults for the rest" grep -qxF -- "install --month-usd 7 --source . --no-start" "$W/alpha.calls"
check "  ...the secret on standard input only" grep -qxF sk-flag-1 "$W/alpha.stdin"
check "  ...never printed" lacks sk-flag-1
fresh; piped "" --add beta
check "without a terminal and without --yes it refuses, naming it" refused "--yes"
fresh; piped "" --yes
check "  ...without --add too" refused "--add NAME"
fresh; piped "" --add alpha --yes
check "  ...and without the secret" refused "--secret-stdin alpha.key"
stub eps '{"setup":{"questions":[{"id":"cap","type":"usd","ask":"Cap","flag":"--cap"}]}}'
fresh; piped "" --add eps --yes
check "  ...and without a value that has no default" refused "--set eps.cap=VALUE"
rm -rf "$C/eps"
mkfifo "$W/never"; exec 9<>"$W/never"
fresh; timeout 20 bash "$CAP" setup --project "$P" <&9 >"$W/out" 2>&1; code=$?
check "  ...and it does not wait for input" refused "--add NAME"
fresh; timeout 20 bash "$CAP" setup --project "$P" --add alpha --yes <&9 >"$W/out" 2>&1; code=$?
check "  ...even part way through" refused "--secret-stdin alpha.key"
exec 9>&-
fresh; piped "" --add alpha --yes --set alpha.key=sk-argv-2
check "--set refuses a secret" refused "--secret-stdin"
check "  ...without repeating it" lacks sk-argv-2
for stray in sk-argv-3 --secret=sk-argv-3; do
  fresh; piped "" --add beta --yes "$stray"
  check "a stray argument ($stray) is refused" refused "unknown argument"
  check "  ...without repeating its value" lacks sk-argv-3
done
for bad in "--set alpha.cap=abc" "--set alpha.nope=1" "--set beta.cap=1" "--set cap=1" "--set alpha.cap" "--secret-stdin alpha.cap" "--secret-stdin beta.key" "--secret-stdin alpha.key" "--add runner" "--add nope"; do
  fresh; read -ra words <<<"$bad"; piped $'sk-x\n' "${FLAGS[@]}" "${words[@]}"
  check "a bad flag is refused: $bad" refused "cap:"
done
fresh; piped sk-noeol "${FLAGS[@]}"
check "a secret with no final newline is taken" test "$code" = 0 -a "$(cat "$W/alpha.stdin")" = sk-noeol
fresh; piped "" "${FLAGS[@]}"
check "an empty secret on standard input is refused" refused "--secret-stdin"
fresh; setup $'sk-t\n\n\n' --add alpha --yes --set alpha.cap=9
check "at a terminal only what is missing is asked" test "$code" = 0 -a "$(cat "$W/alpha.calls")" = "install --month-usd 9 --source ."
check "  ...and --yes skips the confirmation" lacks "Install?"
jq '.requires += ["no-such-tool"]' "$C/beta/capability.json" > "$W/m" && cp "$W/m" "$C/beta/capability.json"
fresh; piped "" --add beta --add gamma --yes
check "with --yes the rest still installs when one lacks a tool" test "$code" = 1 -a "$(recorded)" = "gamma "
jq '.requires = ["bash"]' "$C/beta/capability.json" > "$W/m" && cp "$W/m" "$C/beta/capability.json"
stub_current 'echo '\''{"key":true}'\'
fresh; piped "" --add alpha --yes
check "a secret already set needs no flag" test "$code" = 0 -a ! -s "$W/alpha.stdin"
stub alpha "$QUESTIONS"
bash "$CAP" status beta --project "$P" --yes >"$W/out" 2>&1
check "the setup flags are for setup only" test "$?" = 2

mkdir -p "$W/a b"
NAMES=(alpha beta gamma)
seed_rng 20261223
SECRET_CHARS=(a Z 9 . - _ '$' '*' "'" '"' '\' = ' ' % ';')
installer_saw() { cat "$W"/*.argv "$W"/alpha.stdin 2>/dev/null; }
hides() { ! grep -rqF -- "$1" "$W"/*.argv "$W"/*.calls "$W/out" "$P" 2>/dev/null; }
CASES=30; same=0; hidden=0; secrets_given=0
for ((c = 0; c < CASES; c++)); do
  secret=sk-; for ((i = RANDOM % 8; i >= 0; i--)); do pick "${SECRET_CHARS[@]}"; secret+="$PICK"; done; secret+=z
  input=""; args=(--yes); picks=""
  for i in 0 1 2; do
    pick 0 1; [ "$PICK" = 1 ] || [ "$i$picks" = 2 ] || continue
    picks+="$((i + 1)) "; args+=(--add "${NAMES[i]}")
  done
  if [[ "$picks" == *1* ]]; then
    input+="$secret"$'\n'; args+=(--secret-stdin alpha.key); secrets_given=$((secrets_given+1))
    pick "" 0 7.50 100; input+="$PICK"$'\n'; [ -z "$PICK" ] || args+=(--set "alpha.cap=$PICK")
    pick "" . "$W/a b"; input+="$PICK"$'\n'; [ -z "$PICK" ] || args+=(--set "alpha.src=$PICK")
    pick "" y n yes No; input+="$PICK"$'\n'; [ -z "$PICK" ] || args+=(--set "alpha.start=$PICK")
  fi
  fresh; setup "$picks"$'\n'"$input"$'y\n'; by_prompt="$code $(installer_saw)"; ok=0; hides "$secret" && ok=1
  fresh
  if [[ "$picks" == *1* ]]; then piped "$secret"$'\n' "${args[@]}"; else piped "" "${args[@]}"; fi
  [ "$code $(installer_saw)" = "$by_prompt" ] && [ "$code" = 0 ] && same=$((same+1)) || echo "  picks $picks args ${args[*]}: [$code $(installer_saw)] is not [$by_prompt]"
  [ "$ok" = 1 ] && hides "$secret" && ok=2
  fresh; piped "" --add alpha --yes --set "alpha.key=$secret"
  [ "$ok" = 2 ] && [ "$code" = 2 ] && hides "$secret" && none_called && hidden=$((hidden+1)) || echo "  secret [$secret] args ${args[*]} was exposed"
done
check "property: answers by prompt and by flag give the installer the same ($same of $CASES, $secrets_given with a secret)" test "$same" = "$CASES" -a "$secrets_given" -gt 5
check "property: a secret never reaches an argument list, the output or the project ($hidden of $CASES)" test "$hidden" = "$CASES"

. "$C/_lib/ask.sh"
CASES=60; held=0; taken=0
for ((c = 0; c < CASES; c++)); do
  pick cap:usd src:dir start:yesno; id="${PICK%:*}"; type="${PICK#*:}"
  gen_text; pick "$TEXT" "$TEXT" 5 . yes; value="$PICK"
  ASK_ANSWER="$value"; ask_normalise "$type"; want=2; ! ask_type_ok "$type" "$ASK_ANSWER" || { want=0; taken=$((taken+1)); }
  fresh; piped $'k\n' "${FLAGS[@]}" --set "alpha.$id=$value"
  [ "$code" = "$want" ] && { [ "$want" = 0 ] || untouched; } && held=$((held+1)) || echo "  $type [$value]: exit $code, want $want"
done
check "property: a value by flag passes the same check as a typed one ($held of $CASES, $taken taken)" test "$held" = "$CASES" -a "$taken" -gt 10 -a "$taken" -lt "$CASES"

stub eps '{"setup":{"questions":[{"id":"src","type":"dir","ask":"Source repo","flag":"--src","optional":true}]}}'
fresh; setup $'\ny\n' --add eps
check "an empty line skips an optional question, passing no flag" test "$code" = 0 -a "$(cat "$W/eps.calls")" = install
check "  ...the prompt saying it can be skipped" shows "Source repo (Enter to skip)"
check "  ...and the summary saying it was" shows "Source repo: (skipped)"
fresh; setup $'/no/such\n.\ny\n' --add eps
check "a typed answer to an optional question is still checked" shows "Enter an existing folder"
check "  ...and passed once it is good" grep -qxF -- "install --src ." "$W/eps.calls"
fresh; setup "" --add eps
check "end of input at an optional question still installs nothing" untouched
fresh; piped "" --add eps --yes
check "without a terminal an optional question needs no flag" test "$code" = 0 -a "$(cat "$W/eps.calls")" = install
rm -rf "$C/eps"

mkdir -p "$C/rag/scripts" "$W/factory/plugins" "$W/bin" "$W/src/.git"
cp "$ROOT"/capabilities/rag/{capability.json,install.sh,.env.example} "$C/rag/"
cp "$ROOT"/capabilities/rag/scripts/{_common.sh,mcp-add.sh,install-hooks.sh,setup.sh,ingest.sh} "$C/rag/scripts/"
printf '#!/usr/bin/env bash\necho "$@" >> "%s/claude.calls"\ncase "$*" in "mcp get"*) exit 1 ;; esac\n' "$W" > "$W/bin/claude"
for n in uv docker curl; do printf '#!/usr/bin/env bash\nexit 0\n' > "$W/bin/$n"; done
chmod +x "$W"/bin/*
rag_setup() { fresh; rm -f "$C/rag/.env"; PATH="$W/bin:$PATH" setup "$@" --add rag; }
rag_env() { grep -E '^RAG_SOURCE_REPO=' "$C/rag/.env"; }
rag_setup "$W/src"$'\nn\ny\n'
check "rag's answers reach its real installer: source repo, not started" test "$code" = 0 -a "$(rag_env)" = "RAG_SOURCE_REPO=$W/src" -a "$(recorded)" = "rag "
check "  ...which registers the MCP server" grep -q "^plugin install armature-rag@armature" "$W/claude.calls"
rag_setup $'\nn\ny\n'
check "rag's source repo can be skipped" test "$code" = 0 -a -z "$(rag_env)" -a "$(recorded)" = "rag "
printf '#!/usr/bin/env bash\necho "$@" >> "%s/rag.calls"\n' "$W" > "$C/rag/install.sh"
rag_setup $'\n\ny\n'
check "by default rag starts now, with no source repo" test "$(cat "$W/rag.calls")" = "install --project $P"
rag_setup $'\nn\ny\n'
check "  ...and answering no passes --no-start" test "$(cat "$W/rag.calls")" = "install --project $P --no-start"
rm -rf "$C/rag"

R="$W/real"; mkdir -p "$R"; git -C "$R" init -q
typed $'q\n' "$ROOT/capabilities/cap.sh" setup --project "$R"
check "the real factory offers rag and active-security" bash -c "grep -qE ' rag +not added' '$W/out' && grep -qE ' active-security +not added' '$W/out'"
n=$(sed -nE 's/^ +([0-9]+) +active-security .*/\1/p' "$W/out")
typed "$n"$'\ny\n' "$ROOT/capabilities/cap.sh" setup --project "$R"
check "setup installs the real active-security capability" test "$code" = 0 -a -f "$R/.github/active-security/run.sh"
check "  ...saying the scope file is the owner's to fill in" shows "scope.toml is your authorisation"
check "  ...and leaving it as installed" cmp -s "$ROOT/capabilities/active-security/seed/docs/plan/scope.toml" "$R/docs/plan/scope.toml"
check "  ...and records it" grep -q "\"active-security\"" "$R/.armature/capabilities.json"

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
