#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/lib/frontmatter.sh"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1
. "$ROOT/tests/_factory.sh" || exit 1
W=$(mktemp -d); trap 'drop_scratch "$W"' EXIT
rc() { "$@" >/dev/null 2>&1; echo $?; }
rejects() { ! bash "$CAP" validate >/dev/null 2>&1; }

check "the factory's own manifests are valid" bash "$ROOT/capabilities/cap.sh" validate
check "the rag manifest declares exactly the reviewers' two snippets tools" bash -c "[ \"\$(jq -c '.provides.reviewer_tools' '$ROOT/capabilities/rag/capability.json')\" = '[\"mcp__plugin_armature-rag_snippets__search_snippets\",\"mcp__plugin_armature-rag_snippets__get_snippet\"]' ]"

F="$W/factory"; C="$F/capabilities"; mkfactory "$F"
CAP="$C/cap.sh"
mkcap demo local "$(jq -c '. * {provides:{mcp_servers:["demo"],reviewer_tools:["mcp__demo__read_thing"]}}' <<<"$INST")"
mkcap shared project "$(jq -c '. * {provides:{project_files:[".github/workflows/shared.yml"]}}' <<<"$INST")"
mkcap runner none '{"commands":{"run":["do.sh"]}}'
mkcap child none '{"depends":["runner"],"commands":{"run":["do.sh","{project}"]}}'
check "a valid set of test capabilities passes validate" bash "$CAP" validate

bad() {
  local label="$1" patch="$2"; rm -rf "$C/zz"; mkcap zz local "$(jq -c ". * $patch" <<<"$INST")"
  check "validate rejects $label" rejects
  rm -rf "$C/zz"
}
bad "a wildcard reviewer tool" '{provides:{mcp_servers:["zz"],reviewer_tools:["mcp__zz__*"]}}'
bad "a reviewer tool on an undeclared server" '{provides:{mcp_servers:["zz"],reviewer_tools:["mcp__other__read"]}}'
bad "a whole-server reviewer tool name" '{provides:{mcp_servers:["zz"],reviewer_tools:["mcp__zz"]}}'
bad "a command path with .." '{commands:{install:["../x.sh"]}}'
bad "an absolute command path" '{commands:{status:["/bin/sh"]}}'
bad "a missing command script" '{commands:{status:["nope.sh"]}}'
bad "a name that differs from the folder" '{name:"other"}'
bad "a version that is not MAJOR.MINOR.PATCH" '{version:"1.0"}'
bad "an unknown scope" '{scope:"global"}'
bad "a scope that is only part of a scope name" '{scope:"loc"}'
bad "an unknown dependency" '{depends:["ghost"]}'
bad "a requires entry with shell characters" '{requires:["bash; rm"]}'
bad "a project file outside the project" '{provides:{project_files:["../x"]}}'
rm -rf "$C/zz"; mkcap zz local '{}'
check "validate rejects a local capability without install and uninstall" rejects
rm -rf "$C/zz"; mkcap zz none "$INST"
check "validate rejects a per-use capability with install commands" rejects
rm -rf "$C/zz"; mkdir -p "$C/zz" "$W/elsewhere"; echo '{}' > "$W/elsewhere/capability.json"; ln -s "$W/elsewhere/capability.json" "$C/zz/capability.json"
check "validate rejects a symbolic link manifest" rejects
rm -rf "$C/zz"

bad "a check command path with .." '{commands:{check:["../x.sh"]}}'
bad "a missing current command script" '{commands:{current:["nope.sh"]}}'
bad "a check command that is not a list" '{commands:{check:"do.sh"}}'
rm -rf "$C/zz"; mkcap zz local "$(jq -c '.commands += {check:["do.sh"],current:["do.sh"]}' <<<"$INST")"
check "validate accepts optional check and current commands" bash "$CAP" validate
rm -rf "$C/zz"

mkfactory "$W/sf"; MAIN="$C"; C="$W/sf/capabilities"; mkcap zz local "$INST"; C="$MAIN"
SM="$W/sf/capabilities/zz/capability.json"; cp "$SM" "$W/base.json"
vrc() { rc bash "$W/sf/capabilities/cap.sh" validate; }
with_setup() { jq --argjson s "$1" '.setup = $s' "$W/base.json" > "$SM"; }
FULL='{"notes":["Billed to your API key."],"questions":[{"id":"api_key","type":"secret","ask":"API key"},{"id":"month_cap","type":"usd","ask":"Cap, US$","flag":"--month-usd","default":"12.50"},{"id":"src","type":"dir","ask":"Folder","flag":"--source-repo","default":"../app"},{"id":"start","type":"yesno","ask":"Start now?","flag":"--no-start","default":"yes","when":"no"}]}'
for ok_setup in "$FULL" '{}' '{"notes":["Only notes."]}' '{"questions":[]}'; do
  with_setup "$ok_setup"; check "validate accepts the setup block ${ok_setup:0:40}" test "$(vrc)" = 0
done
for bad_setup in null '"x"' '[]' '{"extra":1}' '{"notes":"x"}' '{"notes":[""]}' '{"questions":{}}' '{"questions":[5]}'; do
  with_setup "$bad_setup"; check "validate rejects the setup block $bad_setup" test "$(vrc)" = 1
done

with_setup "$(jq -c '.questions[2].default = "-x"' <<<"$FULL")"; check "validate rejects a dir default starting with a dash" test "$(vrc)" = 1
quiet() { bash "$W/sf/capabilities/cap.sh" validate 2>&1 | no_ctrl; }
with_setup '{"a\u001bb":1,"questions":[{"id":"i\u001bd","type":"usd","ask":"x","flag":"--x","o\u007fk":1}]}'
check "validate prints rejected ids and field names without control characters" quiet
jq '.commands.status = ["a\u001bb.sh"]' "$W/base.json" > "$SM"
check "validate prints a missing script name without control characters" quiet
cp "$W/base.json" "$SM"

for t in '' '"type":5,' '"type":null,' '"type":["usd"],'; do
  with_setup "{\"questions\":[{\"id\":\"i\",$t\"ask\":\"x\",\"flag\":\"--x\",\"default\":\"1\"}]}"
  check "validate names the allowed types for a default with type ${t:-missing}" bash -c "bash '$W/sf/capabilities/cap.sh' validate 2>&1 | grep -qF 'zz: setup question i: type must be usd, dir, yesno or secret'"
done
cp "$W/base.json" "$SM"

for v in true false; do
  with_setup "$(jq -c --argjson v "$v" '.questions[2].optional = $v' <<<"$FULL")"; check "validate accepts optional $v on a dir question" test "$(vrc)" = 0
done
for bad in '.questions[2].optional = "yes"' '.questions[2].optional = null' '.questions[0].optional = true' '.questions[1].optional = true' '.questions[3].optional = true'; do
  with_setup "$(jq -c "$bad" <<<"$FULL")"; check "validate rejects $bad" test "$(vrc)" = 1
done

for flag in --project --add --set --secret-stdin --yes --wipe; do
  with_setup "$(jq -c --arg f "$flag" '.questions[1].flag = $f' <<<"$FULL")"; check "validate rejects the reserved flag $flag" test "$(vrc)" = 1
done

gen_setup() {
  local n=$((RANDOM % 4 + 1)) i t secret=0 q list=""
  for ((i = 0; i < n; i++)); do
    pick usd dir yesno secret; t="$PICK"
    [ "$t" != secret ] || { [ "$secret" = 0 ] || t=usd; secret=1; }
    q="\"id\":\"q$i\",\"type\":\"$t\",\"ask\":\"Question $i?\""
    [ "$t" = secret ] || q="$q,\"flag\":\"--q$i-x\""
    [ "$t" != yesno ] || { pick yes no; q="$q,\"when\":\"$PICK\""; }
    if [ "$t" != secret ] && [ $((RANDOM % 2)) = 0 ]; then
      case "$t" in usd) pick 0 5 12.50 ;; dir) pick . ../app "/a b" ;; yesno) pick yes no ;; esac
      q="$q,\"default\":\"$PICK\""
    fi
    list="$list${list:+,}{$q}"
  done
  GEN="{\"notes\":[\"n\"],\"questions\":[$list]}"
}
BADTEXT=('""' 5 null '[]' '"a\nb"' '"a\u001bb"')
break_setup() {
  local i="$1" t="$2" field v
  pick id type ask flag default when unknown; field="$PICK"
  case "$field" in
    id) pick "${BADTEXT[@]}" '"A"' '"a b"' '"1a"' del ;;
    type) pick "${BADTEXT[@]}" '"int"' del ;;
    ask) pick "${BADTEXT[@]}" del ;;
    flag) if [ "$t" = secret ]; then pick '"--key"'; else pick "${BADTEXT[@]}" '"x"' '"-x"' '"--"' '"--X"' '"--a b"' '"--a=b"' '"--project"' '"--yes"' '"--wipe"' del; fi ;;
    default) case "$t" in
        usd) pick "${BADTEXT[@]}" '"abc"' '"-1"' '"1."' '"5\n"' 5 ;; yesno) pick "${BADTEXT[@]}" '"maybe"' true ;;
        dir) pick "${BADTEXT[@]}" true '"-x"' ;; secret) pick '"hunter2"' ;;
      esac ;;
    when) if [ "$t" = yesno ]; then pick "${BADTEXT[@]}" '"maybe"' del; else pick '"yes"'; fi ;;
    unknown) field=defualt; pick 1 ;;
  esac
  v="$PICK"
  if [ "$v" = del ]; then BROKE=".questions[$i] |= del(.$field)"; else BROKE=".questions[$i].$field = $v"; fi
}

seed_rng 20261222
held=0; accepted=0; CASES=100
for ((c = 0; c < CASES; c++)); do
  gen_setup; with_setup "$GEN"; [ "$(vrc)" = 0 ] && accepted=$((accepted+1)) || echo "  rejected: $GEN"
  n=$(jq '.questions | length' <<<"$GEN"); i=$((RANDOM % n))
  break_setup "$i" "$(jq -r ".questions[$i].type" <<<"$GEN")"
  with_setup "$(jq -c "$BROKE" <<<"$GEN")"; [ "$(vrc)" = 1 ] && held=$((held+1)) || echo "  accepted: $BROKE on $GEN"
done
check "property: every generated setup block is valid ($accepted of $CASES)" test "$accepted" = "$CASES"
check "property: one broken field in a valid setup block fails validate ($held of $CASES)" test "$held" = "$CASES"
for dup in '.setup.questions[2].id = "month_cap"' '.setup.questions[2].flag = "--month-usd"' '.setup.questions += [{id:"k2",type:"secret",ask:"Second"}]'; do
  with_setup "$FULL"; jq "$dup" "$SM" > "$W/m" && mv "$W/m" "$SM"; check "validate rejects $dup" test "$(vrc)" = 1
done

gen_json() {
  local d="$1" i n key
  if [ "$d" -ge 3 ] || [ $((RANDOM % 3)) != 0 ]; then
    pick null true false 0 1 -1.5 1e400 '""' '"x"' '"zz"' '"../x"' '"--x"' '"a\nb"' '"a\u0000b"' '"[("' '"local"' '"secret"' '[]' '{}'
    J="$J$PICK"; return 0
  fi
  n=$((RANDOM % 3)); key=$((RANDOM % 2))
  [ "$key" = 0 ] && J="$J[" || J="$J{"
  for ((i = 0; i < n; i++)); do
    [ "$i" = 0 ] || J="$J,"
    [ "$key" = 0 ] || { pick schema name commands install provides setup questions notes id type flag default when; J="$J\"$PICK\":"; }
    gen_json $((d+1))
  done
  [ "$key" = 0 ] && J="$J]" || J="$J}"
}
with_setup "$FULL"; cp "$SM" "$W/full.json"
ended=0
for ((c = 0; c < CASES; c++)); do
  J=""; gen_json 0; r=$RANDOM
  if [ $((c % 10)) = 0 ]; then printf '%s\n' "$J" > "$SM"
  else jq --argjson v "$J" --argjson r "$r" '[paths] as $p | setpath($p[$r % ($p | length)]; $v)' "$W/full.json" > "$SM"; fi
  code=$(vrc); case "$code" in 0|1) ended=$((ended+1)) ;; *) echo "  exit $code on $(cat "$SM")" ;; esac
done
check "property: validate ends in 0 or 1 on any JSON ($ended of $CASES)" test "$ended" = "$CASES"

P="$W/project"; mkdir -p "$P"; git -C "$P" init -q
check "unknown command is a usage error" [ "$(rc bash "$CAP" frobnicate)" = 2 ]
check "unknown capability is refused" [ "$(rc bash "$CAP" install ghost --project "$P")" = 2 ]
check "installing a per-use capability is refused" [ "$(rc bash "$CAP" install runner --project "$P")" = 2 ]
check "running against the factory itself is refused" [ "$(rc bash "$CAP" install demo --project "$F")" = 2 ]
check "extra arguments outside install and uninstall are refused" [ "$(rc bash "$CAP" status demo --project "$P" -- x)" = 2 ]

check "run passes extra arguments to the run command" bash -c "bash '$CAP' run runner --project '$P' -- --flag 'two words' >/dev/null 2>&1 && grep -qxF -- '--flag two words' '$W/runner.calls'"
check "run substitutes the project in the run command" bash -c "bash '$CAP' run child --project '$P' >/dev/null 2>&1 && grep -qxF '$(cd "$P" && pwd -P)' '$W/child.calls'"
check "run exits with the run command's own exit code" [ "$(FAIL_RUNNER=1 rc bash "$CAP" run runner --project "$P")" = 7 ]
check "run is refused for a capability with no run command" [ "$(rc bash "$CAP" run demo --project "$P")" = 2 ]
ctl="$W/e"$'\e'"x"; mkdir -p "$ctl" "$W/cdp/here/proj" "$W/cdp/other/proj"
cd() { case "$*" in *$'\e'*) echo "bash: cd: $*: Permission denied" >&2; return 1 ;; esac; builtin cd "$@"; }
export -f cd
for c in "status demo" "run runner"; do
  OUT="$(bash "$CAP" $c --project "$ctl" 2>&1)"; CODE=$?
  check "$c on a folder that cannot be entered names it without control characters" eval '[ $CODE = 2 ] && grep -qF "cap: project folder cannot be entered" <<<"$OUT" && no_ctrl <<<"$OUT"'
done
unset -f cd
(builtin cd "$W/cdp/here" && CDPATH="$W/cdp/other" bash "$CAP" install demo --project proj >/dev/null 2>&1)
check "cap.sh does not follow an exported CDPATH for a relative --project" eval '[ -f "$W/cdp/here/proj/.armature/capabilities.local.json" ] && [ -z "$(ls -A "$W/cdp/other/proj")" ]'
jq '.requires = ["bash","definitely-not-a-command"]' "$C/runner/capability.json" > "$W/m" && mv "$W/m" "$C/runner/capability.json"
: > "$W/child.calls"
check "run is refused when a required command is missing" [ "$(rc bash "$CAP" run runner --project "$P")" = 2 ]
check "run is refused when a dependency's required command is missing" bash -c "[ \$(bash '$CAP' run child --project '$P' >/dev/null 2>&1; echo \$?) = 2 ] && [ ! -s '$W/child.calls' ]"
jq '.requires = ["bash"]' "$C/runner/capability.json" > "$W/m" && mv "$W/m" "$C/runner/capability.json"

out=$(bash "$CAP" install demo --project "$P" -- --flag "two words" 2>&1); code=$?
check "install runs the manifest command with the project and extra arguments" bash -c "[ $code = 0 ] && grep -qxF 'install $(cd "$P" && pwd -P) --flag two words' '$W/demo.calls'"
check "install records a local capability in the local record" bash -c "jq -e '.capabilities.demo.version == \"1.0.0\" and (.capabilities.demo.installed | test(\"^[0-9]{4}-[0-9]{2}-[0-9]{2}\$\"))' '$P/.armature/capabilities.local.json' >/dev/null"
check "the local record is kept out of git" git -C "$P" check-ignore -q .armature/capabilities.local.json
check "a second install does not add the ignore line twice" bash -c "bash '$CAP' install demo --project '$P' >/dev/null 2>&1; [ \$(grep -cxF '/.armature/capabilities.local.json' '$P/.git/info/exclude') = 1 ]"
check "a project capability is recorded in the committed record" bash -c "bash '$CAP' install shared --project '$P' >/dev/null 2>&1 && jq -e '.capabilities.shared' '$P/.armature/capabilities.json' >/dev/null && ! git -C '$P' check-ignore -q .armature/capabilities.json"
check "status shows the record and runs the status command" bash -c "bash '$CAP' status demo --project '$P' 2>&1 | grep -qF 'record: 1.0.0, installed' && grep -qx 'status .*' '$W/demo.calls'"
check "list marks recorded capabilities" bash -c "bash '$CAP' list --project '$P' | grep -E '^demo ' | grep -qF '[recorded 1.0.0]'"

mkdir -p "$P/.github/workflows" && touch "$P/.github/workflows/shared.yml"
check "doctor passes on a healthy project" bash "$CAP" doctor --project "$P"
jq '.version = "1.1.0"' "$C/demo/capability.json" > "$W/m" && mv "$W/m" "$C/demo/capability.json"
check "doctor warns when the factory has a newer version, without failing" bash -c "out=\$(bash '$CAP' doctor --project '$P'); [ \$? = 0 ] && grep -qF 'WARN demo recorded at 1.0.0, factory has 1.1.0' <<<\"\$out\""
rm "$P/.github/workflows/shared.yml"
check "doctor fails when a declared project file is missing" bash -c "out=\$(bash '$CAP' doctor --project '$P'); [ \$? = 1 ] && grep -qF 'FAIL shared should have written .github/workflows/shared.yml' <<<\"\$out\""
touch "$P/.github/workflows/shared.yml"
check "doctor fails when a status command fails" bash -c "FAIL_DEMO=1 bash '$CAP' doctor --project '$P' | grep -qF 'FAIL demo status command failed'"
jq '.capabilities.ghost = {version:"1.0.0",installed:"2026-01-01"}' "$P/.armature/capabilities.json" > "$W/r" && cp "$W/r" "$P/.armature/capabilities.json"
check "doctor fails on a recorded capability the factory does not have" bash -c "bash '$CAP' doctor --project '$P' | grep -qF 'FAIL ghost is recorded'"
jq 'del(.capabilities.ghost)' "$P/.armature/capabilities.json" > "$W/r" && cp "$W/r" "$P/.armature/capabilities.json"
mkdir -p "$P/.claude/agents"
printf -- '---\nname: r\ntools: Read, mcp__demo__read_thing, mcp__mystery__do\n---\nbody\n' > "$P/.claude/agents/r.md"
dout=$(bash "$CAP" doctor --project "$P")
check "doctor accepts an agent tool a capability declares" grep -qF 'ok   r.md tool mcp__demo__read_thing is declared' <<<"$dout"
check "doctor warns about an agent tool no capability declares" grep -qF 'WARN r.md lists mcp__mystery__do' <<<"$dout"

rm -f "$P/.armature/capabilities.local.json"
check "a failed install records nothing and exits 1" bash -c "[ \$(FAIL_DEMO=1 bash '$CAP' install demo --project '$P' >/dev/null 2>&1; echo \$?) = 1 ] && [ ! -e '$P/.armature/capabilities.local.json' ]"
bash "$CAP" install demo --project "$P" >/dev/null 2>&1
check "a failed uninstall keeps the record" bash -c "FAIL_DEMO=1 bash '$CAP' uninstall demo --project '$P' >/dev/null 2>&1; jq -e '.capabilities.demo' '$P/.armature/capabilities.local.json' >/dev/null"
check "uninstall runs the command and removes the record" bash -c "bash '$CAP' uninstall demo --project '$P' >/dev/null 2>&1 && grep -qx 'uninstall .*' '$W/demo.calls' && jq -e '.capabilities | has(\"demo\") | not' '$P/.armature/capabilities.local.json' >/dev/null"
jq '.requires = ["bash","definitely-not-a-command"]' "$C/demo/capability.json" > "$W/m" && mv "$W/m" "$C/demo/capability.json"
check "install is refused when a required command is missing" [ "$(rc bash "$CAP" install demo --project "$P")" = 2 ]
jq '.requires = ["bash"]' "$C/demo/capability.json" > "$W/m" && mv "$W/m" "$C/demo/capability.json"

P2="$W/p2"; mkdir -p "$P2" "$W/target"; ln -s "$W/target" "$P2/.armature"
check "a symbolic link .armature folder is refused" [ "$(rc bash "$CAP" install demo --project "$P2")" = 2 ]
P3="$W/p3"; mkdir -p "$P3/.armature"; echo '{"not":"a record"}' > "$P3/.armature/capabilities.local.json"
check "a malformed record is refused, not overwritten" bash -c "[ $(rc bash "$CAP" install demo --project "$P3") = 2 ] && grep -qF '\"not\"' '$P3/.armature/capabilities.local.json'"
Q="$W/kept"; mkdir -p "$Q"; git -C "$Q" init -q
LEFT='WARN demo: the last install did not complete'
warned() { bash "$CAP" doctor --project "$1" 2>&1 | grep -qF "$LEFT"; }
failed_install() { FAIL_DEMO=1 bash "$CAP" install demo --project "$1" >/dev/null 2>&1; }
good_install() { bash "$CAP" install demo --project "$1" >/dev/null 2>&1; }
failed_install "$Q"
check "doctor warns after a failed first install, with no record, without failing" bash -c "out=\$(bash '$CAP' doctor --project '$Q'); [ \$? = 0 ] && grep -qF '$LEFT' <<<\"\$out\""
check "the marker of a local capability stays out of git" test -z "$(git -C "$Q" status --porcelain)"
good_install "$Q"
check "a completed install clears the warning" bash -c "[ ! -e '$Q/.armature/demo.incomplete' ]"
check "no warning is left after a completed install" eval '! warned "$Q"'
failed_install "$Q"
check "doctor warns after a failed re-install at the recorded version" warned "$Q"
bash "$CAP" uninstall demo --project "$Q" >/dev/null 2>&1
check "uninstall clears the warning" eval '! warned "$Q"'

good_install "$Q"; failed_install "$Q"; rm "$Q/.armature/demo.incomplete"; mkdir "$Q/.armature/demo.incomplete"; calls="$(cat "$W/demo.calls")"
check "uninstall refuses a folder in place of the marker before the uninstaller runs" eval '[ $(rc bash "$CAP" uninstall demo --project "$Q") = 2 ] && [ "$(cat "$W/demo.calls")" = "$calls" ]'
rm -rf "$Q/.armature"

cp "$C/demo/do.sh" "$W/do.sh.keep"
for code in 2 3 7 126; do
  rm -rf "$Q/.armature"; printf 'exit %s\n' "$code" > "$C/demo/do.sh"
  check "an installer that exits $code fails the install with exit 1 and leaves a warning" eval '[ $(rc bash "$CAP" install demo --project "$Q") = 1 ] && warned "$Q"'
done
printf 'mkdir "$2/.armature/capabilities.local.json"\n' > "$C/demo/do.sh"; rm -rf "$Q/.armature"
check "an install whose record cannot be written fails and leaves a warning" eval '! good_install "$Q" && [ -z "$(ls -A "$Q/.armature/capabilities.local.json")" ] && warned "$Q"'
printf 'echo junk > "$2/.armature/capabilities.local.json"\n' > "$C/demo/do.sh"; rm -rf "$Q/.armature"
check "an install that finds a spoiled record afterwards leaves it and warns" eval '! good_install "$Q" && grep -qx junk "$Q/.armature/capabilities.local.json" && warned "$Q"'
rm -rf "$Q/.armature"
printf 'kill -TERM $PPID\n' > "$C/demo/do.sh"
good_install "$Q"
check "an install that is stopped part way leaves a warning" warned "$Q"
cp "$W/do.sh.keep" "$C/demo/do.sh"

rm -rf "$Q/.armature"; mkdir -p "$Q/.armature"; echo keep > "$W/marked"; ln -s "$W/marked" "$Q/.armature/demo.incomplete"
check "a symbolic link marker is refused and not written through" bash -c "[ $(rc bash "$CAP" install demo --project "$Q") = 2 ] && grep -qx keep '$W/marked'"
check "doctor still warns for a symbolic link marker" warned "$Q"
rm "$Q/.armature/demo.incomplete"; mkfifo "$Q/.armature/demo.incomplete"
check "a marker that is not a plain file is refused" [ "$(rc timeout 20 bash "$CAP" install demo --project "$Q")" = 2 ]

rm -rf "$Q/.armature"; mkdir -p "$Q/.armature"; : > "$Q/.armature/$(printf 'e\033[31m').incomplete"
jq -n '{schema:1,capabilities:{demo:{version:"1\u001b]0;x\u0007",installed:"2\u001b[2J"},"g\u001bh":{version:"1",installed:"1"}}}' > "$Q/.armature/capabilities.local.json"
for c in doctor list 'status demo'; do
  check "$c prints nothing from the project with control characters" eval 'bash "$CAP" $c --project "$Q" 2>&1 | no_ctrl'
done

held=0; CASES=30
seed_rng "$RANDOM"
for ((c = 0; c < CASES; c++)); do
  rm -rf "$Q/.armature"; want=0; ops=""
  for ((i = RANDOM % 5; i >= 0; i--)); do
    pick install failed-install uninstall failed-uninstall; ops="$ops $PICK"
    case "$PICK" in
      install) good_install "$Q"; want=0 ;;
      failed-install) failed_install "$Q"; want=1 ;;
      uninstall) bash "$CAP" uninstall demo --project "$Q" >/dev/null 2>&1; want=0 ;;
      failed-uninstall) FAIL_DEMO=1 bash "$CAP" uninstall demo --project "$Q" >/dev/null 2>&1 ;;
    esac
  done
  got=0; ! warned "$Q" || got=1
  if [ "$got" = "$want" ]; then held=$((held+1)); else echo "  case $c:$ops"; fi
done
check "property: doctor warns exactly when the last install did not complete ($held of $CASES)" test "$held" = "$CASES"

mkfactory "$W/cf"; MAIN="$C"; C="$W/cf/capabilities"; CCAP="$C/cap.sh"; ESC=$'\e'
mkcap dirty local "$(jq -c --arg e "$ESC" '. * {version:"1.0.0",description:("d"+$e+"[2J"),provides:{project_files:[("f"+$e)]}}' <<<"$INST")"
mkcap chk local "$(jq -c '.commands += {check:["check.sh"]}' <<<"$INST")"
printf 'printf "missing: a\\033[31m\\nmissing: b\\033]0;x\\007\\n"; exit 1\n' > "$C/chk/check.sh"
CQ="$W/dirtyproj"; mkdir -p "$CQ/.claude/agents" "$CQ/.armature"
printf -- '---\nname: r\ntools: mcp__a__b%s[2J, mcp__ok__ok\n---\n' "$ESC" > "$CQ/.claude/agents/a${ESC}b.md"
jq -n '{schema:1,capabilities:{dirty:{version:"1.0.0",installed:"1"}}}' > "$CQ/.armature/capabilities.local.json"
: > "$CQ/.armature/x; rm -rf y.incomplete"; : > "$CQ/.armature/ghost.incomplete"; : > "$CQ/.armature/dirty.incomplete"
mkdir -p "$C/bad${ESC}name"; echo '{}' > "$C/bad${ESC}name/capability.json"
clean_out() { OUT="$(timeout 20 bash "$CCAP" "$@" 2>&1)"; CODE=$?; [ "$CODE" != 124 ] && no_ctrl <<<"$OUT"; }
for c in list validate doctor; do
  check "$c prints no control characters from a project or a capability" clean_out $c $([ $c = validate ] || echo --project "$CQ")
done
check "setup prints no control characters from a description or a check command" clean_out setup --project "$CQ" --add chk --add dirty --yes
check "status prints none either" clean_out status dirty --project "$CQ"
check "a refusal that names a project path prints none" eval 'mkdir -p "$W/e${ESC}x" && ln -s "$W" "$W/e${ESC}x/.armature" && clean_out install chk --project "$W/e${ESC}x" && [ $CODE = 2 ]'
: > "$CQ/.armature/dirty.incomplete"; OUT="$(bash "$CCAP" doctor --project "$CQ" 2>&1)"
check "doctor suggests install only for a marker that names a capability" eval '[ "$(grep -o "run cap.sh install [^ ]*" <<<"$OUT")" = "run cap.sh install dirty" ] && grep -qF "ghost: the last install did not complete" <<<"$OUT" && grep -qF "rm -rf y: the last install did not complete" <<<"$OUT"'
REC="$CQ/.armature/capabilities.local.json"
for odd in link folder fifo; do
  rm -rf "$REC"
  case "$odd" in link) mkfifo "$W/pipe.$odd"; ln -s "$W/pipe.$odd" "$REC" ;; folder) mkdir "$REC" ;; fifo) mkfifo "$REC" ;; esac
  for c in 'status dirty' 'uninstall dirty' doctor list; do
    check "$c finishes with a $odd in place of the record" eval '[ "$(rc timeout 20 bash "$CCAP" $c --project "$CQ")" != 124 ]'
  done
done
C="$MAIN"

if permissions_bind "$W"; then
  Z="$W/locked-project"; : >> "$W/demo.calls"; chmod 666 "$W/demo.calls"
  bound() { hand_over "$Z"; chmod "$2" "$1"; OUT="$(${UNPRIV[@]+"${UNPRIV[@]}"} bash "$CAP" "${@:3}" --project "$Z" 2>&1)"; CODE=$?; chmod u=rwX,go=rX "$1"; take_back "$Z"; }
  refused_clean() { [ $CODE = 2 ] && [ "$(tree_of "$Z")" = "$before" ] && [ "$(cat "$W/demo.calls")" = "$calls" ] && grep -qF "cap: nothing changed: give yourself $1" <<<"$OUT" && ! grep -qF "Permission denied" <<<"$OUT"; }
  fresh_z() { rm -rf "$Z"; mkdir -p "$Z"; good_install "$Z"; failed_install "$Z"; before="$(tree_of "$Z")"; calls="$(cat "$W/demo.calls")"; }
  for mode in 000 300 400 500 600; do
    for c in "install demo" "uninstall demo" "setup --add demo --yes"; do
      fresh_z; bound "$Z/.armature" "$mode" $c
      check "cap.sh ${c%% *} with .armature at mode $mode stops cleanly before anything runs" refused_clean "read, write and search permission on $Z/.armature"
    done
    fresh_z; bound "$Z/.armature" "$mode" doctor
    case "$mode" in
      500) check "doctor still sees the unfinished install with .armature at mode $mode" grep -qF "$LEFT" <<<"$OUT" ;;
      *) check "doctor warns that it cannot rule out an unfinished install with .armature at mode $mode" eval 'grep -qF "WARN an unfinished install cannot be ruled out: give yourself read and search permission on $Z/.armature" <<<"$OUT" && ! grep -qF " 0 warnings" <<<"$OUT"' ;;
    esac
  done
  fresh_z; before="$(tree_of "$Z")"; bound "$Z/.armature/demo.incomplete" 400 install demo
  check "cap.sh install stops cleanly when the marker cannot be written" refused_clean "write permission on $Z/.armature/demo.incomplete"
  two_records() { rm -rf "$Z"; mkdir -p "$Z"; good_install "$Z"; bash "$CAP" install shared --project "$Z" >/dev/null 2>&1; before="$(tree_of "$Z")"; calls="$(cat "$W/demo.calls")"; }
  for c in install uninstall; do
    two_records; bound "$Z/.armature/capabilities.json" 000 $c demo
    check "cap.sh $c goes on when only the other scope's record cannot be read" eval '[ $CODE = 0 ]'
    two_records; bound "$Z/.armature/capabilities.local.json" 000 $c demo
    check "cap.sh $c stops when its own record cannot be read" refused_clean "read permission on $Z/.armature/capabilities.local.json"
  done
  for f in capabilities.json capabilities.local.json; do
    two_records; bound "$Z/.armature/$f" 000 setup --add demo --yes
    check "cap.sh setup stops when $f cannot be read" refused_clean "read permission on $Z/.armature/$f"
  done
  rm -rf "$Z"; mkdir -p "$Z"; before="$(tree_of "$Z")"; calls="$(cat "$W/demo.calls")"; bound "$Z" 500 install demo
  check "cap.sh install stops cleanly when .armature cannot be made" refused_clean "write permission on $Z"
else
  echo "skip the permission cases: no user here whom file permissions bind"
fi

declared=$(jq -r '.provides.reviewer_tools[]' "$ROOT"/capabilities/*/capability.json)
agent_mcp_tools() { agent_tools "$1" | grep '^mcp__'; }
all_agent_tools_declared() { local a t; for a in "$ROOT"/template/.claude/agents/*.md; do for t in $(agent_mcp_tools "$a"); do grep -qxF -- "$t" <<<"$declared" || return 1; done; done; }
check "the factory's own manifests declare every MCP tool the template agents list" all_agent_tools_declared
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
