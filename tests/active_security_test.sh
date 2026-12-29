#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
W=$(mktemp -d) && W=$(cd "$W" && pwd -P) || exit 1; trap 'drop_scratch "$W"' EXIT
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
messages_name_installed_files() {
  local name names
  names="$(grep -E '(die|echo) "' "$1/.github/active-security/sandbox.sh" | grep -oE '[A-Za-z0-9_./-]+\.(sh|md|py|toml|yml|json)\b')" || return 1
  while IFS= read -r name; do
    [ -n "$(find "$1" -path "*/$name")" ] || { echo "not in an installed project: $name"; return 1; }
  done <<<"$names"
}
check "every file the installed sandbox's messages name is in the installed project" messages_name_installed_files "$P"
check "no second copy of the sandbox is kept under the capability" bash -c "[ -z \"\$(find '$CAPDIR' -name sandbox.sh)\" ]"
check "status passes after install" [ "$(rc bash "$INST" status --project "$P")" = 0 ]
echo 'local change' >> "$P/.github/active-security/run.sh"
printf 'authorised_by = "Me"\n' > "$P/docs/plan/scope.toml"
check "a second install keeps a changed file and exits 1" bash -c "bash '$INST' install --project '$P' >/dev/null; [ \$? = 1 ] && grep -q 'local change' '$P/.github/active-security/run.sh'"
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
ASV="$(jq -r .version "$CAPDIR/capability.json")"
recorded_is() { jq -e --arg v "$2" '.capabilities["active-security"].version == $v' "$1/.armature/capabilities.json" >/dev/null; }
check "cap.sh install records it in the committed project file" bash -c "$(declare -f recorded_is); bash '$ROOT/capabilities/cap.sh' install active-security --project '$P3' >/dev/null 2>&1 && recorded_is '$P3' '$ASV'"
check "cap.sh doctor passes after install" bash -c "bash '$ROOT/capabilities/cap.sh' doctor --project '$P3' >/dev/null 2>&1"

R="$P3"; RUN="$R/.github/active-security/run.sh"
mkdir -p "$W/bin"
stub_head() { printf '\043!/usr/bin/env bash\nARGS_DIR=%q\n' "$W"; }
{ stub_head; cat <<'EOF'
echo "$*" > "$ARGS_DIR/st.args"
out=""; while [ $# -gt 0 ]; do [ "$1" = --report-json-path ] && out="$2"; shift; done
printf '{"seed": 7, "failures": [{"type": "ServerError", "code": "ST101", "title": "Server error", "severity": "critical", "count": 1, "operations": ["GET /items/{id}"]}]}\n' > "$out"
exit 1
EOF
} > "$W/bin/schemathesis"
{ stub_head; cat <<'EOF'
echo "$*" > "$ARGS_DIR/nu.args"
out=""; while [ $# -gt 0 ]; do [ "$1" = -o ] && out="$2"; shift; done
printf '{"template-id": "demo", "info": {"name": "Demo", "severity": "low"}, "matched-at": "http://127.0.0.1:18090/", "curl-command": "curl http://127.0.0.1:18090/"}\n' > "$out"
EOF
} > "$W/bin/nuclei"
chmod +x "$W/bin/schemathesis" "$W/bin/nuclei"
mkdir -p "$W/moved/bin"; cp "$W/bin/nuclei" "$W/moved/bin/"; (cd "$W/moved" && bin/nuclei -o "$W/moved/out" >/dev/null 2>&1)
check "a copied scanner stub still writes only where the suite's work folder is" eval '[ -f "$W/nu.args" ] && [ ! -e "$W/moved/nu.args" ]'
rm -f "$W/nu.args"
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

mkdir -p "$W/fz" "$R/fuzz"; : > "$R/fuzz/Cargo.toml"
printf '#!/usr/bin/env bash\ncase "$*" in *"fuzz list") printf "%%s" "${FAKE_LIST:-}"; exit "${FAKE_LIST_RC:-0}" ;; *"fuzz run"*) echo "$*" >> "%s/fz.runs" ;; esac\n' "$W" > "$W/fz/cargo"
printf '#!/bin/sh\nexit 0\n' > "$W/fz/cargo-fuzz"; chmod +x "$W/fz/cargo" "$W/fz/cargo-fuzz"
fuzz() { PATH="$W/fz:$PATH" ARMATURE_SANDBOX=none rc bash "$RUN" --tools fuzz --out "$W/$1"; }
check "a failing cargo fuzz list fails the fuzz run" [ "$(FAKE_LIST_RC=101 fuzz fz1)" = 2 ]
check "  ...and is reported as a tool error" bash -c "jq -e '.errors | length == 1 and (.[0] | test(\"fuzz-list.log\"))' '$W/fz1/active-findings.json' >/dev/null"
check "an empty fuzz target list is skipped, not failed" bash -c "[ $(fuzz fz2) = 0 ] && grep -q 'no fuzz targets' '$W/fz2/run.tsv'"
check "every listed fuzz target is run" bash -c "[ $(FAKE_LIST=$'one\ntwo\n' fuzz fz3) = 0 ] && [ \$(grep -cE 'fuzz run (one|two) ' '$W/fz.runs') = 2 ]"
rm -rf "$R/fuzz"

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
row fuzz - 101 "" fuzz-list.log ""
printf "thread 'main' panicked at /work/app/src/lib.rs:3:9:\nboom\n" > "$O/fuzz-list.log"
check "a panic in cargo fuzz list is a tool error, exit 2, not a crashed target" bash -c "[ \$(python3 '$FP' '$O' >/dev/null 2>&1; echo \$?) = 2 ] && jq -e '(.candidates | length) == 0 and (.errors | length) == 1' '$O/active-findings.json' >/dev/null"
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

check "the workflow pins every action to a full commit" actions_pinned "$CAPDIR/project/.github/workflows/security-active.yml"
check "the workflow reads only and keeps no git credentials" bash -c "f='$CAPDIR/project/.github/workflows/security-active.yml'; read_only \"\$f\" && [ \$(grep -c 'persist-credentials: false' \"\$f\") = \$(grep -c 'actions/checkout@' \"\$f\") ]"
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

UF="$W/upfactory"; mkdir -p "$UF/scripts"; cp -r "$ROOT/capabilities" "$UF/capabilities"; cp -r "$ROOT/scripts/lib" "$UF/scripts/lib"
UC="$UF/capabilities/active-security"; UCAP="$UF/capabilities/cap.sh"; UI="$UC/install.sh"
RUNREL=.github/active-security/run.sh; SCOPEREL=docs/plan/scope.toml; REC=.armature/active-security.sha256
mapfile -t OWNED < <(cd "$UC/project" && find . -type f | sed 's#^\./##' | LC_ALL=C sort)
capsrc() { if [ -f "$1/capabilities/active-security/project/$2" ]; then echo "$1/capabilities/active-security/project/$2"; else echo "$1/capabilities/_lib/${2##*/}"; fi; }
upsrc() { capsrc "$UF" "$1"; }
OWNED+=(.github/active-security/sandbox.sh)
OLD="$W/upold"; mkdir -p "$OLD"; bash "$UI" install --project "$OLD" >/dev/null
for f in "${OWNED[@]}" "seed:$SCOPEREL"; do
  case "$f" in seed:*) echo '# newer' >> "$UC/seed/${f#seed:}" ;; *) echo '# newer' >> "$(upsrc "$f")" ;; esac
done
upproject() { rm -rf "$1"; cp -a "$OLD" "$1"; }
is_new() { cmp -s "$(upsrc "$2")" "$1/$2"; }
BOUND=()
upinstall() { local p="$1"; shift; OUT="$(${BOUND[@]+"${BOUND[@]}"} bash "$UI" install --project "$p" "$@" 2>&1)"; CODE=$?; }

U="$W/up"; upproject "$U"; upinstall "$U"
check "an upgrade replaces every file the owner never edited, and exits 0" bash -c "[ $CODE = 0 ] && cmp -s '$(upsrc "$RUNREL")' '$U/$RUNREL' && cmp -s '$(upsrc docs/active-security.md)' '$U/docs/active-security.md'"
check "the hash record lists each owned file and no seed file" test "$(cut -c67- "$U/$REC" | LC_ALL=C sort)" = "$(printf '%s\n' "${OWNED[@]}" | LC_ALL=C sort)"
upinstall "$U"
check "a re-run with nothing to do exits 0 and writes nothing" bash -c "[ $CODE = 0 ] && ! grep -q 'wrote ' <<<'$OUT'"

upproject "$U"; echo mine >> "$U/$RUNREL"; upinstall "$U"
check "an edited file is kept, the rest upgraded, and the exit is 1" bash -c "[ $CODE = 1 ] && grep -qx mine '$U/$RUNREL' && cmp -s '$(upsrc docs/active-security.md)' '$U/docs/active-security.md'"
check "the message gives the command that replaces kept files" grep -qF "bash $UF/capabilities/cap.sh install active-security --project $(cd "$U" && pwd -P) -- --force" <<<"$OUT"
sed -i '/^mine$/d' "$U/$RUNREL"; upinstall "$U"
check "a kept file keeps its old hash, so undoing the edit lets it upgrade" bash -c "[ $CODE = 0 ] && cmp -s '$(upsrc "$RUNREL")' '$U/$RUNREL'"

spoil_record() {
  upproject "$U"; rm -rf "$W/outside"; mkdir -p "$W/outside"
  case "$1" in
    missing) rm "$U/$REC" ;;
    malformed) echo '{"not":"hashes"}' > "$U/$REC" ;;
    partly) echo 'junk' >> "$U/$REC" ;;
    symlink) mv "$U/$REC" "$W/outside/rec"; ln -s "$W/outside/rec" "$U/$REC" ;;
    fifo) rm "$U/$REC"; mkfifo "$U/$REC" ;;
    folder) rm "$U/$REC"; mkdir "$U/$REC" ;;
    linked-armature) mv "$U/.armature" "$W/outside/arm"; ln -s "$W/outside/arm" "$U/.armature" ;;
  esac
}
for bad in missing malformed partly symlink fifo folder linked-armature; do
  spoil_record "$bad"
  before="$(find "$W/outside" -type f -exec cat {} + ; ls -AR "$W/outside")"
  upinstall "$U"
  check "a $bad hash record keeps differing files and says so" bash -c "[ $CODE = 1 ] && ! cmp -s '$(upsrc "$RUNREL")' '$U/$RUNREL' && grep -qF 'kept your $RUNREL' <<<'$OUT'"
  check "a $bad hash record causes no write through it" test "$(find "$W/outside" -type f -exec cat {} + ; ls -AR "$W/outside")" = "$before"
done
upproject "$U"; rm "$U/$REC"; cp "$UC/project/docs/active-security.md" "$U/docs/active-security.md"
printf '%s  %s\n' "$(printf x | sha256sum | cut -d' ' -f1)" ../escape >> "$U/$REC"; upinstall "$U"
check "a recorded path outside the file list is never touched" bash -c "[ ! -e '$W/escape' ] && ! grep -q escape '$U/$REC'"
upproject "$U"; rm "$U/$REC"; upinstall "$U" --force
check "--force upgrades a project with no hash record and writes one" bash -c "[ $CODE = 0 ] && cmp -s '$(upsrc "$RUNREL")' '$U/$RUNREL' && [ -f '$U/$REC' ]"

upproject "$U"
check "uninstall removes old unedited files and the hash record" bash -c "bash '$UI' uninstall --project '$U' >/dev/null && [ ! -e '$U/.github' ] && [ ! -e '$U/$REC' ]"
upproject "$U"; echo mine >> "$U/$RUNREL"
check "uninstall keeps an edited file" bash -c "bash '$UI' uninstall --project '$U' >/dev/null && grep -qx mine '$U/$RUNREL'"

C3="$W/upcap"; mkdir -p "$C3"
ucap() { bash "$UCAP" "$1" active-security --project "${@:2}" >/dev/null 2>&1; }
udoctor() { bash "$UCAP" doctor --project "$1" 2>&1; }
INCOMPLETE='WARN active-security: the last install did not complete'
mkdir -p "$C3/docs"; echo mine > "$C3/docs/active-security.md"
check "a first install that keeps a file fails and records nothing" bash -c "$(declare -f ucap); UCAP='$UCAP'; ! ucap install '$C3' && [ ! -e '$C3/.armature/capabilities.json' ]"
check "doctor warns after a first install kept a file" grep -qF "$INCOMPLETE" <<<"$(udoctor "$C3")"
ucap install "$C3" -- --force
check "a clean install clears the kept-file warning" eval '! grep -qF "$INCOMPLETE" <<<"$(udoctor "$C3")"'
echo mine >> "$C3/$RUNREL"; ucap install "$C3"
check "doctor warns after a same-version install kept a file" grep -qF "$INCOMPLETE" <<<"$(udoctor "$C3")"
ucap uninstall "$C3"
check "uninstall clears the kept-file warning" eval '! grep -qF "$INCOMPLETE" <<<"$(udoctor "$C3")"'

rm -rf "$C3"; mkdir -p "$C3"; ucap install "$C3"
jq '.capabilities["active-security"].version = "0.2.0"' "$C3/.armature/capabilities.json" > "$W/uv" && cp "$W/uv" "$C3/.armature/capabilities.json"
check "doctor tells a project recorded at 0.2.0 to re-run" grep -qF "WARN active-security recorded at 0.2.0, factory has $ASV" <<<"$(udoctor "$C3")"

rm -rf "$C3"; mkdir -p "$C3"; ucap install "$C3"; echo mine >> "$C3/$RUNREL"
jq '.version |= (split(".") | .[0] = (.[0] | tonumber + 1 | tostring) | join("."))' "$UC/capability.json" > "$W/uv" && cp "$W/uv" "$UC/capability.json"
NEXT="$(jq -r .version "$UC/capability.json")"
check "cap.sh does not record a new version when a file is kept" bash -c "$(declare -f ucap recorded_is); UCAP='$UCAP'; ! ucap install '$C3' && recorded_is '$C3' '$ASV'"
check "doctor warns after a kept file" grep -qF "WARN active-security recorded at $ASV, factory has $NEXT" <<<"$(udoctor "$C3")"
check "cap.sh passes --force through, then records the new version" bash -c "$(declare -f ucap recorded_is); UCAP='$UCAP'; ucap install '$C3' -- --force && recorded_is '$C3' '$NEXT'"

upproject "$U"; rm "$U/$RUNREL"; mkdir "$U/$RUNREL"; echo outside > "$W/victim"; ln -s "$W/victim" "$U/$RUNREL/run.sh"
upinstall "$U" --force
check "--force refuses a destination that is a folder, and leaves the file its link names" bash -c "[ $CODE = 2 ] && grep -qx outside '$W/victim'"
check "that refusal comes before any file is written" cmp -s "$OLD/.github/active-security/findings.py" "$U/.github/active-security/findings.py"

UF2="$W/upfactory2"; cp -a "$UF" "$UF2"; mkdir -p "$W/failing"
fail_at_run() {
  printf '#!/bin/sh\nfor last; do :; done\ncase "$last" in */%s) %s exit 1 ;; esac\nexec %s "$@"\n' "${2:-.github/active-security/run.sh}" "${3:-}" "$(command -v $1)" > "$W/failing/$1"
  chmod +x "$W/failing/$1"
}
stopped() {
  local tool="$1" at="$2"; shift 2
  fail_at_run "$tool" "$at"; PATH="$W/failing:$PATH" "$@"; rm "$W/failing/$tool"
}
for tool in cp chmod; do
  fail_at_run "$tool"
  upproject "$U"; PATH="$W/failing:$PATH" upinstall "$U"; partway=$CODE
  rm "$W/failing/$tool"
  find "$UF2/capabilities/active-security/project" -type f -exec sh -c 'echo "# newest $1" >> "$2"' _ "$tool" {} \;
  OUT="$(bash "$UF2/capabilities/active-security/install.sh" install --project "$U" 2>&1)"; CODE=$?
  check "after an install that stopped at $tool, the next upgrade calls no file edited" bash -c "[ $partway != 0 ] && [ $CODE = 0 ] && ! grep -q 'kept your .github' <<<'$OUT'"
done

upproject "$U"; printf 'authorised_by = "Me"\n' > "$U/$SCOPEREL"
printf '%s  %s\n' "$(sha256sum < "$U/$SCOPEREL" | cut -d' ' -f1)" "$SCOPEREL" >> "$U/$REC"
check "uninstall never removes a seed file because the record lists it" bash -c "bash '$UI' uninstall --project '$U' >/dev/null && grep -qF Me '$U/$SCOPEREL'"

released_install() {
  local old="$W/release-$1"
  [ -d "$old" ] || { mkdir -p "$old" && git -C "$ROOT" archive "$1" capabilities scripts | tar -x -C "$old"; }
  rm -rf "$2"; mkdir -p "$2"; git -C "$2" init -q
  bash "$old/capabilities/cap.sh" install active-security --project "$2" >/dev/null 2>&1
}
all_current() { local f; for f in "${OWNED[@]}"; do cmp -s "$(capsrc "$ROOT" "$f")" "$1/$f" || return 1; done; }
R="$W/released"; HCAP="$ROOT/capabilities/cap.sh"
for release in 0.1.0:ac47db4 0.2.0:2437d48; do
  ver=${release%:*}; released_install "${release#*:}" "$R"
  check "release $ver installs from its own commit (needs full history)" recorded_is "$R" "$ver"
  OUT="$(bash "$HCAP" install active-security --project "$R" 2>&1)"; CODE=$?
  check "an untouched $ver install upgrades every file, with no file kept" bash -c "[ $CODE = 0 ] && ! grep -qF 'kept your .github' <<<'$OUT'"
  check "the upgraded $ver install holds the current files" all_current "$R"
  check "the upgraded $ver install is recorded at $ASV and doctor does not warn" eval 'recorded_is "$R" "$ASV" && ! grep -q WARN <<<"$(bash "$HCAP" doctor --project "$R" 2>&1)"'
  released_install "${release#*:}" "$R"
  check "uninstall removes an untouched $ver install" eval 'bash "$ROOT/capabilities/active-security/install.sh" uninstall --project "$R" >/dev/null && [ ! -e "$R/.github" ] && [ ! -e "$R/docs/active-security.md" ]'
done
released_install 2437d48 "$R"; fail_at_run cp
PATH="$W/failing:$PATH" bash "$HCAP" install active-security --project "$R" >/dev/null 2>&1; partway=$?
rm "$W/failing/cp"
check "a first 0.2.0 upgrade that stops part way leaves lines for some paths only" eval '[ $partway != 0 ] && grep -q findings.py "$R/$REC" && ! grep -qF "$RUNREL" "$R/$REC"'
OUT="$(bash "$HCAP" install active-security --project "$R" 2>&1)"; CODE=$?
check "the next run upgrades the rest of that project" eval '[ $CODE = 0 ] && all_current "$R"'
restore_old() { released_install 2437d48 "$R"; bash "$HCAP" install active-security --project "$R" >/dev/null 2>&1; cp "$(capsrc "$W/release-2437d48" "$RUNREL")" "$R/$RUNREL"; }
kept_old() { cmp -s "$(capsrc "$W/release-2437d48" "$RUNREL")" "$R/$RUNREL"; }
restore_old
check "the 0.2.0 run.sh differs from the current one" eval '! cmp -s "$AS/run.sh" "$R/$RUNREL"'
OUT="$(bash "$HCAP" install active-security --project "$R" 2>&1)"; CODE=$?
check "an old release's file put back over a recorded one is kept, with exit 1" eval '[ $CODE = 1 ] && kept_old && grep -qF "kept your $RUNREL" <<<"$OUT"'
check "doctor warns about that kept file" grep -qF "WARN active-security: the last install did not complete" <<<"$(bash "$HCAP" doctor --project "$R" 2>&1)"
restore_old
check "uninstall keeps an old release's file put back over a recorded one" eval 'bash "$ROOT/capabilities/active-security/install.sh" uninstall --project "$R" >/dev/null && kept_old && [ ! -e "$R/.github/active-security/scope.py" ]'
released_install 2437d48 "$R"; echo mine >> "$R/$RUNREL"
bash "$HCAP" install active-security --project "$R" >/dev/null 2>&1; CODE=$?
check "an edited 0.2.0 file is kept, the rest upgraded and the version not recorded" eval '[ $CODE = 1 ] && grep -qx mine "$R/$RUNREL" && cmp -s "$AS/scope.py" "$R/.github/active-security/scope.py" && recorded_is "$R" 0.2.0'

history_pairs() {
  python3 - "$1" .github/active-security/sandbox.sh "${OWNED[@]}" <<'EOF'
import hashlib, json, subprocess, sys
root, lib, *owned = sys.argv[1:]
cap = "capabilities/active-security"

def git(*args, feed=()):
    text = "".join(line + "\n" for line in feed)
    return subprocess.run(["git", "-C", root, *args], input=text.encode(), capture_output=True, check=True).stdout

def oids(specs):
    out = git("cat-file", "--batch-check=%(objectname)", feed=specs).decode().splitlines()
    return {spec: oid for spec, oid in zip(specs, out) if not oid.endswith(" missing")}

def blobs(ids):
    data, at, found = git("cat-file", "--batch", feed=ids), 0, {}
    for oid in ids:
        end = data.index(b"\n", at)
        size = int(data[at:end].split()[2])
        found[oid] = data[end + 1:end + 1 + size]
        at = end + size + 2
    return found

if git("rev-parse", "--is-shallow-repository").strip() != b"false":
    sys.exit("this clone is shallow: released.sha256 is checked against the full git history, so fetch it")
commits = git("rev-list", "HEAD").decode().split()
manifests = oids([f"{c}:{cap}/capability.json" for c in commits])
old = {oid for oid, body in blobs(sorted(set(manifests.values()))).items()
       if tuple(map(int, json.loads(body)["version"].split("."))) < (0, 3, 0)}
commits = [spec.split(":")[0] for spec, oid in manifests.items() if oid in old]
sources = {rel: [f"{cap}/project/{rel}"] for rel in owned}
sources[lib].append("capabilities/_lib/" + lib.rsplit("/", 1)[1])
found = oids([f"{c}:{path}" for c in commits for paths in sources.values() for path in paths])
pairs = set()
for c in commits:
    for rel, paths in sources.items():
        oid = next((found[f"{c}:{path}"] for path in paths if f"{c}:{path}" in found), None)
        if oid:
            pairs.add((rel, oid))
bodies = blobs(sorted({oid for _, oid in pairs}))
print(*sorted(f"{hashlib.sha256(bodies[oid]).hexdigest()}  {rel}" for rel, oid in pairs), sep="\n")
EOF
}
check "released.sha256 is exactly what every commit before 0.3.0 installed (needs full history)" eval 'want="$(history_pairs "$ROOT")" && diff <(printf "%s\n" "$want") <(LC_ALL=C sort "$CAPDIR/released.sha256")'

version_moved() {
  local base was cap=capabilities/active-security
  base="$(git -C "$ROOT" merge-base HEAD origin/main)" || return 1
  git -C "$ROOT" diff --quiet "$base" -- "$cap/project" "$cap/seed" capabilities/_lib/sandbox.sh && return 0
  was="$(git -C "$ROOT" show "$base:$cap/capability.json" | jq -r .version)" && moved_past "$was" "$ASV"
}
moved_past() { [ "$1" != "$2" ] && [ "$(printf '%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$2" ]; }
check "only a higher version counts as a new one" eval 'moved_past 0.2.0 0.10.0 && ! moved_past 0.3.0 0.2.0 && ! moved_past 0.3.0 0.3.0'
check "a change to an installed file since origin/main comes with a new version" version_moved

H="$W/hist"; git init -q -b main "$H"; mkdir -p "$H/capabilities/active-security/project/.github/active-security"
hgit() { git -C "$H" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false "$@"; }
hcommit() {
  echo "{\"version\": \"$1\"}" > "$H/capabilities/active-security/capability.json"
  [ -z "${2:-}" ] || echo "$2" > "$H/capabilities/active-security/project/$RUNREL"
  hgit add -A && hgit commit -qm "$1 ${2:-}"
}
hpair() { echo "$(echo "$1" | sha256sum | cut -d' ' -f1)  $RUNREL"; }
hcommit 0.2.0 first; hgit checkout -qb side; hcommit 0.2.0 on-a-branch; hgit checkout -q main
hcommit 0.3.0; hgit merge -q --no-ff -X theirs -m merge side >/dev/null; hcommit 0.3.0 later
check "history holds a pre-0.3.0 change from a merged branch and nothing from 0.3.0" test "$(history_pairs "$H")" = "$(printf '%s\n' "$(hpair first)" "$(hpair on-a-branch)" | LC_ALL=C sort)"
git clone -q --depth 1 "file://$H" "$W/shallow"
OUT="$(history_pairs "$W/shallow" 2>&1)"; CODE=$?
check "a shallow clone fails the history check and says why" eval '[ $CODE != 0 ] && grep -q shallow <<<"$OUT"'

LIST="$UC/released.sha256"; cp "$LIST" "$W/list.shipped" 2>/dev/null || : > "$W/list.shipped"
old_line() { echo "$(sha256sum < "$OLD/$1" | cut -d' ' -f1)  ${2:-$1}"; }
upproject "$U"; rm "$U/$REC"; { cat "$W/list.shipped"; old_line "$RUNREL" docs/active-security.md; } > "$LIST"; upinstall "$U"
check "a hash listed under another path does not match" bash -c "[ $CODE = 1 ] && cmp -s '$OLD/$RUNREL' '$U/$RUNREL'"
upproject "$U"; rm "$U/$REC"; { cat "$W/list.shipped"; old_line "$RUNREL"; } > "$LIST"; upinstall "$U"
check "the same hash listed under its own path does" is_new "$U" "$RUNREL"
for bad in malformed partly symlink fifo folder linked-armature; do
  upproject "$U"; spoil_record "$bad"; upinstall "$U"
  check "a $bad hash record keeps a file the released list names" bash -c "[ $CODE = 1 ] && cmp -s '$OLD/$RUNREL' '$U/$RUNREL'"
  upinstall "$U"
  check "a second install after a $bad hash record still keeps it" cmp -s "$OLD/$RUNREL" "$U/$RUNREL"
  upproject "$U"; spoil_record "$bad"; upinstall "$U"; bash "$UI" uninstall --project "$U" >/dev/null 2>&1
  check "uninstall after that install keeps it too" cmp -s "$OLD/$RUNREL" "$U/$RUNREL"
  upproject "$U"; spoil_record "$bad"; bash "$UI" uninstall --project "$U" >/dev/null 2>&1
  check "uninstall with a $bad hash record keeps a file the released list names" cmp -s "$OLD/$RUNREL" "$U/$RUNREL"
done
SPY=.github/active-security/scope.py; old_line "$SPY" >> "$LIST"
upproject "$U"; spoil_record malformed; rm "$U/$RUNREL"; fail_at_run cp
PATH="$W/failing:$PATH" upinstall "$U"; partway=$CODE; rm "$W/failing/cp"; upinstall "$U"
check "after a run that stopped with a refused record, files it did not reach stay kept" eval '[ $partway != 0 ] && cmp -s "$OLD/$SPY" "$U/$SPY"'
{ cat "$W/list.shipped"; for f in "${OWNED[@]}"; do old_line "$f"; done; old_line "$SCOPEREL"; } > "$LIST"
upproject "$U"; rm "$U/$REC"; printf 'authorised_by = "Me"\n' > "$U/$SCOPEREL"
echo "$(sha256sum < "$U/$SCOPEREL" | cut -d' ' -f1)  $SCOPEREL" >> "$LIST"
check "uninstall never removes a seed file because the released list names it" bash -c "bash '$UI' uninstall --project '$U' >/dev/null && grep -qF Me '$U/$SCOPEREL'"
check "the shipped list is sha256 lines that name only installed non-seed files" eval '[ -s "$W/list.shipped" ] && ! LC_ALL=C grep -qvE "^[0-9a-f]{64}  " "$W/list.shipped" && ! cut -c67- "$W/list.shipped" | grep -qvxF -f <(printf "%s\n" "${OWNED[@]}")'

edit_file() {
  case "$EDIT" in
    append) echo "$RANDOM" >> "$1" ;;
    prepend) printf '%s\n' "$RANDOM" | cat - "$1" > "$W/ed" && cat "$W/ed" > "$1" ;;
    empty) : > "$1" ;;
    replace) echo "$RANDOM" > "$1" ;;
    newline) echo >> "$1" ;;
    restore) echo "older release of $2" > "$1" ;;
  esac
}
. "$ROOT/tests/_seed.sh"
seed_rng "$RANDOM"
for f in "${OWNED[@]}"; do echo "$(echo "older release of $f" | sha256sum | cut -d' ' -f1)  $f"; done >> "$LIST"
held=0; CASES=40
for ((c = 0; c < CASES; c++)); do
  upproject "$U"; edited=" "; ok=1
  [ $((c % 2)) = 0 ] || rm "$U/$REC"
  for f in "${OWNED[@]}" "$SCOPEREL"; do
    [ $((RANDOM % 8)) = 0 ] || continue
    pick append prepend empty replace newline restore; EDIT="$PICK"; edit_file "$U/$f" "$f"
    [ "$EDIT" = restore ] && [ $((c % 2)) = 1 ] || edited="$edited$f "
  done
  rm -rf "$W/before"; cp -a "$U" "$W/before"; upinstall "$U"
  want=0
  for f in "${OWNED[@]}"; do
    if [[ "$edited" == *" $f "* ]]; then want=1; cmp -s "$W/before/$f" "$U/$f" || ok=0; else is_new "$U" "$f" || ok=0; fi
  done
  [ "$CODE" = "$want" ] || ok=0
  upinstall "$U" --force
  for f in "${OWNED[@]}"; do is_new "$U" "$f" || ok=0; done
  cmp -s "$W/before/$SCOPEREL" "$U/$SCOPEREL" && [ "$CODE" = 0 ] || ok=0
  if [ "$ok" = 1 ]; then held=$((held+1)); else echo "  seed ${PROP_SEED:-shown above}, case $c, edited:$edited"; fi
done
check "property: an edited file is never replaced without --force and an unedited one always is ($held of $CASES)" test "$held" = "$CASES"

nb="$W/nb"; mkdir -p "$nb"; for t in bash cut shasum perl env; do ln -sf "$(command -v $t)" "$nb/$t" 2>/dev/null; done
check "the shared sha256 helper falls back to shasum" test "$(PATH="$nb" bash -c ". '$ROOT/capabilities/_lib/sha256.sh'; sha256_of '$SBX'")" = "$(sha256sum < "$SBX" | cut -d' ' -f1)"

uun() { OUT="$(${BOUND[@]+"${BOUND[@]}"} timeout 20 bash "$UI" uninstall --project "$U" 2>&1)"; CODE=$?; }
old_back() { cp "$OLD/$RUNREL" "$U/$RUNREL"; }
old_stays() { cmp -s "$OLD/$RUNREL" "$U/$RUNREL"; }
for how in recorded unlisted refused; do
  upproject "$U"
  case "$how" in unlisted) rm "$U/$REC" ;; refused) echo junk >> "$U/$REC" ;; esac
  echo mine >> "$U/$RUNREL"; uun
  check "uninstall says it kept a $how file" eval '[ $CODE = 0 ] && grep -qF "kept your $RUNREL" <<<"$OUT"'
  old_back; upinstall "$U"
  check "a later install keeps the $how file, though released.sha256 lists it, and exits 1" eval '[ $CODE = 1 ] && old_stays'
  uun
  check "a later uninstall keeps the $how file" eval '[ $CODE = 0 ] && old_stays'
done
upproject "$U"; echo mine >> "$U/$RUNREL"; uun; cp "$(upsrc "$RUNREL")" "$U/$RUNREL"; upinstall "$U"; uun
check "a kept file is not removed even when it now matches the factory" test -f "$U/$RUNREL"
upinstall "$U" --force; uun
check "--force releases a kept file, and a full uninstall then leaves no record" eval '[ ! -e "$U/$RUNREL" ] && [ ! -e "$U/.armature" ]'
upproject "$U"; echo mine >> "$U/$SCOPEREL"; uun; cp "$UC/seed/$SCOPEREL" "$U/$SCOPEREL"; uun
check "a kept seed file is not removed by a later uninstall" test -f "$U/$SCOPEREL"
rm -rf "$U"; mkdir -p "$U"; upinstall "$U"; uun
check "a full uninstall with nothing kept leaves no trace" eval '[ -z "$(ls -A "$U")" ] && ! grep -q "kept your" <<<"$OUT"'
upproject "$U"; printf 'authorised_by = "Me"\n' > "$U/$SCOPEREL"; uun; cp "$UC/seed/$SCOPEREL" "$U/$SCOPEREL"; upinstall "$U"; uun
check "a kept seed file is still not removed after a later install" test -f "$U/$SCOPEREL"
upproject "$U"; echo mine >> "$U/$RUNREL"; rm "$U/$REC"; mkfifo "$U/$REC"; uun
check "uninstall that cannot record what it would keep refuses and removes nothing" eval '[ $CODE = 2 ] && [ -f "$U/$SPY" ] && ! grep -q "kept your" <<<"$OUT"'
upproject "$U"; echo mine >> "$U/$RUNREL"; fail_at_run rm "$SPY"; PATH="$W/failing:$PATH" uun; partway=$CODE; rm "$W/failing/rm"; old_back; upinstall "$U"
check "an uninstall that stops part way has already recorded what it kept" eval '[ $partway != 0 ] && old_stays'

for odd in link folder fifo dangling; do
  upproject "$U"; rm "$U/$RUNREL"; echo outside > "$W/victim"
  case "$odd" in link) ln -s "$W/victim" "$U/$RUNREL" ;; folder) mkdir "$U/$RUNREL" ;; fifo) mkfifo "$U/$RUNREL" ;; dangling) ln -s "$W/nowhere" "$U/$RUNREL" ;; esac
  OUT="$(timeout 20 bash "$UI" status --project "$U" 2>&1)"; CODE=$?
  check "status finishes and reports a $odd where a file should be" eval '[ $CODE = 1 ] && grep -qF "blocked  $RUNREL" <<<"$OUT"'
  uun
  check "uninstall finishes, keeps a $odd and removes the rest" eval '[ $CODE = 0 ] && grep -qF "kept your $RUNREL" <<<"$OUT" && { [ -e "$U/$RUNREL" ] || [ -L "$U/$RUNREL" ]; } && [ ! -e "$U/$SPY" ] && grep -qx outside "$W/victim"'
done

UF3="$W/upfactory3"; cp -a "$UF" "$UF3"
for f in "${OWNED[@]}"; do echo '# later' >> "$(capsrc "$UF3" "$f")"; done
ZERO="$(printf '%064d' 0)"
UFD="$W/upfactorydrop"; cp -a "$UF" "$UFD"; rm "$UFD/capabilities/active-security/project/$SPY"
dropped() { ${BOUND[@]+"${BOUND[@]}"} bash "$UFD/capabilities/active-security/install.sh" "$1" --project "$U"; }
now_current() { cp "$UC/project/$SPY" "$U/$SPY"; }
for op in install uninstall stop-install stop-force; do
  upproject "$U"; echo mine >> "$U/$SPY"; uun
  printf '%s  %s\n' "$ZERO" ../escape "$ZERO" /etc/hostname >> "$U/$REC"
  case "$op" in
    stop-*) fail_at_run cp; force=(); [ "$op" = stop-install ] || force=(--force)
      PATH="$W/failing:$PATH" dropped install ${force[@]+"${force[@]}"} >/dev/null 2>&1; rm "$W/failing/cp" ;;
    *) dropped "$op" >/dev/null 2>&1 ;;
  esac
  check "a $op from a factory without the kept file carries its mark and no odd path" eval 'grep -qxF "$ZERO  $SPY" "$U/$REC" && ! grep -qE "escape|hostname" "$U/$REC"'
  now_current; uun
  check "after that $op, the kept file is still not removed" test -f "$U/$SPY"
done
later() { ${BOUND[@]+"${BOUND[@]}"} bash "$UF3/capabilities/active-security/install.sh" install --project "$U"; }
upproject "$U"; echo mine >> "$U/$SPY"; uun; now_current; echo junk >> "$U/$REC"; fail_at_run cp
PATH="$W/failing:$PATH" upinstall "$U" --force; partway=$CODE; rm "$W/failing/cp"; later >/dev/null 2>&1
check "a stopped --force with an unusable record keeps the mark of a file it did not reach" eval '[ $partway != 0 ] && cmp -s "$UC/project/$SPY" "$U/$SPY"'
for force in "" --force; do
  upproject "$U"; echo mine >> "$U/$RUNREL"; uun; [ -n "$force" ] || rm "$U/$RUNREL"; fail_at_run chmod
  PATH="$W/failing:$PATH" upinstall "$U" $force; partway=$CODE; rm "$W/failing/chmod"
  OUT="$(later 2>&1)"; CODE=$?
  check "a file written by a stopped install ${force:-over a deleted kept file} is not marked as the owner's" eval '[ $partway != 0 ] && [ $CODE = 0 ] && ! grep -q "kept your .github" <<<"$OUT"'
done
damage() {
  case "$1" in
    bom) printf '\357\273\277' | cat - "$U/$REC" > "$W/dmg" ;;
    utf16) iconv -f UTF-8 -t UTF-16 "$U/$REC" > "$W/dmg" 2>/dev/null || return 0 ;;
    nul) sed 's/^0/\x000/' "$U/$REC" > "$W/dmg" ;;
    empty) : > "$W/dmg" ;;
    blank) printf '\n\r\n' > "$W/dmg" ;;
    cr) printf '\r' > "$W/dmg" ;;
    cut) head -c -5 "$U/$REC" > "$W/dmg" ;;
  esac
  cp "$W/dmg" "$U/$REC"
}
crlf() { awk '{ print $0 "\r" }' "$U/$REC" > "$W/crlf" && cp "$W/crlf" "$U/$REC"; }
upproject "$U"; echo mine >> "$U/$RUNREL"; uun; cp "$(upsrc "$RUNREL")" "$U/$RUNREL"; crlf; crlf; upinstall "$U"; installed=$CODE; crlf; uun
check "a record with CRLF line endings keeps its marks" eval '[ $installed = 0 ] && grep -qF "kept your $RUNREL" <<<"$OUT" && [ -f "$U/$RUNREL" ]'
upproject "$U"; upinstall "$U"; crlf; uun
check "a record with CRLF line endings is otherwise usable" eval '[ ! -e "$U/.github" ] && [ ! -e "$U/.armature" ]'
upproject "$U"; upinstall "$U"; echo junk >> "$U/$REC"; uun
check "uninstall with an unusable record removes no file for matching the factory, and says why" eval '[ $CODE = 0 ] && [ -f "$U/$RUNREL" ] && grep -qF "$REC is not a readable plain file" <<<"$OUT" && grep -qF "kept your $RUNREL" <<<"$OUT"'
check "that message names --force" grep -q -- "none is removed.*--force" <<<"$OUT"
upproject "$U"; upinstall "$U"; echo junk >> "$U/$REC"; bash "$UI" uninstall --project "$U" --force >/dev/null 2>&1
check "uninstall --force removes those unchanged files" test ! -e "$U/$RUNREL"
DOC=docs/active-security.md
kept_doc() { upproject "$U"; echo mine >> "$U/$DOC"; cp "$UC/seed/$SCOPEREL" "$U/$SCOPEREL"; uun; }
doc_back() { cp "$(upsrc "$DOC")" "$U/$DOC"; }
doc_stays() { cmp -s "$(upsrc "$DOC")" "$U/$DOC"; }
BINDS=0; ! permissions_bind "$W" || BINDS=1
[ "$BINDS" = 1 ] || echo "skip the permission cases: no user here whom file permissions bind"
as_bound() { hand_over "$U"; BOUND=(${UNPRIV[@]+"${UNPRIV[@]}"}); }
blind() { as_bound; chmod "${2:-600}" "$1"; }
sighted() { chmod u=rwX,go=rX "$1"; BOUND=(); take_back "$U"; }
record_lines() { LC_ALL=C sed $'s/\r*$//' "$U/$REC"; }
mark_read() { [ -f "$U/$REC" ] && LC_ALL=C grep -a -qxF -- "$ZERO  $1" <(record_lines); }
lost_then_dropped() { upproject "$U"; echo mine >> "$U/$SPY"; uun; damage empty; dropped install >/dev/null 2>&1; }
lost_then_dropped; uun
check "an edited file whose mark was lost survives an uninstall" eval '[ $CODE = 0 ] && grep -qx mine "$U/$SPY" && grep -qF "kept your $SPY" <<<"$OUT"'
lost_then_dropped; now_current; uun
check "a file put back to published content after its mark was lost is removed" eval '[ $CODE = 0 ] && [ ! -e "$U/$SPY" ]'
upproject "$U"; now_current; damage empty; upinstall "$U"
check "an install over an unusable record marks a shipped file that matches the factory" mark_read "$SPY"
upproject "$U"; echo mine >> "$U/$SPY"; damage empty; dropped install >/dev/null 2>&1
check "but not a file the running factory version does not ship" eval '[ -s "$U/$REC" ] && ! mark_read "$SPY"'
upproject "$U"; echo mine >> "$U/$SCOPEREL"; echo mine >> "$U/$RUNREL"; uun; damage empty; upinstall "$U"; cp "$UC/seed/$SCOPEREL" "$U/$SCOPEREL"; uun
check "a seed file whose mark was lost stays after an install and a later uninstall" test -f "$U/$SCOPEREL"
for how in bom utf16 nul empty blank cr cut; do
  kept_doc; doc_back; damage "$how"; upinstall "$U"; installed=$CODE; said="$OUT"; later >/dev/null 2>&1
  check "install over a $how hash record marks a matching file as the owner's" eval '[ $installed = 0 ] && doc_stays'
  check "but not a file it wrote over a $how record" cmp -s "$(capsrc "$UF3" "$RUNREL")" "$U/$RUNREL"
done
check "install says why it ignores the record" grep -qF "ignoring the hash record: $REC is not" <<<"$said"
kept_doc; damage bom; upinstall "$U" --force
check "--force over such a record says it replaces the differing files" eval 'grep -qF "so --force replaces differing files, never $SCOPEREL" <<<"$OUT" && ! grep -qF "differing files are kept" <<<"$OUT"'
kept_doc; damage bom; upinstall "$U"; doc_back; later >/dev/null 2>&1
check "install over a damaged record keeps the mark of a differing file" doc_stays
for force in "" --force; do
  kept_doc; doc_back; damage bom; fail_at_run cp
  PATH="$W/failing:$PATH" upinstall "$U" $force; partway=$CODE; rm "$W/failing/cp"; later >/dev/null 2>&1
  check "a stopped install $force over a damaged record keeps the mark of a matching file" eval '[ $partway != 0 ] && doc_stays'
done
for op in install uninstall; do
  upproject "$U"; ln -s "$W" "$U/x"; echo outside > "$W/victim"
  printf '%s  %s\n' "$ZERO" x/victim "$ZERO" x/missing >> "$U/$REC"; bash "$UI" "$op" --project "$U" >/dev/null 2>&1
  check "$op keeps marks behind a link whether or not the outside file exists" eval 'grep -qxF "$ZERO  x/victim" "$U/$REC" && grep -qxF "$ZERO  x/missing" "$U/$REC"'
  rm "$U/x"
done
kept_doc; echo note > "$U/n.md"; printf '%s  n.md\n\0\n' "$ZERO" >> "$U/$REC"; upinstall "$U"
check "a NUL byte in the record does not lose the mark of an unlisted file" grep -qxF "$ZERO  n.md" "$U/$REC"
for how in empty blank cr cut; do
  kept_doc; doc_back; damage "$how"; uun
  check "a plain uninstall over a $how hash record keeps a file an uninstall kept" eval '[ $CODE = 0 ] && doc_stays && grep -qF "kept your $DOC" <<<"$OUT"'
done
never_empty() { [ ! -e "$U/$REC" ] || [ -s "$U/$REC" ]; }
rm -rf "$U"; mkdir -p "$U"; stopped cp .github/active-security/findings.py upinstall "$U"
check "an install that stops at its first file writes no empty record" eval '[ $CODE != 0 ] && never_empty'
upinstall "$U"; uun
check "and the next install and uninstall leave no trace" eval '[ -z "$(ls -A "$U")" ]'
rm -rf "$U"; mkdir -p "$U"; for f in "${OWNED[@]}"; do mkdir -p "$(dirname "$U/$f")"; echo mine > "$U/$f"; done; upinstall "$U"
check "an install that keeps every owned file writes no empty record" eval '[ $CODE = 1 ] && never_empty'
cp "$W/list.shipped" "$LIST"
for tool in sed grep awk; do
  at="$REC"; [ "$tool" = sed ] || at='fd/*'
  kept_doc; doc_back; fail_at_run "$tool" "$at" '[ "${LC_ALL-}" = C ] ||'
  LC_ALL=C.UTF-8 PATH="$W/failing:$PATH" uun
  check "a $tool that reads the record only as bytes keeps the mark" eval '[ $CODE = 0 ] && doc_stays'
  upproject "$U"; LC_ALL=C.UTF-8 PATH="$W/failing:$PATH" upinstall "$U"; rm "$W/failing/$tool"
  check "a $tool that reads the record only as bytes still upgrades unedited files" eval '[ $CODE = 0 ] && is_new "$U" "$RUNREL"'
done
kept_doc; doc_back; fail_at_run sed "$REC"; PATH="$W/failing:$PATH" upinstall "$U"; said="$OUT"; rm "$W/failing/sed"; uun
check "a record that fails to read is unusable, so the matching file stays" eval 'grep -qF "ignoring the hash record" <<<"$said" && doc_stays'
ctl="$W/e"$'\e'"x"
OUT="$(bash "$UI" status --project "$ctl" 2>&1)"
check "a refusal that names a missing project prints no control characters" eval 'grep -qF "project folder not found" <<<"$OUT" && no_ctrl <<<"$OUT"'
rm -rf "$ctl"; mkdir -p "$ctl"
cd() { case "$*" in *$'\e'*) echo "bash: cd: $*: Permission denied" >&2; return 1 ;; esac; builtin cd "$@"; }
export -f cd; OUT="$(bash "$UI" status --project "$ctl" 2>&1)"; CODE=$?; unset -f cd
check "a project folder that cannot be entered is named without control characters" eval '[ $CODE = 2 ] && grep -qF "project folder cannot be entered" <<<"$OUT" && no_ctrl <<<"$OUT"'
mkdir -p "$W/cdp/here/proj" "$W/cdp/other/proj"
(cd "$W/cdp/here" && CDPATH="$W/cdp/other" bash "$UI" install --project proj >/dev/null 2>&1)
check "an exported CDPATH does not move a relative --project elsewhere" eval '[ -f "$W/cdp/here/proj/$RUNREL" ] && [ -z "$(ls -A "$W/cdp/other/proj")" ]'
ln -s "$W" "$ctl/.github"; OUT="$(bash "$UI" install --project "$ctl" 2>&1)"
check "a refusal that names a path in the project prints none" eval 'grep -qF "symbolic link" <<<"$OUT" && no_ctrl <<<"$OUT"'
upproject "$ctl"; upinstall "$ctl"; check "install prints none either" no_ctrl <<<"$OUT"
CF="$W/f"$'\e'"y"; mkdir -p "$CF/scripts"; cp -a "$UF/capabilities" "$CF/capabilities"
: > "$CF/capabilities/active-security/project/docs/n"$'\e'"m"
rm -rf "$ctl"; mkdir -p "$ctl"
for c in install status; do
  OUT="$(bash "$CF/capabilities/active-security/install.sh" $c --project "$ctl" 2>&1)"
  check "$c from a factory with control characters in its names prints none" eval '[ -n "$OUT" ] && no_ctrl <<<"$OUT"'
done
echo mine >> "$ctl/$RUNREL"; OUT="$(bash "$CF/capabilities/active-security/install.sh" install --project "$ctl" 2>&1)"
check "the advice after a kept file prints none" eval 'grep -qF -- "-- --force" <<<"$OUT" && no_ctrl <<<"$OUT"'
rm -rf "$ctl"

old_kept() { upproject "$U"; echo mine >> "$U/$RUNREL"; uun; old_back; }
echo "$(sha256sum < "$OLD/$RUNREL" | cut -d' ' -f1)  $RUNREL" >> "$LIST"
for odd in file dangling; do
  kept_doc; doc_back; rm -rf "$U/.armature"
  case "$odd" in file) echo x > "$U/.armature" ;; dangling) ln -s "$W/nowhere" "$U/.armature" ;; esac
  uun
  check "uninstall with a $odd as .armature removes nothing it may have kept" eval '[ $CODE = 2 ] && doc_stays'
done
old_kept; mv "$U/.github" "$W/away"; ln -s "$W/nowhere" "$U/.github"; uun; rm "$U/.github"; mv "$W/away" "$U/.github"; uun
check "a kept file behind a link that leads nowhere for one uninstall stays kept" old_stays
if [ "$BINDS" = 1 ]; then
  upproject "$U"; echo mine >> "$U/$SPY"; uun; now_current; rm -rf "$W/pre"; cp -a "$U" "$W/pre"
  locked_run() {
    rm -rf "$U"; cp -a "$W/pre" "$U"; before="$(tree_of "$U")"; blind "$U/$1" "$2"
    OUT="$("${@:3}" 2>&1)"; CODE=$?; sighted "$U/$1"
  }
  forced() { ${BOUND[@]+"${BOUND[@]}"} bash "$UI" "$1" --project "$U" --force; }
  stopped_clean() { [ $CODE = 2 ] && [ "$(tree_of "$U")" = "$before" ] && grep -qF "nothing changed: give yourself $1" <<<"$OUT"; }
  opened="read, write and search permission on $U/.armature"
  for state in "$REC 000" "$REC 200" ".armature 000" ".armature 300" ".armature 400" ".armature 500" ".armature 600"; do
    read -r at mode <<<"$state"
    case "$at" in "$REC") want="read permission on $U/$REC" ;; *) want="$opened" ;; esac
    for op in install uninstall; do
      locked_run "$at" "$mode" dropped "$op"
      check "$op without --force and $at at mode $mode stops before changing anything and names the permission" stopped_clean "$want"
      locked_run "$at" "$mode" forced "$op"
      if [ "$at" = "$REC" ] || [ "$mode" = 300 ]; then
        check "$op --force completes with $at at mode $mode" eval '[ $CODE = 0 ] && { [ $op = uninstall ] && [ ! -e "$U/$RUNREL" ] || is_new "$U" "$RUNREL"; }'
      else
        check "$op --force with $at at mode $mode cannot write the record, so it stops before changing anything" stopped_clean "$want"
      fi
    done
  done
  for force in "" --force; do
    rm -rf "$U"; mkdir -p "$U"; blind "$U" 500; upinstall "$U" $force; sighted "$U"
    check "a first install $force into a folder it cannot write stops before writing" eval '[ $CODE = 2 ] && [ -z "$(ls -A "$U")" ] && grep -qF "give yourself write permission on $U" <<<"$OUT"'
  done
  rm -rf "$U"; mkdir -p "$U"; as_bound; upinstall "$U"; BOUND=(); take_back "$U"
  check "a first install by that user still works" eval '[ $CODE = 0 ] && [ -s "$U/$REC" ]'
  kept_doc; doc_back; rm -rf "$W/outer"; mkdir -p "$W/outer"; cp -a "$U" "$W/outer/p"; hand_over "$W/outer"
  outer() { OUT="$(cd "$W/outer/p" && chmod 600 "$W/outer" && ${UNPRIV[@]+"${UNPRIV[@]}"} bash "$@" --project . 2>&1)"; CODE=$?; chmod 755 "$W/outer"; }
  outer "$UI" uninstall
  check "uninstall of a project under a folder it cannot search removes nothing" eval '[ $CODE = 2 ] && cmp -s "$(upsrc "$DOC")" "$W/outer/p/$DOC" && cmp -s "$U/$REC" "$W/outer/p/$REC" && grep -qF "give yourself search permission on" <<<"$OUT"'
  outer "$UI" status
  check "status under a folder it cannot search calls the files blocked, not missing" eval 'grep -qF "blocked  $RUNREL" <<<"$OUT" && ! grep -qF "missing  " <<<"$OUT"'
  outer "$UCAP" doctor
  check "doctor under a folder it cannot search does not report a clean project" eval 'grep -qF "cannot be ruled out: give yourself search permission on" <<<"$OUT" && ! grep -qF " 0 warnings" <<<"$OUT"'
  take_back "$W/outer"
  for dir in .github .github/active-security; do
    old_kept; blind "$U/$dir"; said="$(${BOUND[@]+"${BOUND[@]}"} bash "$UI" status --project "$U" 2>&1)"; uun; sighted "$U/$dir"
    check "status calls a file under an unsearchable $dir blocked, not missing" grep -qF "blocked  $RUNREL" <<<"$said"
    check "an uninstall that cannot search $dir says it kept the file there" grep -qF "kept your $RUNREL" <<<"$OUT"
    uun
    check "and the next uninstall still keeps it" old_stays
  done
  upproject "$U"; echo mine >> "$U/$SPY"; uun; now_current; blind "$U/.github/active-security"; dropped uninstall >/dev/null 2>&1; sighted "$U/.github/active-security"; uun
  check "an unlisted mark survives an uninstall that cannot search the file's folder" test -f "$U/$SPY"
  upproject "$U"; echo mine >> "$U/$SCOPEREL"; uun; blind "$U/docs/plan"; upinstall "$U"; sighted "$U/docs/plan"
  check "an install that cannot search a kept seed file's folder keeps its mark" eval 'grep -qF "kept your $SCOPEREL" <<<"$OUT" && grep -qxF "$ZERO  $SCOPEREL" "$U/$REC"'
fi
cp "$W/list.shipped" "$LIST"

seed_rng "$RANDOM"
sorts_before() { local LC_ALL=C; [[ "$1" < "$2" ]]; }
rec_usable() { [ -f "$U/$REC" ] && [ -s "$U/$REC" ] && [ "$(tail -c1 "$U/$REC" | wc -l)" -eq 1 ] && ! LC_ALL=C grep -a -qvE '^[0-9a-f]{64}  [^[:cntrl:]]+$' <(record_lines); }
note_record() {
  local f; readable=(); was_fit=1; was_lines=""
  for f in "${!kept[@]}"; do ! mark_read "$f" || readable+=("$f"); done
  [ ! -e "$U/$REC" ] || { if rec_usable; then was_lines="$(record_lines)"; else was_fit=0; fi; }
}
published() {
  local cap="$2/capabilities/active-security" now
  now="$(capsrc "$2" "$1")"
  [ -f "$now" ] && { [ "$(sha256sum < "$now")" = "${kept[$1]}" ] || grep -qxF "${kept[$1]%% *}  $1" "$cap/released.sha256"; }
}
shipped() { published "$1" "$UF" || published "$1" "$UF3" || [ "$(sha256sum < "$OLD/$1")" = "${kept[$1]}" ]; }
excused() {
  [ "$was_fit" = 1 ] && [ -n "${lost[$1]:-}" ] || return 1
  if [ "$1" = "$SCOPEREL" ]; then
    [ "${lost[$1]}" = open ] && [ "${kept[$1]}" = "$(sha256sum < "$2/capabilities/active-security/seed/$1")" ]
  else published "$1" "$2" || { grep -qxF -- "${kept[$1]%% *}  $1" <<<"$was_lines" && shipped "$1"; }; fi
}
after_step() {
  case "$1" in damage|junk|crlf) ;; *) return 0 ;; esac
  local f; for f in ${readable[@]+"${readable[@]}"}; do mark_read "$f" || lost[$f]=1; done
  [ "$was_fit" = 1 ] || [ -z "${lost[$SCOPEREL]:-}" ] || ! rec_usable || lost[$SCOPEREL]=open
}
find_marks() {
  local f; for f in "${!lost[@]}"; do ! mark_read "$f" || unset "lost[$f]"; done
  [ -z "${lost[$SCOPEREL]:-}" ] || rec_usable || lost[$SCOPEREL]=1
}
note_kept() { kept[$1]="$(sha256sum < "$U/$1")"; unset "lost[$1]"; }
declare -A kept=() lost=(); upproject "$U"; echo mine >> "$U/$SPY"; uun; note_kept "$SPY"
note_record; crlf; after_step crlf
check "the model keeps protecting a file whose mark a CRLF record still holds" eval '[ "${readable[*]}" = "$SPY" ] && [ -z "${lost[$SPY]:-}" ]'
note_record; damage empty; after_step damage; noted="${lost[$SPY]:-}"; dropped install >/dev/null 2>&1; find_marks
now_current; upinstall "$U"; note_kept "$SPY"; lost[$SPY]=1; note_record
check "the model excuses content a usable record held, though the running version never published it" eval '! published "$SPY" "$UF3" && excused "$SPY" "$UF3"'
damage empty; note_record
check "the model excuses nothing while the record is unusable" eval '! excused "$SPY" "$UF"'
upinstall "$U"; find_marks
check "the model protects the file again once the record marks it" eval '[ -n "$noted" ] && [ -z "${lost[$SPY]:-}" ]'
lost[$SPY]=1; note_kept "$SPY"
check "the model protects the file again once an uninstall reports it as kept" test -z "${lost[$SPY]:-}"
echo "older release of $SPY" > "$U/$SPY"; note_kept "$SPY"
check "the model counts a listed release as published only for a version that ships the file" eval 'published "$SPY" "$UF3" && ! published "$SPY" "$UFD"'
add_junk() { echo junk >> "$U/$REC"; }
step() { note_record; "${@:2}"; after_step "$1"; find_marks; note_record; }
unmarked() { printf '%s  %s\n' "$ZERO" "$RUNREL" > "$U/$REC"; }
seed_kept() { upproject "$U"; echo mine >> "$U/$SCOPEREL"; echo mine >> "$U/$RUNREL"; uun; cp "$UC/seed/$SCOPEREL" "$U/$SCOPEREL"; note_kept "$SCOPEREL"; }
opened=0
seed_kept; step damage damage cut; step crlf crlf; ! excused "$SCOPEREL" "$UF" || opened=1
seed_kept; step junk add_junk; step crlf crlf; step damage damage cut; step damage damage cut; step junk add_junk; ! excused "$SCOPEREL" "$UF" || opened=$((opened+1))
check "the model excuses a seed once a damage, junk or crlf step makes an unusable record usable without its mark" test "$opened" = 2
seed_kept; step damage damage empty; step install unmarked; step crlf crlf; by_install=0; ! excused "$SCOPEREL" "$UF" || by_install=1
seed_kept; step damage damage cut; step crlf crlf; step damage damage empty; step install unmarked
check "the model excuses no seed for what an install wrote, nor anything but the shipped placeholder" eval '[ $by_install = 0 ] && ! excused "$SCOPEREL" "$UF" && seed_kept && step damage damage cut && step crlf crlf && ! (kept[$SCOPEREL]=other; excused "$SCOPEREL" "$UF")'
upproject "$U"; echo mine >> "$U/$SPY"; note_kept "$SPY"; lost[$SPY]=1; printf '%s  %s\n' "${kept[$SPY]%% *}" "$SPY" > "$U/$REC"; note_record
check "the model excuses no edit because a usable record holds its hash" eval '! excused "$SPY" "$UF3"'
unset kept lost
held=0; reported=0; CASES=30
PATHS=("${OWNED[@]}" "$SCOPEREL")
for ((c = 0; c < CASES; c++)); do
  upproject "$U"; ok=1; ops=""; declare -A kept=() lost=()
  for ((i = 0; i < 8; i++)); do
    pick install stop-install force stop-force uninstall stop-uninstall edit restore delete junk crlf damage; op="$PICK"
    [ "$i" != 0 ] || { echo mine >> "$U/$RUNREL"; echo mine >> "$U/$SPY"; op=uninstall; }
    pick "$UF" "$UF3" "$UFD"; from="$PICK"; inst="$from/capabilities/active-security/install.sh"
    pick "${PATHS[@]}"; at="$PICK"; [ $((RANDOM % 2)) = 0 ] || { pick "$RUNREL" "$SPY"; at="$PICK"; }
    [ "$i" != 1 ] || [ $((c % 4)) -ge 2 ] || { op=putback; at="$RUNREL"; }
    ops="$ops $op"; OUT=""; hide=""
    pick "" "" "" .armature .github .github/active-security docs/plan "$REC"; lock="$PICK"
    case "$lock" in .armature) pick 000 300 400 500 600 ;; "$REC") pick 000 200 ;; *) PICK=600 ;; esac
    case "$op" in *install|*force) [ "$BINDS" = 0 ] || [ ! -e "$U/$lock" ] || hide="$lock" ;; esac
    [ -z "$hide" ] || { blind "$U/$hide" "$PICK"; ops="$ops@$hide:$PICK"; }
    note_record
    case "$op" in
      install) OUT="$(${BOUND[@]+"${BOUND[@]}"} bash "$inst" install --project "$U" 2>&1)" ;;
      stop-install) pick cp chmod; OUT="$(stopped "$PICK" "$at" ${BOUND[@]+"${BOUND[@]}"} bash "$inst" install --project "$U" 2>&1)" ;;
      force) OUT="$(${BOUND[@]+"${BOUND[@]}"} bash "$inst" install --project "$U" --force 2>&1)" ;;
      stop-force) pick cp chmod; OUT="$(stopped "$PICK" "$at" ${BOUND[@]+"${BOUND[@]}"} bash "$inst" install --project "$U" --force 2>&1)" ;;
      delete) rm -f "$U/$at"; unset "kept[$at]" ;;
      crlf) [ ! -f "$U/$REC" ] || crlf ;;
      damage) pick bom utf16 nul empty cr cut; [ ! -f "$U/$REC" ] || damage "$PICK" ;;
      uninstall) OUT="$(${BOUND[@]+"${BOUND[@]}"} bash "$inst" uninstall --project "$U" 2>&1)" ;;
      stop-uninstall) OUT="$(stopped rm "$at" ${BOUND[@]+"${BOUND[@]}"} bash "$inst" uninstall --project "$U" 2>&1)" ;;
      junk) [ ! -d "$U/.armature" ] || add_junk ;;
      edit|restore|putback)
        mkdir -p "$(dirname "$U/$at")"
        if [ "$op" = edit ]; then echo "$RANDOM" >> "$U/$at"
        else
          pick old current older; [ "$op" != putback ] || PICK=current; case "$PICK" in
            old) [ ! -f "$OLD/$at" ] || cp "$OLD/$at" "$U/$at" ;;
            current) if [ "$at" = "$SCOPEREL" ]; then cp "$from/capabilities/active-security/seed/$at" "$U/$at"; else src="$(capsrc "$from" "$at")"; [ ! -f "$src" ] || cp "$src" "$U/$at"; fi ;;
            older) echo "older release of $at" > "$U/$at" ;;
          esac
        fi
        [ -z "${kept[$at]:-}" ] || [ ! -f "$U/$at" ] || kept[$at]="$(sha256sum < "$U/$at")" ;;
    esac
    [ -z "$hide" ] || sighted "${U:?}/$hide"
    case "$op" in *force)
      [ "$hide" != "$REC" ] || [[ "$OUT" == *"nothing changed"* ]] || kept=()
      for f in "${!kept[@]}"; do
        [[ "$OUT" != *"nothing changed"* ]] && [ "$f" != "$SCOPEREL" ] && [ -f "$(capsrc "$from" "$f")" ] || continue
        if [[ "$OUT" == *"next steps"* ]] || sorts_before "$f" "$at" || [ "$(sha256sum < "$U/$f")" != "${kept[$f]}" ]; then unset "kept[$f]"; fi
      done ;;
    esac
    after_step "$op"
    for f in "${!kept[@]}"; do
      [ -f "$U/$f" ] && [ "$(sha256sum < "$U/$f")" = "${kept[$f]}" ] && continue
      if excused "$f" "$from"; then unset "kept[$f]"; else ok=0; fi
    done
    case "$op" in *uninstall)
      while IFS= read -r f; do [ ! -f "$U/$f" ] || note_kept "$f"; reported=$((reported+1)); done < <(sed -n 's/^active-security: kept your \([^;]*\);.*/\1/p' <<<"$OUT") ;;
    esac
    find_marks
  done
  unset kept lost
  if [ "$ok" = 1 ]; then held=$((held+1)); else echo "  seed ${PROP_SEED:-shown above}, case $c:$ops"; fi
done
check "property: a file an uninstall reported as kept is never replaced or removed without --force ($held of $CASES, $reported reports)" eval '[ $held = $CASES ] && [ $reported -ge $CASES ]'

check "the root installer and the shared helper choose the sha256 tool alike" eval 'snip="$(sed -n "/^if command -v sha256sum/,/^hash_of()/p" "$ROOT/install.sh")"; for p in "$PATH" "$nb"; do [ "$(PATH="$p" bash -c "$snip"$'\''\nhash_of "$1"'\'' _ "$SBX")" = "$(sha256sum < "$SBX" | cut -d" " -f1)" ] || exit 1; done'

M="$ROOT/plugins/.claude-plugin/marketplace.json"
check "the marketplace lists each plugin folder with a matching plugin.json name" bash -c "for p in \$(jq -r '.plugins[].name' '$M'); do s=\$(jq -r --arg p \"\$p\" '.plugins[] | select(.name == \$p) | .source' '$M'); [ \"\$(jq -r .name '$ROOT/plugins/'\"\$s\"'/.claude-plugin/plugin.json')\" = \"\$p\" ] || exit 1; done"
check "every plugin skill names its own folder" bash -c "for f in '$ROOT'/plugins/*/skills/*/SKILL.md; do d=\$(basename \"\$(dirname \"\$f\")\"); grep -qx \"name: \$d\" \"\$f\" || exit 1; done"
check "the active-scan skill forbids editing the scope" grep -q 'Never edit `docs/plan/scope.toml` yourself' "$ROOT/plugins/armature-active-security/skills/active-scan/SKILL.md"
if command -v claude >/dev/null 2>&1; then
  check "claude plugin validate passes for the marketplace" bash -c "claude plugin validate '$ROOT/plugins' >/dev/null 2>&1"
fi

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
