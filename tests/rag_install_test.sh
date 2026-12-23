#!/usr/bin/env bash
# Tests for the optional RAG capability's installer. Run: bash tests/rag_install_test.sh
# Uses fake `claude` and `uv` commands, so no Docker, Ollama or Claude Code login is needed.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RAG="$ROOT/capabilities/rag"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1

W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$W/bin" "$W/state"
# Fake claude: records calls; the plugin's server is found only after `plugin install` and before `plugin uninstall`.
cat > "$W/bin/claude" <<STUB
#!/usr/bin/env bash
echo "\$PWD \$*" >> "$W/state/calls"
case "\$1 \$2" in
  "plugin install") touch "$W/state/registered" ;;
  "plugin uninstall") rm -f "$W/state/registered" ;;
  "mcp remove") rm -f "$W/state/old" ;;
  "mcp get") case "\$3" in plugin:armature-rag:snippets) [ -f "$W/state/registered" ] ;; snippets) [ -f "$W/state/old" ] ;; *) exit 1 ;; esac ;;
esac
STUB
printf '#!/usr/bin/env bash\nexit 1\n' > "$W/bin/uv"   # db_up finds no database
chmod +x "$W/bin/claude" "$W/bin/uv"
export PATH="$W/bin:$PATH"
BAK=""; [ ! -f "$RAG/.env" ] || { BAK="$W/env.bak"; cp "$RAG/.env" "$BAK"; }
cleanup() { rm -f "$RAG/.env"; [ -z "$BAK" ] || cp "$BAK" "$RAG/.env"; rm -rf "$W"; }
trap cleanup EXIT

# 1. The factory installer knows nothing about the capability.
P1="$W/p1"; mkdir -p "$P1"
bash "$ROOT/install.sh" --no-commit "$P1" </dev/null >/dev/null 2>&1
# The capability is not installed by the factory: no MCP config, no .env, no capability path. The only mentions of the snippets tools
# are the reviewers' allow-list and the build-slice card text, which do nothing unless the owner installed the capability.
RAG_MENTION_OK='^(\.claude/agents/(code|security)-reviewer\.md|\.claude/skills/build-slice/(SKILL|decision-cards)\.md)$'
no_rag_in_project() { ! find "$P1" -name '.mcp.json' -o -name '.env' | grep -q . && ! grep -rqiE 'capabilities/rag' "$P1" && ! (cd "$P1" && grep -rliE 'snippets' . | sed 's|^\./||' | grep -vE "$RAG_MENTION_OK" | grep -q .); }
check "factory install.sh leaves RAG out of a project" no_rag_in_project
check "factory install.sh does not mention the capability" bash -c "! grep -qi 'capabilities' '$ROOT/install.sh' '$ROOT/install.ps1'"
check "template has no RAG files and names the snippets tools only in the two reviewers" bash -c "! grep -rqiE 'capabilities/rag' '$ROOT/template' --exclude-dir=security-audit && ! (cd '$ROOT/template' && grep -rliE 'mcp__plugin_armature-rag_snippets__' . --exclude-dir=security-audit | sed 's|^\./||' | grep -vE '^\.claude/agents/(code|security)-reviewer\.md\$' | grep -q .)"

# 2. Status before install.
P2="$W/p2"; mkdir -p "$P2"
status() { bash "$RAG/install.sh" status --project "$P2" 2>&1; }
check "status says not installed" bash -c "$(declare -f status); P2='$P2'; RAG='$RAG'; status | grep -q 'MCP server:  not registered'"
check "status exits non-zero when not installed" bash -c "! bash '$RAG/install.sh' status --project '$P2' >/dev/null 2>&1"

# 3. Install without starting Docker.
bash "$RAG/install.sh" --no-start --project "$P2" --source-repo "$ROOT" >"$W/out" 2>&1
check "install exits 0" test $? -eq 0
check "install writes .env with the source repo" grep -q "^RAG_SOURCE_REPO=$ROOT\$" "$RAG/.env"
check "install enables the armature-rag plugin in local scope for the project" grep -qx "$P2 plugin install armature-rag@armature --scope local" "$W/state/calls"
check "  ...after adding the factory's plugins marketplace" grep -qx "$P2 plugin marketplace add $ROOT/plugins" "$W/state/calls"
check "install writes nothing into the project" bash -c "[ -z \"\$(ls -A '$P2')\" ]"
check "status says registered" bash -c "$(declare -f status); P2='$P2'; RAG='$RAG'; PATH='$PATH'; W='$W'; status | grep -q 'MCP server:  registered'"
check "status exits 0 when installed" bash "$RAG/install.sh" status --project "$P2"

# 4. Install twice registers once.
bash "$RAG/install.sh" --no-start --project "$P2" >/dev/null 2>&1
check "second install does not add again" test "$(grep -c 'plugin install' "$W/state/calls")" -eq 1

# 5. Uninstall --wipe removes the registration and .env.
bash "$RAG/install.sh" uninstall --project "$P2" --wipe >/dev/null 2>&1
check "uninstall removes the plugin from the project" grep -qx "$P2 plugin uninstall armature-rag@armature --scope local" "$W/state/calls"
check "uninstall --wipe removes .env" test ! -f "$RAG/.env"
check "status exits non-zero after uninstall" bash -c "! bash '$RAG/install.sh' status --project '$P2' >/dev/null 2>&1"
check "uninstall twice is harmless" bash "$RAG/install.sh" uninstall --project "$P2"

P3="$W/p3"; mkdir -p "$P3"; touch "$W/state/old"
bash "$RAG/install.sh" --no-start --project "$P3" >/dev/null 2>&1
check "install removes an older direct snippets registration" bash -c "grep -qx '$P3 mcp remove snippets -s local' '$W/state/calls' && [ ! -e '$W/state/old' ]"
bash "$RAG/install.sh" uninstall --project "$P3" >/dev/null 2>&1

PL="$ROOT/plugins/armature-rag"
check "the marketplace lists armature-rag from its folder" bash -c "jq -e '.plugins[] | select(.name == \"armature-rag\" and .source == \"./armature-rag\")' '$ROOT/plugins/.claude-plugin/marketplace.json' >/dev/null"
check "the plugin's server runs the launcher inside the plugin" bash -c "jq -e '.mcpServers | keys == [\"snippets\"] and .snippets.command == \"\${CLAUDE_PLUGIN_ROOT}/bin/snippets-mcp\"' '$PL/.mcp.json' >/dev/null"
check "the manifest's server and tool names are the plugin's names" bash -c "s=plugin_\$(jq -r .name '$PL/.claude-plugin/plugin.json')_\$(jq -r '.mcpServers | keys[0]' '$PL/.mcp.json'); jq -e --arg s \"\$s\" '.provides.mcp_servers == [\$s] and .provides.reviewer_tools == [\"mcp__\" + \$s + \"__search_snippets\", \"mcp__\" + \$s + \"__get_snippet\"]' '$RAG/capability.json' >/dev/null"
mkdir -p "$W/serve"; printf '#!/usr/bin/env bash\necho "$PWD $*"\n' > "$W/serve/uv"; chmod +x "$W/serve/uv"
check "the launcher starts this capability's server" bash -c "[ \"\$(env -u ARMATURE_RAG_DIR PATH='$W/serve:$PATH' '$PL/bin/snippets-mcp')\" = '$RAG run --quiet python -m rag.mcp_server' ]"
check "ARMATURE_RAG_DIR pointing nowhere stops it, with nothing on stdout" bash -c "out=\$(ARMATURE_RAG_DIR='$W/none' '$PL/bin/snippets-mcp' 2>'$W/serve/err'); [ \$? = 1 ] && [ -z \"\$out\" ] && grep -q ARMATURE_RAG_DIR '$W/serve/err'"

# 6. Refuses to run inside the capability folder, and rejects bad options.
check "refuses --project inside the capability folder" bash -c "! bash '$RAG/install.sh' status --project '$RAG' >/dev/null 2>&1"
check "rejects unknown option" bash -c "! bash '$RAG/install.sh' --nope >/dev/null 2>&1"

ports_local_only() {
  awk '
    /^[[:space:]]*(#|$)/ { next }
    { match($0, /^[[:space:]]*/); indent = RLENGTH; line = substr($0, indent + 1) }
    inside && line !~ /^-/ && indent <= depth { inside = 0 }
    line ~ /^network_mode:.*host/ { bad = 1 }
    line ~ /ports["\047]?[[:space:]]*:/ {
      if (line !~ /^ports:[[:space:]]*(#.*)?$/) bad = 1
      inside = 1; depth = indent; next
    }
    inside && line ~ /^-/ { if (line ~ /^-[[:space:]]+"127\.0\.0\.1:/) bound++; else bad = 1 }
    END { exit (bad || !bound) }
  ' "$1"
}
check "rag publishes its ports on this computer only" ports_local_only "$RAG/docker-compose.yml"

# 7. Daily schedule (macOS launchd), with fake uname and launchctl.
mkdir -p "$W/mac/bin" "$W/mac/home"
printf '#!/bin/sh\necho Darwin\n' > "$W/mac/bin/uname"
printf '#!/bin/sh\necho "$*" >> "%s/launchctl.calls"\n' "$W/state" > "$W/mac/bin/launchctl"
chmod +x "$W/mac/bin/uname" "$W/mac/bin/launchctl"
sched() { PATH="$W/mac/bin:$PATH" HOME="$W/mac/home" bash "$RAG/scripts/install-schedule.sh" "$@" >/dev/null 2>&1; }
PL="$W/mac/home/Library/LaunchAgents/com.bcguides.rag-auto-update.plist"
check "schedule refuses without RAG_SOURCE_REPO" bash -c "rm -f '$RAG/.env'; ! PATH='$W/mac/bin:$PATH' HOME='$W/mac/home' bash '$RAG/scripts/install-schedule.sh' >/dev/null 2>&1"
printf 'RAG_SOURCE_REPO=%s\n' "$ROOT" > "$RAG/.env"
check "schedule rejects hour 24" bash -c "! PATH='$W/mac/bin:$PATH' HOME='$W/mac/home' bash '$RAG/scripts/install-schedule.sh' 24 >/dev/null 2>&1"
check "schedule installs at the chosen hour" bash -c "$(declare -f sched); W='$W'; RAG='$RAG'; PATH='$PATH'; sched 7 && grep -q '<integer>7</integer>' '$PL' && grep -q 'load $PL' '$W/state/launchctl.calls'"
check "plist is valid XML" python3 -c "import plistlib,sys; plistlib.load(open(sys.argv[1],'rb'))" "$PL"
check "schedule --remove deletes the plist" bash -c "$(declare -f sched); W='$W'; RAG='$RAG'; PATH='$PATH'; sched --remove && [ ! -f '$PL' ]"
rm -f "$RAG/.env"

env_repo() { env -u RAG_SOURCE_REPO bash -c 'set -eu; . "$1"; printf %s "$RAG_SOURCE_REPO"' _ "$RAG/.env"; }
from_w() { (cd "$W/caller/app" && bash "$RAG/install.sh" --no-start --project . --source-repo "$1" >"$W/out" 2>&1); }
mkdir -p "$W/caller/app" "$W/caller/repo/.git"
from_w ../repo
check "a relative --source-repo is resolved from the caller's folder" test "$?" = 0 -a "$(env_repo)" = "$(cd "$W/caller/repo" && pwd)"
check "  ...and so is a relative --project" grep -qF "Installed for $(cd "$W/caller/app" && pwd)." "$W/out"

odd="$(cd "$W" && pwd)/odd dir &#\$(echo ran);x 'q' \"d\" \`y\` \${z}"
mkdir -p "$odd/.git"
rm -f "$RAG/.env"
from_w "$odd"; first=$?
from_w "$odd"
check "a repo path with shell characters installs twice" test "$first$?" = 00
check "  ...leaving one line in .env" test "$(grep -c '^RAG_SOURCE_REPO=' "$RAG/.env")" = 1
check "  ...that sources back to the same path" test "$(env_repo)" = "$odd"
check "  ...keeping the rest of .env" grep -qxF '#MAX_DRAFTS=3' "$RAG/.env"
if docker compose version >/dev/null 2>&1; then
  check "  ...and docker compose still reads .env" docker compose -f "$RAG/docker-compose.yml" config -q
else echo "skip: no docker compose, so its reading of .env is not checked"; fi
from_w ../repo
check "a later install replaces the value" test "$(env_repo)" = "$(cd "$W/caller/repo" && pwd)"
rm -f "$RAG/.env"

RC="$W/ragcopy"; mkdir -p "$RC/verify" "$W/react/bin"
cp -R "$RAG/scripts" "$RAG/library" "$RC/"; cp "$RAG/verify/"*.py "$RC/verify/"
mkdir -p "$RC/verify/react/node_modules"; cp "$RAG/verify/react/verify.sh" "$RC/verify/react/"
printf '\043!/bin/sh\n[ "$1" = vitest ] || exit 0\necho "$3" >> "%s/vitest.calls"\n! grep -q FAILS "$3"\n' "$W/react" > "$W/react/bin/npx"
printf '\043!/bin/sh\ncp "$DRAFTS"/* library/_drafts/react/\necho "{}"\n' > "$W/react/bin/claude"
for c in node npm uv; do printf '#!/bin/sh\nexit 0\n' > "$W/react/bin/$c"; done
chmod +x "$W/react/bin/"*
entry() { printf '// ---\n// id: %s\n// ---\n%s\n' "$2" "${3:-}" > "$1"; }
in_copy() { PATH="$W/react/bin:$PATH" RAG_EMBEDDER=hash bash "$RC/$1" "${@:2}" >"$W/react/out" 2>&1; }
entry "$RC/library/react/aaa-broken.test.ts" aaa-broken-test FAILS
in_copy verify/react/verify.sh; vrc=$?
check "a failing React test file fails the snippet check" test "$vrc" -ne 0
check "  ...naming the file" grep -q '^FAIL: src/library/aaa-broken.test.ts$' "$W/react/out"
check "  ...after running every other test file" test "$(wc -l < "$W/react/vitest.calls")" -eq "$(find "$RC/library/react" -name '*.test.ts*' | wc -l)"
rm -f "$RC/library/react/aaa-broken.test.ts"
check "the snippet check passes when every test file passes" in_copy verify/react/verify.sh

SR="$W/react/source"; git init -q "$SR"
for f in one two; do echo x > "$SR/$f.ts"; git -C "$SR" add "$f.ts"; git -C "$SR" -c user.name=t -c user.email=t@example.invalid commit -qm "$f"; done
auto() {
  rm -rf "$W/react/drafts" "$RC/.auto-update-state"; mkdir -p "$W/react/drafts"
  entry "$W/react/drafts/$1.ts" "$1"; entry "$W/react/drafts/$1.test.ts" "$1-test" "${2:-}"
  RAG_SOURCE_REPO="$SR" CLAUDE_BIN="$W/react/bin/claude" DRAFTS="$W/react/drafts" in_copy scripts/auto-update.sh
}
auto draft-broken FAILS
check "auto-update rejects a draft whose React test fails" grep -q 'REJECTED draft-broken.ts' "$W/react/out"
check "  ...moving it and its test out of the library" bash -c "[ -f '$RC/library/_rejected/draft-broken.ts' ] && [ -f '$RC/library/_rejected/draft-broken.test.ts' ] && ! ls '$RC'/library/react/draft-broken* >/dev/null 2>&1"
auto draft-good
check "auto-update accepts a draft whose React test passes" bash -c "grep -q 'ACCEPTED draft-good.ts' '$W/react/out' && [ -f '$RC/library/react/draft-good.ts' ]"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
