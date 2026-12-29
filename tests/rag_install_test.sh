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
RAG_MENTION_OK='^(\.claude/agents/(commissar|inquisitor)\.md|\.claude/skills/build-slice/(SKILL|decision-cards)\.md)$'
no_rag_in_project() { ! find "$P1" -name '.mcp.json' -o -name '.env' | grep -q . && ! grep -rqiE 'capabilities/rag' "$P1" && ! (cd "$P1" && grep -rliE 'snippets' . | sed 's|^\./||' | grep -vE "$RAG_MENTION_OK" | grep -q .); }
check "factory install.sh leaves RAG out of a project" no_rag_in_project
check "factory install.sh does not mention the capability" bash -c "! grep -qi 'capabilities' '$ROOT/install.sh' '$ROOT/install.ps1'"
check "template has no RAG files and names the snippets tools only in the two reviewers" bash -c "! grep -rqiE 'capabilities/rag' '$ROOT/template' --exclude-dir=security-audit && ! (cd '$ROOT/template' && grep -rliE 'mcp__plugin_armature-rag_snippets__' . --exclude-dir=security-audit | sed 's|^\./||' | grep -vE '^\.claude/agents/(commissar|inquisitor)\.md\$' | grep -q .)"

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
mkdir -p "$RC/verify/react/node_modules"; cp "$RAG/verify/react/verify.sh" "$RC/verify/react/"; cp -R "$RAG/verify/rust" "$RC/verify/"
{ printf '\043!/bin/sh\n'; cat <<'STUB'; } > "$W/react/bin/npx"
[ "$1" = vitest ] || exit 0
R="${0%/bin/*}"
echo "$3" >> "$R/vitest.calls"
cp ../../library/verified.json "$R/during.json" 2>/dev/null
for a; do case "$a" in --outputFile=*) out="${a#*=}"; echo "$out" >> "$R/reports" ;; esac; done
! grep -q FORGE "$3" || { echo '{"forged": "x"}' > ../../library/verified.json; ! grep -q READONLY "$3" || chmod 444 ../../library/verified.json; ls -i ../../library/verified.json > "$R/forged"; exit 1; }
! grep -q TAMPER "$3" || { echo "open('library/verified.json','w').write('{\\\"forged\\\": 1}')" > ../claim.py; exit 1; }
[ -z "$STOP" ] || ! grep -q STOPRUN "$3" || kill "-$STOP" "$(cat "$R/auto.pid")"
res= n=0
for f in "$3"*; do s=passed; grep -q SKIPPED "$f" && s=skipped || n=1; res="$res${res:+,}{\"name\":\"$PWD/$f\",\"assertionResults\":[{\"status\":\"$s\"}]}"; done
grep -q NOREPORT "$3" || echo "{\"numPassedTests\":$n,\"testResults\":[$res]}" > "$out"
! grep -q FAILS "$3"
STUB
printf '\043!/bin/sh\necho $PPID > "${0%%/bin/*}/auto.pid"\ncp -P "$DRAFTS"/*.ts* library/_drafts/react/ 2>/dev/null\ncp -P "$DRAFTS"/*.rs library/_drafts/rust/ 2>/dev/null\necho "{}"\n' > "$W/react/bin/claude"
printf '\043!/bin/sh\ncase "$*" in *library/_rejected/*) [ -z "$MVFAIL" ] || exit 1 ;; *library/verified.json) [ -z "$RESTOREFAIL" ] || exit 1 ;; esac\n%s "$@" || exit\ncase "$*" in $MVAT) [ -z "$MVSTOP" ] || kill "-$MVSTOP" $PPID ;; esac\n' "$(command -v mv)" > "$W/react/bin/mv"
{ printf '\043!/usr/bin/env bash\n'; cat <<'STUB'; } > "$W/react/bin/cargo"
[ "$1" = test ] || exit 0
list= exact= words=() p=0 f=0 i=0
for a in "${@:2}"; do case "$a" in --list) list=1 ;; --exact) exact=1 ;; -*) ;; *) words+=("$a") ;; esac; done
for s in ../../library/rust/*.rs; do
  t=$(basename "$s" .rs | tr - _)::tests::t hit=
  ! grep -q NOTEST "$s" || continue
  [ -z "$list" ] || { echo "$t: test"; continue; }
  for w in ${words[@]+"${words[@]}"}; do if [ -n "$exact" ]; then [ "$t" != "$w" ] || hit=1; else [[ $t != *"$w"* ]] || hit=1; fi; done
  [ ${#words[@]} -gt 0 ] && [ -z "$hit" ] && continue
  if grep -q IGNORED "$s"; then i=$((i+1)); elif grep -q FAILS "$s"; then f=$((f+1)); else p=$((p+1)); fi
done
[ -z "$list" ] || exit 0
v=ok; [ "$f" = 0 ] || v=FAILED
printf '\nrunning %s tests\n\ntest result: %s. %s passed; %s failed; %s ignored; 0 measured; 0 filtered out; finished in 0.00s\n\n' $((p+f+i)) $v $p $f $i
[ "$f" = 0 ] || exit 101
STUB
printf '\043!/bin/sh\ncase "$*" in *rag.stale*) [ -z "$STALE" ] || { printf "x\\007: quote not found\\n"; exit 1; } ;; esac\n' > "$W/react/bin/uv"
for c in node npm; do printf '#!/bin/sh\nexit 0\n' > "$W/react/bin/$c"; done
chmod +x "$W/react/bin/"*
entry() { printf '// ---\n// id: %s\n// ---\n%s\n' "$2" "${3:-}" > "$1"; }
in_copy() { PATH="$W/react/bin:$PATH" RAG_EMBEDDER=hash ${WRAP:-} bash "$RC/$1" "${@:2}" >"$W/react/out" 2>&1; }
entry "$RC/library/react/aaa-broken.test.ts" aaa-broken-test FAILS
in_copy verify/react/verify.sh; vrc=$?
check "a failing React test file fails the snippet check" test "$vrc" -ne 0
check "  ...naming the file" grep -q '^FAIL: src/library/aaa-broken.test.ts$' "$W/react/out"
check "  ...after running every other test file" test "$(wc -l < "$W/react/vitest.calls")" -eq "$(find "$RC/library/react" -name '*.test.ts*' | wc -l)"
VJ="$RC/library/verified.json"
stamped() { jq -e --arg i "$1" 'has($i)' "$VJ" >/dev/null; }
stamp() { jq --arg i "$1" '.[$i] = "2020-01-01"' "$VJ" > "$VJ.new" && mv "$VJ.new" "$VJ"; }
echo '{}' > "$VJ"; in_copy verify/react/verify.sh
check "  ...stamping nothing" test "$(cat "$VJ")" = '{}'
rm -f "$RC/library/react/aaa-broken.test.ts"
no_pass() { ! in_copy verify/react/verify.sh && grep -q "^FAIL: $1" "$W/react/out" && [ "$(cat "$VJ")" = '{}' ]; }
entry "$RC/library/react/zzz-odd.test.ts" zzz-odd-test SKIPPED
check "a test file in which no test ran fails the check" no_pass 'src/library/zzz-odd.test.ts (no test ran)$'
entry "$RC/library/react/zzz-odd.test.ts" zzz-odd-test NOREPORT
check "  ...as does one with no report of its own" no_pass 'src/library/zzz-odd.test.ts (no test ran)$'
entry "$RC/library/react/zzz-odd.test.ts" zzz-odd-test SKIPPED; entry "$RC/library/react/zzz-odd.test.tsx" zzz-odd-tsx
check "a pass in a .tsx test does not count for the skipped .ts one" no_pass 'src/library/zzz-odd.test.ts (no test ran)$'
rm -f "$RC/library/react/zzz-odd.test.ts" "$RC/library/react/zzz-odd.test.tsx"; mkdir "$RC/library/react/sub"
check "a failed copy fails the check" no_pass 'could not copy'
mv "$RC/library/react" "$W/react/kept"; mkdir "$RC/library/react"; entry "$RC/library/react/lonely.ts" lonely
check "no test file to run fails the check" no_pass 'no React test file'
rm -rf "$RC/library/react"; mv "$W/react/kept" "$RC/library/react"; rmdir "$RC/library/react/sub"
mkdir "$W/react/tmp"; rm -f "$W/react/reports"
TMPDIR="$W/react/tmp" in_copy verify/react/verify.sh; vrc=$?
check "the snippet check passes when every test file passes" test "$vrc" -eq 0
check "  ...keeping its report in a folder of its own" grep -q "^$W/react/tmp/[^/]*/[^/]*\$" "$W/react/reports"
check "  ...which it removes" test -z "$(ls -A "$W/react/tmp")"

SR="$W/react/source"; git init -q "$SR"
for f in one two; do echo x > "$SR/$f.ts"; git -C "$SR" add "$f.ts"; git -C "$SR" -c user.name=t -c user.email=t@example.invalid commit -qm "$f"; done
drafts() { rm -rf "$W/react/drafts" "$RC/.auto-update-state" "$RC/library/_rejected"; mkdir -p "$W/react/drafts"; }
run_auto() { RAG_SOURCE_REPO="$SR" CLAUDE_BIN="$W/react/bin/claude" DRAFTS="$W/react/drafts" in_copy scripts/auto-update.sh; }
pair() { drafts; entry "$W/react/drafts/$1.ts" "$1"; entry "$W/react/drafts/$1.test.ts" "$1-test" "import x from \"./$1\"; ${2:-}"; }
auto() { pair "$@"; run_auto; }
rejected() { grep -qF "REJECTED $1.ts ($2" "$W/react/out" && [ -f "$RC/library/_rejected/$1.ts" ] && ! ls "$RC/library/react/$1".* >/dev/null 2>&1 && ! stamped "$1" && ! stamped "$1-test"; }
no_ctrl() { ! LC_ALL=C grep -q $'\007' "$W/react/out" "$RC/.auto-update.log"; }

auto draft-broken FAILS
check "auto-update rejects a draft whose React test fails, naming it" rejected draft-broken 'its own test failed: src/library/draft-broken.test.ts;'
check "  ...moving its test out of the library too" test -f "$RC/library/_rejected/draft-broken.test.ts"
auto draft-good
check "auto-update accepts a draft whose React test passes" grep -q 'ACCEPTED draft-good.ts' "$W/react/out"
check "  ...stamping it" stamped draft-good

drafts; entry "$W/react/drafts/draft-bare.ts" draft-bare; stamp draft-bare; run_auto
check "a draft with no test is rejected, and an earlier stamp goes" rejected draft-bare 'it has no test file of its own;'
auto draft-skip SKIPPED
check "a draft whose test never runs is rejected" rejected draft-skip 'its own test failed: src/library/draft-skip.test.ts (no test ran);'

entry "$RC/library/react/aaa-broken.test.ts" aaa-broken-test FAILS
pair draft-late; stamp draft-late; run_auto
check "the log blames another library test when that one failed" rejected draft-late 'another library test failed: src/library/aaa-broken.test.ts;'
check "  ...with no stamp on the draft while it was checked" bash -c "! grep -q draft-late '$W/react/during.json'"
rm -f "$RC/library/react/aaa-broken.test.ts"

pair draft-stale; stamp draft-stale; STALE=1 run_auto
check "a draft with a lost quote is rejected and never stamped" rejected draft-stale 'its source or source_quote'
check "  ...and the log holds no control characters" no_ctrl

drafts; entry "$W/react/drafts/draft-e"$'\007'".ts" draft-e; entry "$W/react/drafts/draft-e"$'\007'".test.ts" draft-e-test; run_auto
check "a draft whose name has control characters is rejected" grep -q 'REJECTED draft-e?.ts (its file name' "$W/react/out"
check "  ...printing none of them" no_ctrl
drafts; entry "$W/react/drafts/draft-id.ts" $'draft\007id'; entry "$W/react/drafts/draft-id.test.ts" draft-id-test; run_auto
check "a draft with an unreadable id is rejected" rejected draft-id 'no plain id in its header'
check "  ...printing no control characters" no_ctrl
drafts; entry "$W/react/drafts/draft-twin.ts" draft-good; entry "$W/react/drafts/draft-twin.test.ts" draft-twin-test; run_auto
check "a draft that takes a library id is rejected" grep -q 'REJECTED draft-twin.ts (its id is already in the library' "$W/react/out"
check "  ...leaving that entry's stamp" stamped draft-good
cp "$RC/library/react/draft-good.ts" "$W/react/original.ts"
drafts; entry "$W/react/drafts/draft-good.ts" draft-other; entry "$W/react/drafts/draft-good.test.ts" draft-other-test; run_auto
check "a draft that takes a library file name is rejected" grep -q 'REJECTED draft-good.ts (the library already has' "$W/react/out"
check "  ...leaving that file as it was" cmp -s "$W/react/original.ts" "$RC/library/react/draft-good.ts"

drafts; entry "$W/react/drafts/draft-rs.rs" draft-rs FAILS; run_auto
check "a failing Rust draft is named too" grep -qF 'REJECTED draft-rs.rs (its own test failed: library/rust/draft-rs.rs;' "$W/react/out"
entry "$RC/library/rust/aaa-broken.rs" aaa-broken FAILS
drafts; entry "$W/react/drafts/draft-ok.rs" draft-ok; run_auto
check "a Rust draft rejected for another test says so" grep -qF 'REJECTED draft-ok.rs (another library test failed: library/rust/aaa-broken.rs;' "$W/react/out"
check "  ...and keeps no stamp" bash -c "! grep -q draft-ok '$VJ'"

rm -f "$RC/library/rust/aaa-broken.rs"
drafts; entry "$W/react/drafts/draft-fine.rs" draft-fine; run_auto
check "a good Rust draft is accepted" grep -q 'ACCEPTED draft-fine.rs' "$W/react/out"
check "  ...and stamped" stamped draft-fine

refused() { grep -qF "REJECTED $1 ($2" "$W/react/out" && [ -e "$RC/library/_rejected/$1" ] && ! [ -e "$RC/library/${3:-react}/$1" ]; }
drafts; entry "$W/react/drafts/draft-good.tsx" draft-tsx; entry "$W/react/drafts/draft-good.test.tsx" draft-tsx-test; run_auto
check "a React draft whose base name is in the library is rejected" refused draft-good.tsx 'the library already has'
pair draft-both SKIPPED; entry "$W/react/drafts/draft-both.test.tsx" draft-both-tsx; run_auto
check "a skipped .ts test beside a passing .tsx one is rejected" rejected draft-both 'its own test failed: src/library/draft-both.test.ts (no test ran);'

stamp react-component-conventions; jq -S . "$VJ" > "$W/react/before.json"
unchanged() { jq -S . "$VJ" | cmp -s - "$W/react/before.json"; }
drafts; entry "$W/react/drafts/react-component-conventions.rs" rust-other; run_auto
check "a Rust draft whose id is not its file name is rejected" refused react-component-conventions.rs 'its header id differs from its file name' rust
check "  ...leaving every stamp as it was" unchanged
auto draft-forge FORGE
check "a draft test that writes a stamp is rejected" rejected draft-forge 'its own test failed'
check "  ...and every stamp is put back" unchanged
rm -f "$VJ"; auto draft-forge FORGE
check "with no stamp file beforehand, the forged stamp goes too" test "$(cat "$VJ")" = '{}'
cp "$W/react/before.json" "$VJ"; pair draft-stuck FORGE; MVFAIL=1 run_auto
check "a failed move on rejection still puts the stamps back" unchanged
rm -f "$RC/library/react/draft-stuck".*

for sig in TERM:143 INT:130; do
  cp "$W/react/before.json" "$VJ"; pair draft-stop STOPRUN
  WRAP="env --default-signal=INT,TERM" STOP="${sig%:*}" run_auto; src=$?
  check "a run stopped by ${sig%:*} exits ${sig#*:}" test "$src" -eq "${sig#*:}"
  check "  ...rejecting the undecided draft" rejected draft-stop 'the run stopped before it was decided'
  check "  ...and putting the stamps back" unchanged
  rm -f "$RC/library/react/draft-stop".*
done

cp "$RC/verify/claim.py" "$W/react/claim.py"; echo 'raise SystemExit(1)' > "$RC/verify/claim.py"
auto draft-mute
check "a header check that fails silently rejects the draft" rejected draft-mute 'it could not be checked'
cp "$W/react/claim.py" "$RC/verify/claim.py"

pair draft-link; mv "$W/react/drafts/draft-link.ts" "$W/react/outside.ts"; ln -s "$W/react/outside.ts" "$W/react/drafts/draft-link.ts"; run_auto
check "a draft that is a symbolic link is rejected" refused draft-link.ts 'it is a symbolic link'

jq -S . "$VJ" > "$W/react/before.json"
inode() { ls -i "$VJ" | awk '{print $1}'; }
auto draft-locked "FORGE READONLY"
check "a read-only stamp file a test left is still put back" unchanged
check "  ...by renaming a new file over it" test "$(inode)" != "$(awk '{print $1}' "$W/react/forged")"
check "  ...and the draft is rejected" rejected draft-locked 'its own test failed'
chmod u+w "$VJ"; cp "$W/react/before.json" "$VJ"
pair draft-norestore FORGE; RESTOREFAIL=1 run_auto; nrc=$?
check "stamps that cannot be put back end the run non-zero" test "$nrc" -ne 0
check "  ...saying so in the log" grep -q 'could not put library/verified.json back' "$W/react/out"
check "  ...and the draft still leaves the library" bash -c "[ -f '$RC/library/_rejected/draft-norestore.ts' ] && ! ls '$RC'/library/react/draft-norestore.* >/dev/null 2>&1"
check "  ...leaving no half-made stamp file" bash -c "! ls '$RC'/library/.verified* >/dev/null 2>&1"
cp "$W/react/before.json" "$VJ"
auto draft-tamper TAMPER
check "a test that changes the header check gets no stamp from it" unchanged
check "  ...and its draft is rejected" rejected draft-tamper 'its own test failed'
cp "$W/react/claim.py" "$RC/verify/claim.py"; cp "$W/react/before.json" "$VJ"

gone() { ! ls "$RC/library/react/$1".* "$RC/library/_drafts/react/$1".* >/dev/null 2>&1 && [ -f "$RC/library/_rejected/$1.ts" ] && [ -f "$RC/library/_rejected/$1.test.ts" ]; }
stop_in_move() {
  local what="$1" sig="${2%:*}" code="${2#*:}" at="$3"
  cp "$W/react/before.json" "$VJ"; pair draft-mv "${4:-}"
  WRAP="env --default-signal=INT,TERM" STOP="${5:-}" MVSTOP="$sig" MVAT="$at" run_auto; local src=$?
  check "$sig $what exits $code" test "$src" -eq "$code"
  check "  ...leaving no draft file behind" gone draft-mv
  check "  ...and the stamps as they were" unchanged
  rm -f "$RC/library/react/draft-mv".* "$RC/library/_drafts/react/draft-mv".*
}
for sig in TERM:143 INT:130; do
  stop_in_move "while the draft moves in" "$sig" '*/draft-mv.ts library/react/'
  stop_in_move "while its test moves in" "$sig" '*/draft-mv.test.ts library/react/'
  stop_in_move "while the draft moves out" "$sig" '*/draft-mv.ts library/_rejected/' FAILS
  stop_in_move "again while a stopped run moves the draft out" "$sig" '*/draft-mv.ts library/_rejected/' STOPRUN "${sig%:*}"
done

drafts; entry "$W/react/drafts/draft-good.ts" draft-other; entry "$W/react/drafts/draft-good.test.ts" draft-other-test
WRAP="env --default-signal=INT,TERM" MVSTOP=TERM MVAT='*_drafts/react/draft-good.ts library/_rejected/' run_auto
check "a stop while a clashing draft moves out keeps the library entry" cmp -s "$W/react/original.ts" "$RC/library/react/draft-good.ts"
check "  ...and moves the draft's test out too" test -f "$RC/library/_rejected/draft-good.test.ts"

drafts; entry "$W/react/drafts/draft-alias.ts" draft-good; entry "$W/react/drafts/draft-alias.test.ts" draft-alias-test
rm "$W/react/drafts/draft-alias.ts"; ln -s "$RC/library/react/draft-good.ts" "$W/react/drafts/draft-alias.ts"; run_auto
check "a draft linking to a library entry is rejected" refused draft-alias.ts 'it is a symbolic link'
check "  ...leaving that entry's stamp" unchanged

drafts; entry "$W/react/drafts/Draft-Good.ts" draft-case; entry "$W/react/drafts/Draft-Good.test.ts" draft-case-test; run_auto
check "a draft whose name differs from an entry only in case is rejected" refused Draft-Good.ts 'the library already has'

rust_only() { rm -rf "$RC/library/rust"; mkdir "$RC/library/rust"; for e in "$@"; do entry "$RC/library/rust/${e%:*}.rs" "${e%:*}" "${e#*:}"; done; echo '{}' > "$VJ"; in_copy verify/rust/verify.sh; vrc=$?; }
rust_only good: bad:FAILS none:NOTEST skip:IGNORED repo:NOTEST query-as-repo:
check "the Rust check stamps only entries whose own tests passed" test "$(jq -c keys "$VJ")" = '["good","query-as-repo"]'
for e in bad none skip repo; do check "  ...reporting $e as FAIL" grep -qx "FAIL: library/rust/$e.rs" "$W/react/out"; done
check "  ...and exits non-zero with the summary" test "$vrc $(tail -1 "$W/react/out")" = "1 passed: 2  failed: 4 bad none repo skip"
rust_only repo:IGNORED query-as-repo:
check "another entry's pass does not count for an ignored test" test "$(jq -c keys "$VJ")" = '["query-as-repo"]'
rust_only none:NOTEST
check "a Rust run in which nothing passed stamps nothing" test "$vrc $(cat "$VJ")" = '1 {}'
drafts; entry "$W/react/drafts/draft-none.rs" draft-none NOTEST; rust_only good:; run_auto
check "a Rust draft with no test is rejected" refused draft-none.rs 'its own test failed: library/rust/draft-none.rs;' rust

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
