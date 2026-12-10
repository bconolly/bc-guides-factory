#!/usr/bin/env bash
# Tests for the optional RAG capability's installer. Run: bash tests/rag_install_test.sh
# Uses fake `claude` and `uv` commands, so no Docker, Ollama or Claude Code login is needed.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RAG="$ROOT/capabilities/rag"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }

W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$W/bin" "$W/state"
# Fake claude: records calls; `mcp get` succeeds only after `mcp add` and before `mcp remove`.
cat > "$W/bin/claude" <<STUB
#!/usr/bin/env bash
echo "\$PWD \$*" >> "$W/state/calls"
case "\$1 \$2" in
  "mcp add") touch "$W/state/registered" ;;
  "mcp remove") rm -f "$W/state/registered" ;;
  "mcp get") [ -f "$W/state/registered" ] ;;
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
check "template has no RAG files and names the snippets tools only in the two reviewers" bash -c "! grep -rqiE 'capabilities/rag' '$ROOT/template' --exclude-dir=security-audit && ! (cd '$ROOT/template' && grep -rliE 'mcp__snippets' . --exclude-dir=security-audit | sed 's|^\./||' | grep -vE '^\.claude/agents/(code|security)-reviewer\.md\$' | grep -q .)"

# 2. Status before install.
P2="$W/p2"; mkdir -p "$P2"
status() { bash "$RAG/install.sh" status --project "$P2" 2>&1; }
check "status says not installed" bash -c "$(declare -f status); P2='$P2'; RAG='$RAG'; status | grep -q 'MCP server:  not registered'"
check "status exits non-zero when not installed" bash -c "! bash '$RAG/install.sh' status --project '$P2' >/dev/null 2>&1"

# 3. Install without starting Docker.
bash "$RAG/install.sh" --no-start --project "$P2" --source-repo "$ROOT" >"$W/out" 2>&1
check "install exits 0" test $? -eq 0
check "install writes .env with the source repo" grep -q "^RAG_SOURCE_REPO=$ROOT\$" "$RAG/.env"
check "install registers in local scope for the project" grep -q "^$P2 mcp add snippets -s local" "$W/state/calls"
check "install writes nothing into the project" bash -c "[ -z \"\$(ls -A '$P2')\" ]"
check "status says registered" bash -c "$(declare -f status); P2='$P2'; RAG='$RAG'; PATH='$PATH'; W='$W'; status | grep -q 'MCP server:  registered'"
check "status exits 0 when installed" bash "$RAG/install.sh" status --project "$P2"

# 4. Install twice registers once.
bash "$RAG/install.sh" --no-start --project "$P2" >/dev/null 2>&1
check "second install does not add again" test "$(grep -c 'mcp add' "$W/state/calls")" -eq 1

# 5. Uninstall --wipe removes the registration and .env.
bash "$RAG/install.sh" uninstall --project "$P2" --wipe >/dev/null 2>&1
check "uninstall removes the MCP server" grep -q "^$P2 mcp remove snippets -s local" "$W/state/calls"
check "uninstall --wipe removes .env" test ! -f "$RAG/.env"
check "status exits non-zero after uninstall" bash -c "! bash '$RAG/install.sh' status --project '$P2' >/dev/null 2>&1"
check "uninstall twice is harmless" bash "$RAG/install.sh" uninstall --project "$P2"

# 6. Refuses to run inside the capability folder, and rejects bad options.
check "refuses --project inside the capability folder" bash -c "! bash '$RAG/install.sh' status --project '$RAG' >/dev/null 2>&1"
check "rejects unknown option" bash -c "! bash '$RAG/install.sh' --nope >/dev/null 2>&1"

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

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
