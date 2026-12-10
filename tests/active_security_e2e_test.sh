#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }

missing=""
for t in srt jq python3 curl schemathesis nuclei; do command -v "$t" >/dev/null 2>&1 || missing="$missing $t"; done
if [ "$(uname -s)" = Linux ]; then
  for t in bwrap socat rg; do command -v "$t" >/dev/null 2>&1 || missing="$missing $t"; done
fi
if [ -n "$missing" ]; then
  if [ "${ARMATURE_E2E_REQUIRED:-0}" = 1 ]; then echo "FAIL missing:$missing"; exit 1; fi
  echo "skip: missing$missing"; exit 0
fi

W=$(mktemp -d)
cleanup() { [ -n "${other_pid:-}" ] && kill "$other_pid" 2>/dev/null; rm -rf "$W"; }
trap cleanup EXIT
FIX="$ROOT/tests/fixtures/active-security"
P="$W/app"; mkdir -p "$P"
bash "$ROOT/capabilities/active-security/install.sh" install --project "$P" >/dev/null
cp "$FIX/app.py" "$P/app.py"
port=$((20000 + RANDOM % 20000)); other=$((port + 1))
cat > "$P/docs/plan/scope.toml" <<EOF
authorised_by = "End-to-end test"
authorised_on = "$(date +%d/%m/%Y)"
expires_on = "$(date +%d/%m/%Y)"
production_hosts = ["example.com"]

[limits]
requests_per_second = 20
max_minutes = 1

[[targets]]
name = "local"
url = "http://127.0.0.1:$port"
openapi = "http://127.0.0.1:$port/openapi.json"

[ci]
start = ["python3", "app.py", "$port"]
ready_url = "http://127.0.0.1:$port/openapi.json"
targets = ["local"]
tools = ["schemathesis", "nuclei"]
EOF

export HOME="$W/home"; mkdir -p "$HOME/.ssh"; echo canary > "$HOME/.ssh/id_canary"
export ARMATURE_NUCLEI_TEMPLATES="$FIX/server-header.yaml"
if ! bash "$P/.github/active-security/sandbox.sh" offline "$P" -- true 2> "$W/probe.err"; then
  echo "FAIL the sandbox cannot run a command at all:"; cat "$W/probe.err"; exit 1
fi
out="$W/out"
(cd "$P" && bash .github/active-security/run.sh --ci --no-template-update --out "$out") > "$W/run.log" 2>&1
code=$?
check "the CI-mode run exits 0 (signals only)" [ "$code" = 0 ]
[ "$code" = 0 ] || { tail -40 "$W/run.log"; tail -20 "$out"/*.log; }
check "both tools ran in the srt sandbox" bash -c "jq -e '.meta.sandbox == \"srt\" and ([.runs[] | select(.status == \"ok\" and .isolation == \"srt\")] | length) == 2' '$out/active-findings.json' >/dev/null"
check "Schemathesis found the server error through the sandbox" bash -c "jq -e 'any(.candidates[]; .tool == \"schemathesis\" and .rule == \"ST101\")' '$out/active-findings.json' >/dev/null"
check "Nuclei matched the test template through the sandbox" bash -c "jq -e 'any(.candidates[]; .tool == \"nuclei\" and .rule == \"demo-server-header\")' '$out/active-findings.json' >/dev/null"
check "the app was stopped after the run" bash -c "! curl -s --noproxy '*' -o /dev/null 'http://127.0.0.1:$port/openapi.json'"

python3 "$FIX/app.py" "$port" >/dev/null 2>&1 &
app_pid=$!
python3 -m http.server "$other" --bind 127.0.0.1 >/dev/null 2>&1 &
other_pid=$!
for _ in $(seq 1 50); do curl -s --noproxy '*' -o /dev/null "http://127.0.0.1:$port/openapi.json" && break; sleep 0.2; done
python3 "$P/.github/active-security/scope.py" check "$P/docs/plan/scope.toml" > "$W/scope.json"
SB="$P/.github/active-security/sandbox.sh"
probe() { bash "$SB" "$@" 2>/dev/null; }
check "net mode reaches the scope's host and port" [ "$(probe net "$W/scope.json" "$P" -- curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/openapi.json")" = 200 ]
check "net mode cannot reach another local port" bash -c "[ \"\$(bash '$SB' net '$W/scope.json' '$P' -- curl -s -o /dev/null -w '%{http_code}' 'http://127.0.0.1:$other/' 2>/dev/null)\" != 200 ]"
check "net mode cannot reach the internet" bash -c "[ \"\$(bash '$SB' net '$W/scope.json' '$P' -- curl -s -m 10 -o /dev/null -w '%{http_code}' https://example.com/ 2>/dev/null)\" != 200 ]"
check "offline mode cannot reach the target" bash -c "[ \"\$(bash '$SB' offline '$P' -- curl -s -o /dev/null -w '%{http_code}' 'http://127.0.0.1:$port/openapi.json' 2>/dev/null)\" != 200 ]"
check "the sandbox cannot read ~/.ssh" bash -c "! bash '$SB' offline '$P' -- cat '$HOME/.ssh/id_canary' 2>/dev/null | grep -q canary"
check "the sandbox cannot write to .github" bash -c "bash '$SB' offline '$P' -- touch '$P/.github/probe' 2>/dev/null; [ ! -e '$P/.github/probe' ]"
check "the sandbox cannot change the scope" bash -c "bash '$SB' offline '$P' -- bash -c 'echo x >> \"$P/docs/plan/scope.toml\"' 2>/dev/null; ! grep -qx x '$P/docs/plan/scope.toml'"
echo 'authorised_by = "x"' > "$W/other-scope.toml"
check "the sandbox cannot change a scope passed with --protect" bash -c "bash '$SB' --protect '$W/other-scope.toml' offline '$P' -- bash -c 'echo x >> \"$W/other-scope.toml\"' 2>/dev/null; ! grep -qx x '$W/other-scope.toml'"
mkdir -p "$W/hidden"; echo canary > "$W/hidden/secret"
check "a path passed with --hide cannot be read" bash -c "! bash '$SB' --hide '$W/hidden' offline '$P' -- cat '$W/hidden/secret' 2>/dev/null | grep -q canary"
check "  ...and the same path can be read without --hide" bash -c "bash '$SB' offline '$P' -- cat '$W/hidden/secret' 2>/dev/null | grep -q canary"
check "tools get a throwaway HOME" bash -c "[ \"\$(bash '$SB' offline '$P' -- bash -c 'echo \$HOME' 2>/dev/null)\" != '$HOME' ]"
check "the sandbox can write to the work folder" bash -c "bash '$SB' offline '$P' -- touch '$P/probe' 2>/dev/null; [ -e '$P/probe' ]"
kill "$app_pid" 2>/dev/null

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
