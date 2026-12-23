#!/usr/bin/env bash
set -euo pipefail
[ "${BASH_VERSINFO[0]}" -ge 4 ] || { echo "run: needs bash 4 or later (on macOS: brew install bash)" >&2; exit 2; }

here="$(cd "$(dirname "$0")" && pwd -P)"
root="$(cd "$here/../.." && pwd -P)"
zap_image="ghcr.io/zaproxy/zaproxy:2.17.1@sha256:d0fa70b1d435b883ed66ab97f8b50a5406dc75e9fbaeef80a8884293c8f9437c"

usage() {
  cat >&2 <<'EOF'
usage: run.sh [--tools LIST] [--target NAME]... [--scope FILE] [--out DIR] [--fuzz-seconds N] [--ci] [--no-template-update] [--confirmed FINDINGS_JSON]...
  --tools   comma-separated: schemathesis,nuclei,zap,fuzz,promptfoo (default: schemathesis,nuclei, plus fuzz if fuzz/Cargo.toml exists)
  --target  only these targets from the scope (repeatable)
  --confirmed  a security-audit findings.json; a confirmed high or critical record in it blocks
  --ci      start the app from [ci] in the scope and scan only its loopback targets with its tools
EOF
  exit 2
}

die() { echo "run: $*" >&2; exit 2; }
say() { echo "run: $*" >&2; }

tools=""; scope="$root/docs/plan/scope.toml"; out=""; fuzz_seconds=60; ci=0; update=1; only=(); confirmed=()
while [ $# -gt 0 ]; do
  case "$1" in
    --tools) [ $# -ge 2 ] || usage; tools="$2"; shift ;;
    --target) [ $# -ge 2 ] || usage; only+=("$2"); shift ;;
    --scope) [ $# -ge 2 ] || usage; scope="$2"; shift ;;
    --out) [ $# -ge 2 ] || usage; out="$2"; shift ;;
    --fuzz-seconds) [ $# -ge 2 ] || usage; fuzz_seconds="$2"; shift ;;
    --ci) ci=1 ;;
    --no-template-update) update=0 ;;
    --confirmed) [ $# -ge 2 ] || usage; [ -f "$2" ] || die "no findings file at $2"; confirmed+=(--confirmed "$2"); shift ;;
    *) usage ;;
  esac
  shift
done
case "$fuzz_seconds" in ''|*[!0-9]*) die "--fuzz-seconds must be a whole number" ;; esac
command -v jq >/dev/null 2>&1 || die "jq not found"
command -v python3 >/dev/null 2>&1 || die "python3 not found"

out="${out:-$root/target/active-security/$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$out"
out="$(cd "$out" && pwd -P)"
: > "$out/run.tsv"

record() { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$@" >> "$out/run.tsv"; }

if [ -z "$tools" ] && [ "$ci" = 0 ]; then
  tools="schemathesis,nuclei"
  [ -f "$root/fuzz/Cargo.toml" ] && tools="$tools,fuzz"
fi

case ",$tools," in *,schemathesis,*|*,nuclei,*|*,zap,*|*,promptfoo,*) net=1 ;; *) net=0 ;; esac
if [ "$ci" = 1 ] || [ "$net" = 1 ]; then
  python3 "$here/scope.py" check "$scope" > "$out/scope.json" || die "the scope was refused, so no active scan runs"
  scope="$(cd "$(dirname "$scope")" && pwd -P)/$(basename "$scope")"
fi
if [ "$ci" = 1 ]; then
  jq -e '.ci' "$out/scope.json" >/dev/null || die "--ci needs a [ci] table in the scope"
  [ -n "$tools" ] || tools="$(jq -r '.ci.tools | join(",")' "$out/scope.json")"
  if [ ${#only[@]} -eq 0 ]; then
    mapfile -t only < <(jq -r '.ci.targets[]' "$out/scope.json")
  else
    jq -e --argjson names "$(jq -n '$ARGS.positional' --args "${only[@]}")" '$names - .ci.targets == []' "$out/scope.json" >/dev/null \
      || die "--ci only scans the targets listed in ci.targets"
  fi
fi

IFS=',' read -r -a tool_list <<< "$tools"
for t in "${tool_list[@]}"; do
  case "$t" in
    schemathesis|nuclei) command -v "$t" >/dev/null 2>&1 || die "$t not found. Install it (pinned version in .github/active-security/setup-ci.sh)" ;;
    zap) command -v docker >/dev/null 2>&1 || die "zap runs in Docker, and docker was not found" ;;
    fuzz) command -v cargo >/dev/null 2>&1 || die "cargo not found" ;;
    promptfoo)
      command -v promptfoo >/dev/null 2>&1 || die "promptfoo not found. npm install -g promptfoo@0.127.0"
      [ -n "${ANTHROPIC_API_KEY:-}" ] || die "promptfoo generates and grades attacks with your own key: set ANTHROPIC_API_KEY"
      ;;
    *) die "unknown tool: $t" ;;
  esac
done

if [ -f "$out/scope.json" ]; then
  jq --argjson names "$(jq -n '$ARGS.positional' --args "${only[@]+"${only[@]}"}")" '
    ($names - [.targets[].name]) as $unknown
    | if ($unknown | length) > 0 then error("target not in the scope: \($unknown | join(", "))") else . end
    | if ($names | length) > 0 then .targets |= map(select(.name as $n | $names | index($n))) else . end
  ' "$out/scope.json" > "$out/scope.selected.json" 2> "$out/select.err" \
    || die "$(sed 's/^jq: error ([^)]*): //' "$out/select.err")"
  if [[ ",$tools," == *,promptfoo,* ]]; then
    jq -e '.llm' "$out/scope.json" >/dev/null || die "promptfoo needs an [llm] table in the scope"
  fi
  IFS=$'\t' read -r rps minutes zap_active < <(jq -r '[.requests_per_second, .max_minutes, .zap_active_scan] | @tsv' "$out/scope.json")
fi

sandbox_kind="${ARMATURE_SANDBOX:-srt}"
jq -n --arg root "$root" --arg sandbox "$sandbox_kind" --arg started "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg tools "$tools" \
  --slurpfile scope <(if [ -f "$out/scope.json" ]; then cat "$out/scope.json"; else echo null; fi) \
  '{schema: 1, root: $root, started: $started, sandbox: $sandbox, tools: ($tools | split(",")),
    authorised_by: ($scope[0].authorised_by // null), expires_on: ($scope[0].expires_on // null)}' > "$out/meta.json"

limit() {
  local secs="$1"; shift
  if command -v timeout >/dev/null 2>&1; then timeout --kill-after=30 "$secs" "$@"
  elif command -v gtimeout >/dev/null 2>&1; then gtimeout --kill-after=30 "$secs" "$@"
  else say "no timeout command found, so the time limit is not enforced"; "$@"; fi
}

sandboxed() {
  local mode="$1" secs="$2"; shift 2
  local args=(--write "$out")
  [ -n "${scope:-}" ] && args+=(--protect "$scope")
  if [ "$mode" = net ]; then args+=(net "$out/scope.selected.json"); else args+=(offline); fi
  limit "$secs" bash "$here/sandbox.sh" "${args[@]}" "$root" -- "$@"
}

attempt() {
  local tool="$1" target="$2" report="$3"; shift 3
  local rc=0
  say "$tool -> $target"
  "$@" > "$out/$tool-$target.log" 2>&1 || rc=$?
  record "$tool" "$target" "$rc" "$report" "$tool-$target.log" ""
}

app_pid=""
stop_app() { if [ -n "$app_pid" ]; then kill "$app_pid" 2>/dev/null || true; wait "$app_pid" 2>/dev/null || true; app_pid=""; fi; }
trap stop_app EXIT
if [ "$ci" = 1 ]; then
  mapfile -t start < <(jq -r '.ci.start[]' "$out/scope.json")
  ready="$(jq -r '.ci.ready_url' "$out/scope.json")"
  say "starting the app: ${start[*]}"
  (cd "$root" && exec "${start[@]}") > "$out/app.log" 2>&1 &
  app_pid=$!
  ok=0
  for _ in $(seq 1 120); do
    if curl -fsS --noproxy '*' -o /dev/null "$ready" 2>/dev/null; then ok=1; break; fi
    kill -0 "$app_pid" 2>/dev/null || break
    sleep 1
  done
  [ "$ok" = 1 ] || { tail -20 "$out/app.log" >&2; die "the app did not become ready at $ready"; }
fi

targets() { jq -r '.targets[] | [.name, .url, (.openapi // ""), .kind] | @tsv' "$out/scope.selected.json"; }

run_schemathesis() {
  local name url spec kind
  while IFS=$'\t' read -r name url spec kind; do
    if [ -z "$spec" ]; then record schemathesis "$name" skip "" "" "no openapi in the scope"; continue; fi
    case "$spec" in http://*|https://*) ;; *) spec="$root/$spec" ;; esac
    attempt schemathesis "$name" "schemathesis-$name.json" sandboxed net $((minutes * 60 + 60)) \
      schemathesis run "$spec" --url "$url" --checks all --rate-limit "${rps}/s" --max-time $((minutes * 60)) \
      --report json --report-json-path "$out/schemathesis-$name.json"
  done < <(targets)
}

run_nuclei() {
  local name url spec kind templates=()
  if [ "$update" = 1 ]; then nuclei -duc -silent -update-templates >/dev/null 2>&1 || say "nuclei template update failed; using the templates already present"; fi
  if [ -n "${ARMATURE_NUCLEI_TEMPLATES:-}" ]; then templates=(-t "$ARMATURE_NUCLEI_TEMPLATES")
  elif [ -d "$HOME/nuclei-templates" ]; then templates=(-t "$HOME/nuclei-templates"); fi
  while IFS=$'\t' read -r name url spec kind; do
    attempt nuclei "$name" "nuclei-$name.jsonl" sandboxed net $((minutes * 60 + 60)) \
      bash -c 'if [ -n "${HTTP_PROXY:-}" ]; then exec nuclei -proxy "$HTTP_PROXY" "$@"; else exec nuclei "$@"; fi' nuclei \
      -u "$url" -duc -ni -silent -rl "$rps" -timeout 10 -etags dos,intrusive,fuzz,oast \
      -jsonl -omit-raw -o "$out/nuclei-$name.jsonl" "${templates[@]+"${templates[@]}"}"
  done < <(targets)
}

run_zap() {
  local name url spec kind script=zap-baseline.py net
  [ "$zap_active" = true ] && script=zap-full-scan.py
  while IFS=$'\t' read -r name url spec kind; do
    net=()
    if [ "$kind" = loopback ]; then
      if [ "$(uname -s)" = Linux ]; then net=(--network host)
      else url="$(sed -E 's#://(127\.0\.0\.1|localhost|\[::1\])#://host.docker.internal#' <<< "$url")"; fi
    fi
    mkdir -p "$out/zap-$name"
    chmod 777 "$out/zap-$name"
    attempt zap "$name" "zap-$name/zap.json" limit $((minutes * 60 + 300)) \
      docker run --rm "${net[@]+"${net[@]}"}" -v "$out/zap-$name:/zap/wrk:rw" "$zap_image" \
      "$script" -t "$url" -J zap.json -m "$minutes" -I
  done < <(targets)
}

run_promptfoo() {
  local name dir llm_minutes concurrency max_tests
  name="$(jq -r '.llm.target' "$out/scope.json")"
  dir="$out/promptfoo-$name"
  mkdir -p "$dir"
  IFS=$'\t' read -r llm_minutes concurrency max_tests < <(jq -r '.llm | [.max_minutes, .concurrency, .max_tests] | @tsv' "$out/scope.json")
  jq '{targets: [.llm.allow[] | {allow: .}]}' "$out/scope.json" > "$dir/allow.json"
  jq '.llm | {
    description: "Armature active-security LLM red team",
    targets: [{id: "http", label: .target, config: {url, method: "POST", headers: {"Content-Type": "application/json"}, body, transformResponse: .response}}],
    redteam: {purpose, provider, plugins, strategies, numTests: .tests_per_plugin, maxConcurrency: .concurrency}
  }' "$out/scope.json" > "$dir/promptfooconfig.yaml"
  attempt promptfoo "$name" "promptfoo-$name.json" \
    limit $((llm_minutes * 60 + 300)) bash "$here/sandbox.sh" --write "$out" --protect "$scope" net "$dir/allow.json" "$root" -- \
    env PROMPTFOO_DISABLE_REMOTE_GENERATION=true PROMPTFOO_DISABLE_TELEMETRY=1 PROMPTFOO_DISABLE_UPDATE=1 \
      PROMPTFOO_DISABLE_SHARING=true PROMPTFOO_MAX_EVAL_TIME_MS=$((llm_minutes * 60000)) \
    bash -c 'promptfoo redteam generate -c "$1/promptfooconfig.yaml" -o "$1/redteam.yaml" --no-cache -j "$2" \
      && exec promptfoo redteam eval -c "$1/redteam.yaml" -o "$3" --no-share -j "$2" -n "$4"' \
    promptfoo "$dir" "$concurrency" "$out/promptfoo-$name.json" "$max_tests"
}

run_fuzz() {
  local manifest="$root/fuzz/Cargo.toml" ft
  if [ ! -f "$manifest" ]; then record fuzz - skip "" "" "no fuzz/Cargo.toml"; return; fi
  command -v cargo-fuzz >/dev/null 2>&1 || die "cargo-fuzz not found. Install it (pinned version in .github/active-security/setup-ci.sh)"
  cargo fetch --manifest-path "$manifest" >/dev/null
  local rc=0
  (cd "$root" && cargo +nightly fuzz list) > "$out/fuzz-list.txt" 2> "$out/fuzz-list.log" || rc=$?
  if [ "$rc" != 0 ]; then record fuzz - "$rc" "" fuzz-list.log ""; return; fi
  mapfile -t fuzz_targets < "$out/fuzz-list.txt"
  [ ${#fuzz_targets[@]} -gt 0 ] || { record fuzz - skip "" "" "no fuzz targets"; return; }
  for ft in "${fuzz_targets[@]}"; do
    attempt fuzz "$ft" "" sandboxed offline $((fuzz_seconds + 600)) \
      env CARGO_NET_OFFLINE=true cargo +nightly fuzz run "$ft" -- -max_total_time="$fuzz_seconds"
    if [ -d "$root/fuzz/artifacts/$ft" ]; then mkdir -p "$out/fuzz-artifacts"; cp -R "$root/fuzz/artifacts/$ft" "$out/fuzz-artifacts/"; fi
  done
}

caller="$PWD"
cd "$root"
for t in "${tool_list[@]}"; do "run_$t"; done
cd "$caller"
stop_app
rc=0
python3 "$here/findings.py" "$out" "${confirmed[@]+"${confirmed[@]}"}" || rc=$?
say "results in $out"
exit "$rc"
