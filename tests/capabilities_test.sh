#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/lib/frontmatter.sh"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
rc() { "$@" >/dev/null 2>&1; echo $?; }
rejects() { ! bash "$CAP" validate >/dev/null 2>&1; }

check "the factory's own manifests are valid" bash "$ROOT/capabilities/cap.sh" validate
check "the rag manifest declares exactly the reviewers' two snippets tools" bash -c "[ \"\$(jq -c '.provides.reviewer_tools' '$ROOT/capabilities/rag/capability.json')\" = '[\"mcp__plugin_armature-rag_snippets__search_snippets\",\"mcp__plugin_armature-rag_snippets__get_snippet\"]' ]"

F="$W/factory"; C="$F/capabilities"; mkdir -p "$C" "$F/scripts/lib"; cp "$ROOT/capabilities/cap.sh" "$C/"; cp "$ROOT/scripts/lib/frontmatter.sh" "$F/scripts/lib/"
CAP="$C/cap.sh"
mkcap() {
  local n="$1" scope="$2" body="$3"; mkdir -p "$C/$n"
  printf '#!/usr/bin/env bash\necho "$@" >> "%s/%s.calls"\n[ -z "${FAIL_%s:-}" ] || exit 7\n' "$W" "$n" "$(echo "$n" | tr a-z- A-Z_)" > "$C/$n/do.sh"
  printf '%s\n' "$body" | jq --arg n "$n" --arg s "$scope" '{schema:1,name:$n,version:"1.0.0",description:"test capability",scope:$s,requires:["bash"],commands:{},provides:{mcp_servers:[],reviewer_tools:[],project_files:[]},docs:"README.md"} * .' > "$C/$n/capability.json"
}
INST='{"commands":{"install":["do.sh","install","{project}"],"status":["do.sh","status","{project}"],"uninstall":["do.sh","uninstall","{project}"]}}'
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
declared=$(jq -r '.provides.reviewer_tools[]' "$ROOT"/capabilities/*/capability.json)
agent_mcp_tools() { agent_tools "$1" | grep '^mcp__'; }
all_agent_tools_declared() { local a t; for a in "$ROOT"/template/.claude/agents/*.md; do for t in $(agent_mcp_tools "$a"); do grep -qxF -- "$t" <<<"$declared" || return 1; done; done; }
check "the factory's own manifests declare every MCP tool the template agents list" all_agent_tools_declared
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
