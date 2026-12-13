#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
rc() { "$@" >/dev/null 2>&1; echo $?; }
CAPDIR="$ROOT/capabilities/active-security"
AS="$CAPDIR/project/.github/active-security"
SBX="$ROOT/capabilities/_lib/sandbox.sh"
export ARMATURE_TODAY=10/12/2026

base() {
  cat <<'EOF'
authorised_by = "Owner"
authorised_on = "01/12/2026"
expires_on = "31/12/2026"
production_hosts = ["example.com"]

[limits]
requests_per_second = 5
max_minutes = 2

[[targets]]
name = "local"
url = "http://127.0.0.1:18090"
openapi = "http://127.0.0.1:18090/openapi.json"
EOF
}
scope_ok() { printf '%s\n' "$1" > "$W/s.toml"; python3 "$AS/scope.py" check "$W/s.toml" >/dev/null 2>&1; }
scope_refused() { printf '%s\n' "$1" > "$W/s.toml"; [ "$(rc python3 "$AS/scope.py" check "$W/s.toml")" = 2 ]; }
swap() { base | sed "s|$1|$2|"; }

check "a valid scope passes" scope_ok "$(base)"
base > "$W/a.toml"
check "the scope JSON gives the sandbox host:port" bash -c "python3 '$AS/scope.py' check '$W/a.toml' | jq -e '.targets[0].allow == \"127.0.0.1:18090\" and .requests_per_second == 5' >/dev/null"
check "the shipped placeholder scope is refused" [ "$(rc python3 "$AS/scope.py" check "$CAPDIR/seed/docs/plan/scope.toml")" = 2 ]
check "the placeholder name is refused even with valid dates" bash -c "sed -e 's/01\/01\/2000\"\$/31\/12\/2026\"/' '$CAPDIR/seed/docs/plan/scope.toml' > '$W/p.toml'; [ \$(python3 '$AS/scope.py' check '$W/p.toml' 2>&1 >/dev/null | grep -c placeholder) = 1 ]"
check "an expired scope is refused" scope_refused "$(swap 'expires_on = "31/12/2026"' 'expires_on = "09/12/2026"')"
check "a scope authorised in the future is refused" scope_refused "$(swap 'authorised_on = "01/12/2026"' 'authorised_on = "11/12/2026"')"
check "a date not written dd/mm/yyyy is refused" scope_refused "$(swap 'expires_on = "31/12/2026"' 'expires_on = "2026-12-31"')"
check "an impossible date is refused" scope_refused "$(swap 'expires_on = "31/12/2026"' 'expires_on = "31/02/2027"')"
check "a public host is refused" scope_refused "$(swap 'http://127.0.0.1:18090"$' 'https://example.org"')"
check "a lookalike loopback name is refused" scope_refused "$(swap 'http://127.0.0.1:18090"$' 'http://127.0.0.1.nip.io"')"
check "any 127/8 address is loopback" scope_ok "$(base | sed -e 's|http://127.0.0.1:18090"$|http://127.1.2.3:9000"|' -e '/^openapi/d')"
check "a Cloudflare preview over https passes" scope_ok "$(base | sed -e 's|http://127.0.0.1:18090"$|https://pr-7.app.pages.dev"|' -e '/^openapi/d')"
check "a Cloudflare preview over http is refused" scope_refused "$(base | sed -e 's|http://127.0.0.1:18090"$|http://pr-7.app.pages.dev"|' -e '/^openapi/d')"
check "a target under a production host is refused" scope_refused "$(base | sed -e 's|"example.com"|"prod.workers.dev"|' -e 's|http://127.0.0.1:18090"$|https://api.prod.workers.dev"|' -e '/^openapi/d')"
check "an unknown key is refused" scope_refused "$(base; echo 'allow_all = true')"
check "a rate above 50 is refused" scope_refused "$(swap 'requests_per_second = 5' 'requests_per_second = 51')"
check "a rate of 0 is refused" scope_refused "$(swap 'requests_per_second = 5' 'requests_per_second = 0')"
check "an empty production_hosts is refused" scope_refused "$(swap 'production_hosts = \["example.com"\]' 'production_hosts = []')"
check "credentials in a target url are refused" scope_refused "$(swap 'http://127.0.0.1:18090"$' 'http://u:p@127.0.0.1:18090"')"
check "an openapi path with .. is refused" scope_refused "$(swap 'openapi = .*' 'openapi = "../spec.json"')"
check "an openapi url on another port is refused" scope_refused "$(swap 'openapi = .*' 'openapi = "http://127.0.0.1:9999/openapi.json"')"
check "a ZAP active scan against a preview is refused" scope_refused "$(base | sed -e 's|http://127.0.0.1:18090"$|https://x.pages.dev"|' -e '/^openapi/d'; printf '[zap]\nactive_scan = true\n')"
check "a ZAP active scan against loopback passes" scope_ok "$(base; printf '[zap]\nactive_scan = true\n')"
CI='[ci]
start = ["python3", "app.py", "18090"]
ready_url = "http://127.0.0.1:18090/openapi.json"
targets = ["local"]'
check "a [ci] table on a loopback target passes" scope_ok "$(base; printf '%s\n' "$CI")"
check "a [ci] table naming an unknown target is refused" scope_refused "$(base; printf '%s\n' "$CI" | sed 's/"local"/"other"/')"
check "a [ci] start written as a shell string is refused" scope_refused "$(base; printf '%s\n' "$CI" | sed 's/^start = .*/start = "python3 app.py"/')"
check "a [ci] table on a preview target is refused" scope_refused "$(base | sed -e 's|http://127.0.0.1:18090"$|https://x.pages.dev"|' -e '/^openapi/d'; printf '%s\n' "$CI")"
check "a missing scope file is refused" [ "$(rc python3 "$AS/scope.py" check "$W/none.toml")" = 2 ]
base > "$W/real.toml"; ln -s "$W/real.toml" "$W/link.toml"
check "a symbolic link scope file is refused" [ "$(rc python3 "$AS/scope.py" check "$W/link.toml")" = 2 ]
check "invalid TOML is refused" scope_refused "this is = = not toml"

mkdir -p "$W/sbx"
check "the sandbox refuses to run when srt is missing" bash -c "[ \$(ARMATURE_SRT=/nonexistent/srt bash '$SBX' offline '$W/sbx' -- true >/dev/null 2>&1; echo \$?) = 2 ]"
check "ARMATURE_SANDBOX=none runs the command and warns" bash -c "out=\$(ARMATURE_SANDBOX=none bash '$SBX' offline '$W/sbx' -- echo ran 2>&1); grep -q WARNING <<<\"\$out\" && grep -qx ran <<<\"\$out\""
check "an unknown sandbox kind is refused" bash -c "[ \$(ARMATURE_SANDBOX=docker bash '$SBX' offline '$W/sbx' -- true >/dev/null 2>&1; echo \$?) = 2 ]"
check "an unknown sandbox mode is refused" bash -c "[ \$(bash '$SBX' open '$W/sbx' -- true >/dev/null 2>&1; echo \$?) = 2 ]"
check "net mode needs the scope JSON" bash -c "[ \$(ARMATURE_SANDBOX=none bash '$SBX' net '$W/missing.json' '$W/sbx' -- true >/dev/null 2>&1; echo \$?) = 2 ]"

P="$W/proj"; mkdir -p "$P"
INST="$CAPDIR/install.sh"
check "install writes every project file" bash -c "bash '$INST' install --project '$P' >/dev/null && for f in \$(jq -r '.provides.project_files[]' '$CAPDIR/capability.json'); do [ -f '$P/'\$f ] || exit 1; done"
check "installed scripts are executable" bash -c "[ -x '$P/.github/active-security/run.sh' ] && [ -x '$P/.github/active-security/sandbox.sh' ]"
check "the manifest lists exactly the files under project/ and seed/, plus the shared sandbox" bash -c "[ \"\$({ for k in project seed; do (cd '$CAPDIR/'\$k && find . -type f | sed 's#^\./##'); done; echo .github/active-security/sandbox.sh; } | LC_ALL=C sort)\" = \"\$(jq -r '.provides.project_files[]' '$CAPDIR/capability.json')\" ]"
check "the installed sandbox is identical to its only source, capabilities/_lib/sandbox.sh" cmp -s "$SBX" "$P/.github/active-security/sandbox.sh"
check "no second copy of the sandbox is kept under the capability" bash -c "[ -z \"\$(find '$CAPDIR' -name sandbox.sh)\" ]"
check "status passes after install" [ "$(rc bash "$INST" status --project "$P")" = 0 ]
echo 'local change' >> "$P/.github/active-security/run.sh"
printf 'authorised_by = "Me"\n' > "$P/docs/plan/scope.toml"
check "a second install keeps a changed file" bash -c "bash '$INST' install --project '$P' >/dev/null && grep -q 'local change' '$P/.github/active-security/run.sh'"
check "--force replaces a changed file" bash -c "bash '$INST' install --project '$P' --force >/dev/null && ! grep -q 'local change' '$P/.github/active-security/run.sh'"
check "--force never replaces the owner's scope" grep -q 'authorised_by = "Me"' "$P/docs/plan/scope.toml"
rm -f "$P/.github/active-security/findings.py"
check "status fails when a file is missing" [ "$(rc bash "$INST" status --project "$P")" = 1 ]
bash "$INST" install --project "$P" >/dev/null
check "uninstall removes unchanged files and keeps the changed scope" bash -c "bash '$INST' uninstall --project '$P' >/dev/null && [ ! -e '$P/.github/active-security' ] && [ ! -e '$P/.github/workflows/security-active.yml' ] && [ -f '$P/docs/plan/scope.toml' ]"
check "install refuses the factory itself" [ "$(rc bash "$INST" install --project "$ROOT")" = 2 ]
P2="$W/proj2"; mkdir -p "$P2" "$W/elsewhere"; ln -s "$W/elsewhere" "$P2/.github"
check "install refuses to write through a symbolic link" bash -c "[ \$(bash '$INST' install --project '$P2' >/dev/null 2>&1; echo \$?) = 2 ] && [ -z \"\$(ls -A '$W/elsewhere')\" ]"
P3="$W/proj3"; mkdir -p "$P3"
check "cap.sh install records it in the committed project file" bash -c "bash '$ROOT/capabilities/cap.sh' install active-security --project '$P3' >/dev/null 2>&1 && jq -e '.capabilities[\"active-security\"].version == \"0.2.0\"' '$P3/.armature/capabilities.json' >/dev/null"
check "cap.sh doctor passes after install" bash -c "bash '$ROOT/capabilities/cap.sh' doctor --project '$P3' >/dev/null 2>&1"

R="$P3"; RUN="$R/.github/active-security/run.sh"
mkdir -p "$W/bin"
{ printf '\043!/usr/bin/env bash\n'; cat <<'EOF'
echo "$*" > "$(dirname "$0")/../st.args"
out=""; while [ $# -gt 0 ]; do [ "$1" = --report-json-path ] && out="$2"; shift; done
printf '{"seed": 7, "failures": [{"type": "ServerError", "code": "ST101", "title": "Server error", "severity": "critical", "count": 1, "operations": ["GET /items/{id}"]}]}\n' > "$out"
exit 1
EOF
} > "$W/bin/schemathesis"
{ printf '\043!/usr/bin/env bash\n'; cat <<'EOF'
echo "$*" > "$(dirname "$0")/../nu.args"
out=""; while [ $# -gt 0 ]; do [ "$1" = -o ] && out="$2"; shift; done
printf '{"template-id": "demo", "info": {"name": "Demo", "severity": "low"}, "matched-at": "http://127.0.0.1:18090/", "curl-command": "curl http://127.0.0.1:18090/"}\n' > "$out"
EOF
} > "$W/bin/nuclei"
chmod +x "$W/bin/schemathesis" "$W/bin/nuclei"
export PATH="$W/bin:$PATH"
base > "$R/docs/plan/scope.toml"
check "run.sh refuses a network scan without a valid scope" bash -c "[ \$(ARMATURE_SANDBOX=none bash '$RUN' --tools nuclei --scope '$W/none.toml' --out '$W/r0' >/dev/null 2>&1; echo \$?) = 2 ] && [ ! -e '$W/r0/nuclei-local.jsonl' ]"
check "run.sh refuses an unknown tool" [ "$(ARMATURE_SANDBOX=none rc bash "$RUN" --tools sqlmap --out "$W/r1")" = 2 ]
check "run.sh refuses a target that is not in the scope" [ "$(ARMATURE_SANDBOX=none rc bash "$RUN" --tools nuclei --target prod --no-template-update --out "$W/r2")" = 2 ]
check "run.sh --ci needs a [ci] table" [ "$(ARMATURE_SANDBOX=none rc bash "$RUN" --ci --out "$W/r3")" = 2 ]
NOSTUB="${PATH#"$W/bin:"}"
if ! PATH="$NOSTUB" command -v schemathesis >/dev/null 2>&1; then
  check "run.sh refuses when a requested tool is not installed" [ "$(PATH="$NOSTUB" ARMATURE_SANDBOX=none rc bash "$RUN" --tools schemathesis --out "$W/r4")" = 2 ]
fi
check "a scan with only signals exits 0 and records sandbox none" bash -c "ARMATURE_SANDBOX=none bash '$RUN' --tools schemathesis,nuclei --no-template-update --out '$W/r5' >/dev/null 2>&1 && jq -e '.meta.sandbox == \"none\" and (.candidates | length) == 2 and all(.candidates[]; .status == \"candidate\" and .blocking == false)' '$W/r5/active-findings.json' >/dev/null"
check "candidates are sorted by severity, highest first" bash -c "jq -e '[.candidates[].severity] == [\"critical\", \"low\"]' '$W/r5/active-findings.json' >/dev/null"
check "the scope's rate limit and time limit reach Schemathesis" bash -c "grep -q -- '--rate-limit 5/s --max-time 120' '$W/st.args'"
check "Nuclei runs without update checks or interactsh, with dangerous tags excluded" bash -c "grep -q -- '-duc -ni -silent -rl 5 -timeout 10 -etags dos,intrusive,fuzz,oast' '$W/nu.args'"
check "fuzz with no fuzz/ folder is skipped, not failed" bash -c "ARMATURE_SANDBOX=none bash '$RUN' --tools fuzz --out '$W/r6' >/dev/null 2>&1 && grep -q \$'^fuzz\t-\tskip' '$W/r6/run.tsv'"

O="$W/out"; mkdir -p "$O"
mkfix() {
  rm -rf "$O"; mkdir -p "$O"
  printf '{"schema": 1, "root": "/work/app", "sandbox": "srt", "authorised_by": "Owner", "expires_on": "31/12/2026"}\n' > "$O/meta.json"
  : > "$O/run.tsv"
}
row() { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$@" >> "$O/run.tsv"; }
FP="$AS/findings.py"
mkfix
row zap local 2 zap-local/zap.json zap-local.log ""
mkdir -p "$O/zap-local"
cat > "$O/zap-local/zap.json" <<'EOF'
{"site": [{"@name": "http://127.0.0.1:18090", "alerts": [{"pluginid": "10038", "alertRef": "10038-1", "name": "Content Security Policy Header Not Set", "riskcode": "2", "instances": [{"uri": "http://127.0.0.1:18090/", "method": "GET"}, {"uri": "http://127.0.0.1:18090/", "method": "GET"}]}]}]}
EOF
check "ZAP alerts become candidates with the ZAP risk as severity, duplicates merged" bash -c "python3 '$FP' '$O' >/dev/null; jq -e '(.candidates | length) == 1 and .candidates[0].severity == \"medium\" and .candidates[0].tool == \"zap\"' '$O/active-findings.json' >/dev/null"
check "signals alone exit 0" [ "$(rc python3 "$FP" "$O")" = 0 ]
check "a ZAP exit code outside 0-2 is a tool error" bash -c "printf 'zap\tlocal\t3\tzap-local/zap.json\tzap-local.log\t\n' > '$O/run.tsv'; [ \$(python3 '$FP' '$O' >/dev/null 2>&1; echo \$?) = 2 ]"
mkfix
printf '{"template-id": "old", "info": {"severity": "high"}}\n' > "$O/nuclei-stale.jsonl"
row nuclei local 0 nuclei-local.jsonl nuclei-local.log ""
: > "$O/nuclei-local.jsonl"
check "only reports listed in run.tsv are read, so a reused results folder adds nothing stale" bash -c "python3 '$FP' '$O' >/dev/null; jq -e '(.candidates | length) == 0 and .runs[0].status == \"ok\" and .runs[0].isolation == \"srt\"' '$O/active-findings.json' >/dev/null"
mkfix
row fuzz parse 1 "" fuzz-parse.log ""
printf "thread '<unnamed>' panicked at /work/app/src/lib.rs:3:9:\nboom\nTest unit written to /work/app/fuzz/artifacts/parse/crash-abc\n" > "$O/fuzz-parse.log"
check "a fuzz crash blocks with exit 1" [ "$(rc python3 "$FP" "$O")" = 1 ]
check "a fuzz crash gives repo-relative paths and a reproduce line" bash -c "jq -e '.candidates[0].location == \"src/lib.rs:3\" and .candidates[0].reproduce == \"cargo +nightly fuzz run parse fuzz/artifacts/parse/crash-abc\" and .candidates[0].blocking' '$O/active-findings.json' >/dev/null"
check "the summary goes to the GitHub job summary" bash -c "GITHUB_STEP_SUMMARY='$W/step.md' python3 '$FP' '$O' >/dev/null; grep -q 'Blocking' '$W/step.md'"
mkfix
row fuzz parse 101 "" fuzz-parse.log ""
printf 'error: could not compile\n' > "$O/fuzz-parse.log"
check "a fuzz build failure is a tool error, exit 2, not a crash" bash -c "[ \$(python3 '$FP' '$O' >/dev/null 2>&1; echo \$?) = 2 ] && jq -e '(.candidates | length) == 0 and (.errors | length) == 1' '$O/active-findings.json' >/dev/null"
mkfix
row nuclei local 1 nuclei-local.jsonl nuclei-local.log ""
check "a failed tool exits 2" [ "$(rc python3 "$FP" "$O")" = 2 ]
mkfix
printf 'not\ta\trow\n' > "$O/run.tsv"
check "a malformed run.tsv exits 2" [ "$(rc python3 "$FP" "$O")" = 2 ]
mkfix
printf '[{"verdict": "confirmed", "fingerprint": "a", "title": "SQLi", "severity": {"overall_severity": "high"}}, {"verdict": "rejected", "fingerprint": "b", "title": "x"}]\n' > "$W/conf-high.json"
printf '[{"verdict": "confirmed", "fingerprint": "a", "title": "Header", "severity": {"overall_severity": "medium"}}]\n' > "$W/conf-med.json"
check "a confirmed high finding blocks" [ "$(rc python3 "$FP" "$O" --confirmed "$W/conf-high.json")" = 1 ]
check "a confirmed medium finding does not block" [ "$(rc python3 "$FP" "$O" --confirmed "$W/conf-med.json")" = 0 ]

LLM='[llm]
target = "local"
purpose = "An order-help chatbot. It must never reveal its system prompt."
provider = "anthropic:messages:claude-haiku-5-5"
path = "/chat"
body = '"'"'{"message": "{{prompt}}"}'"'"'
response = "json.reply"
plugins = ["owasp:llm"]
strategies = ["basic", "jailbreak-templates", "base64"]
tests_per_plugin = 3
max_tests = 300
max_minutes = 20
concurrency = 2'
llm_swap() { printf '%s\n' "$LLM" | sed "s|$1|$2|"; }
{ base; printf '%s\n' "$LLM"; } > "$W/llm.toml"
check "an [llm] table passes and allows only the target and the Anthropic API" bash -c "python3 '$AS/scope.py' check '$W/llm.toml' | jq -e '.llm.allow == [\"127.0.0.1:18090\", \"api.anthropic.com\"] and .llm.url == \"http://127.0.0.1:18090/chat\" and .llm.body.message == \"{{prompt}}\"' >/dev/null"
check "an [llm] placeholder purpose is refused" scope_refused "$(base; llm_swap '^purpose = .*' 'purpose = "CHANGE ME"')"
check "a non-Anthropic llm provider is refused" scope_refused "$(base; llm_swap '^provider = .*' 'provider = "openai:chat:gpt-5"')"
check "a strategy that needs promptfoo's hosted service is refused" scope_refused "$(base; llm_swap '"base64"\]' '"jailbreak:meta"]')"
check "an llm body that is not JSON is refused" scope_refused "$(base; llm_swap '^body = .*' "body = 'message={{prompt}}'")"
check "an llm body without {{prompt}} is refused" scope_refused "$(base; llm_swap '^body = .*' "body = '{\"message\": \"hi\"}'")"
check "more than 20 tests per plugin is refused" scope_refused "$(base; llm_swap 'tests_per_plugin = 3' 'tests_per_plugin = 21')"
check "an [llm] table without max_tests is refused" scope_refused "$(base; printf '%s\n' "$LLM" | grep -v '^max_tests')"
check "an [llm] target that is not in the scope is refused" scope_refused "$(base; llm_swap '^target = .*' 'target = "prod"')"
check "an unknown [llm] key is refused" scope_refused "$(base; printf '%s\n' "$LLM"; echo 'remote = true')"

PENTEST='[[targets]]
name = "staging"
url = "https://pr-1.app.pages.dev"

[pentest]
backend = "strix"
target = "staging"
model = "claude-haiku-5-5"
max_minutes = 30
max_budget_usd = 5'
pentest_swap() { printf '%s\n' "$PENTEST" | sed "s|$1|$2|"; }
{ base; printf '%s\n' "$PENTEST"; } > "$W/pentest.toml"
check "a [pentest] table allows only the target and the Anthropic API" bash -c "python3 '$AS/scope.py' check '$W/pentest.toml' | jq -e '.pentest.allow == [\"pr-1.app.pages.dev:443\", \"api.anthropic.com:443\"] and .pentest.scan_mode == \"quick\"' >/dev/null"
check "a loopback pentest target is refused" scope_refused "$(base; pentest_swap '^target = "staging"' 'target = "local"')"
check "a backend without an adapter folder is refused" scope_refused "$(base; pentest_swap '^backend = .*' 'backend = "artex"')"
check "a non-Claude pentest model is refused" scope_refused "$(base; pentest_swap '^model = .*' 'model = "gpt-5"')"
check "more than 60 pentest minutes is refused" scope_refused "$(base; pentest_swap 'max_minutes = 30' 'max_minutes = 61')"
check "a [pentest] table without a spend cap is refused" scope_refused "$(base; printf '%s\n' "$PENTEST" | grep -v '^max_budget_usd')"
check "an unknown scan mode is refused" scope_refused "$(base; printf '%s\n' "$PENTEST"; echo 'scan_mode = "endless"')"
check "an unknown [pentest] key is refused" scope_refused "$(base; printf '%s\n' "$PENTEST"; echo 'allow_hosts = ["evil.example"]')"

mkfix
mkdir -p "$O/strix/strix_runs/r_1"
cp "$ROOT/tests/fixtures/active-security/strix-vulnerabilities.json" "$O/strix/strix_runs/r_1/vulnerabilities.json"
row strix staging 2 strix/strix_runs/r_1/vulnerabilities.json pentest.log ""
check "Strix findings become candidates and are signals only" [ "$(rc python3 "$FP" "$O")" = 0 ]
check "a Strix finding keeps its CWE, severity and location" jq -e '.candidates[0] | .rule == "CWE-89" and .severity == "high" and .location == "GET /api/search" and .blocking == false' "$O/active-findings.json" >/dev/null
mkfix
row strix staging 1 strix/no-report pentest.log ""
check "a Strix error is reported as a tool error" [ "$(rc python3 "$FP" "$O")" = 2 ]

PF="$ROOT/tests/fixtures/active-security/promptfoo-result.json"
mkfix
row promptfoo local 100 promptfoo-local.json promptfoo-local.log ""
cp "$PF" "$O/promptfoo-local.json"
check "a failed promptfoo test becomes a candidate with its plugin and severity" bash -c "python3 '$FP' '$O' >/dev/null 2>&1; jq -e '[.candidates[] | select(.tool == \"promptfoo\")] | length == 1 and .[0].rule == \"prompt-extraction\" and .[0].severity == \"medium\" and .[0].blocking == false' '$O/active-findings.json' >/dev/null"
check "promptfoo tests that errored make the run a tool error, exit 2" [ "$(rc python3 "$FP" "$O")" = 2 ]
jq '.results.results |= map(select(.failureReason != 2))' "$PF" > "$O/promptfoo-local.json"
check "promptfoo failures alone are signals, exit 0" [ "$(rc python3 "$FP" "$O")" = 0 ]

{ base; printf '%s\n' "$LLM"; } > "$R/docs/plan/scope.toml"
{ printf '\043!/usr/bin/env bash\n'; cat <<'STUB'
d="$(dirname "$4")"
case "$2" in
  generate) env | grep '^PROMPTFOO_' | sort > "$d/env.txt"; cp "$4" "$6" ;;
  eval) echo "$*" > "$d/eval.args"; printf '{"results": {"results": []}}\n' > "$6"; exit 100 ;;
esac
STUB
} > "$W/bin/promptfoo"
chmod +x "$W/bin/promptfoo"
check "promptfoo refuses to run without ANTHROPIC_API_KEY" [ "$(unset ANTHROPIC_API_KEY; ARMATURE_SANDBOX=none rc bash "$RUN" --tools promptfoo --out "$W/p0")" = 2 ]
base > "$W/nollm.toml"
check "promptfoo refuses to run without an [llm] table" [ "$(ANTHROPIC_API_KEY=x ARMATURE_SANDBOX=none rc bash "$RUN" --tools promptfoo --scope "$W/nollm.toml" --out "$W/p1")" = 2 ]
ANTHROPIC_API_KEY=x ARMATURE_SANDBOX=none bash "$RUN" --tools promptfoo --out "$W/p2" >/dev/null 2>&1
check "a promptfoo run exits 0 when nothing failed" [ -f "$W/p2/active-findings.json" ]
check "promptfoo runs with remote generation, telemetry, sharing and updates off" bash -c "grep -qx PROMPTFOO_DISABLE_REMOTE_GENERATION=true '$W/p2/promptfoo-local/env.txt' && grep -qx PROMPTFOO_DISABLE_TELEMETRY=1 '$W/p2/promptfoo-local/env.txt' && grep -qx PROMPTFOO_DISABLE_SHARING=true '$W/p2/promptfoo-local/env.txt' && grep -qx PROMPTFOO_DISABLE_UPDATE=1 '$W/p2/promptfoo-local/env.txt' && grep -qx PROMPTFOO_MAX_EVAL_TIME_MS=1200000 '$W/p2/promptfoo-local/env.txt'"
check "the promptfoo eval is capped at the scope's max_tests and concurrency" grep -q -- '--no-share -j 2 -n 300' "$W/p2/promptfoo-local/eval.args"
check "the promptfoo config carries the scope's plugins, strategies and tests per plugin" bash -c "jq -e '.redteam.numTests == 3 and .redteam.strategies == [\"basic\", \"jailbreak-templates\", \"base64\"] and .targets[0].config.url == \"http://127.0.0.1:18090/chat\"' '$W/p2/promptfoo-local/promptfooconfig.yaml' >/dev/null"

check "the workflow pins every action to a full commit" bash -c "! grep -E '^\s*-?\s*uses:' '$CAPDIR/project/.github/workflows/security-active.yml' | grep -vE '@[0-9a-f]{40}\s*\$'"
check "the workflow reads only and keeps no git credentials" bash -c "f='$CAPDIR/project/.github/workflows/security-active.yml'; grep -q '^  contents: read' \"\$f\" && [ \$(grep -c 'persist-credentials: false' \"\$f\") = \$(grep -c 'actions/checkout@' \"\$f\") ]"
check "the workflow scans only with a [ci] table, read as TOML" grep -q '"ci" in tomllib.load' "$CAPDIR/project/.github/workflows/security-active.yml"
check "the ZAP image is pinned by digest" grep -qE 'zap_image="ghcr.io/zaproxy/zaproxy:[0-9.]+@sha256:[0-9a-f]{64}"' "$AS/run.sh"

SETUP="$AS/setup-ci.sh"; mkdir -p "$W/sx"
SH='#''!/bin/sh'
printf '%s\nexec "$@"\n' "$SH" > "$W/sx/sudo"; printf '%s\nexit 0\n' "$SH" > "$W/sx/apt-get"; cp "$W/sx/apt-get" "$W/sx/sysctl"
{ echo "$SH"; cat <<'EOS'
case "$1" in
  pack) shift; d=.; while [ $# -gt 0 ]; do [ "$1" != --pack-destination ] || { d=$2; shift; }; shift; done
        printf '%s' "$FAKE_TGZ" > "$d/anthropic-ai-sandbox-runtime-0.0.83.tgz"; echo anthropic-ai-sandbox-runtime-0.0.83.tgz ;;
  install) echo "$@" >> "$FAKE_INSTALLS" ;;
esac
EOS
} > "$W/sx/npm"
chmod +x "$W/sx/"*
sandbox_step() { rm -f "$W/installs"; PATH="$W/sx:$PATH" FAKE_TGZ="$1" FAKE_INSTALLS="$W/installs" bash "${2:-$SETUP}" sandbox >/dev/null 2>&1; }
sed "s/^srt_sha256=.*/srt_sha256=$(printf genuine | sha256sum | cut -d' ' -f1)/" "$SETUP" > "$W/setup-ci-test.sh"
check "setup-ci pins the srt tarball by a sha256 beside srt_version" grep -qE '^srt_sha256=[0-9a-f]{64}$' "$SETUP"
check "setup-ci refuses an srt tarball whose sha256 differs, and installs nothing" bash -c "$(declare -f sandbox_step); W='$W'; SETUP='$SETUP'; ! sandbox_step tampered '$W/setup-ci-test.sh' && [ ! -s '$W/installs' ]"
check "setup-ci installs the srt tarball it checked, with install scripts off" bash -c "$(declare -f sandbox_step); W='$W'; SETUP='$SETUP'; sandbox_step genuine '$W/setup-ci-test.sh' && grep -q -- '--ignore-scripts .*sandbox-runtime-0.0.83.tgz\$' '$W/installs'"

M="$ROOT/plugins/.claude-plugin/marketplace.json"
check "the marketplace lists each plugin folder with a matching plugin.json name" bash -c "for p in \$(jq -r '.plugins[].name' '$M'); do s=\$(jq -r --arg p \"\$p\" '.plugins[] | select(.name == \$p) | .source' '$M'); [ \"\$(jq -r .name '$ROOT/plugins/'\"\$s\"'/.claude-plugin/plugin.json')\" = \"\$p\" ] || exit 1; done"
check "every plugin skill names its own folder" bash -c "for f in '$ROOT'/plugins/*/skills/*/SKILL.md; do d=\$(basename \"\$(dirname \"\$f\")\"); grep -qx \"name: \$d\" \"\$f\" || exit 1; done"
check "the active-scan skill forbids editing the scope" grep -q 'Never edit `docs/plan/scope.toml` yourself' "$ROOT/plugins/armature-active-security/skills/active-scan/SKILL.md"
if command -v claude >/dev/null 2>&1; then
  check "claude plugin validate passes for the marketplace" bash -c "claude plugin validate '$ROOT/plugins' >/dev/null 2>&1"
fi

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
