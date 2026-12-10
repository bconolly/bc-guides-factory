#!/usr/bin/env bash
set -euo pipefail
[ "${BASH_VERSINFO[0]}" -ge 4 ] || { echo "run: needs bash 4 or later (on macOS: brew install bash)" >&2; exit 2; }

here="$(cd "$(dirname "$0")" && pwd -P)"
root="$(cd "$here/../.." && pwd -P)"
zap_image="ghcr.io/zaproxy/zaproxy:2.17.1@sha256:d0fa70b1d435b883ed66ab97f8b50a5406dc75e9fbaeef80a8884293c8f9437c"

usage() {
  cat >&2 <<'EOF'
usage: run.sh [--tools LIST] [--target NAME]... [--scope FILE] [--out DIR] [--fuzz-seconds N] [--ci] [--no-template-update] [--confirmed FINDINGS_JSON]...
  --tools   comma-separated: schemathesis,nuclei,zap,fuzz (default: schemathesis,nuclei, plus fuzz if fuzz/Cargo.toml exists)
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
    -h|--help) usage ;;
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
export ARMATURE_SANDBOX_WRITE="$out${ARMATURE_SANDBOX_WRITE:+:$ARMATURE_SANDBOX_WRITE}"

record() { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$6" >> "$out/run.tsv"; }

net_tools_wanted() { case ",$tools," in *,schemathesis,*|*,nuclei,*|*,zap,*) return 0 ;; esac; return 1; }

if [ -z "$tools" ] && [ "$ci" = 0 ]; then
  tools="schemathesis,nuclei"
  [ -f "$root/fuzz/Cargo.toml" ] && tools="$tools,fuzz"
fi

if [ "$ci" = 1 ] || net_tools_wanted; then
  python3 "$here/scope.py" check "$scope" > "$out/scope.json" || die "the scope was refused, so no active scan runs"
fi
if [ "$ci" = 1 ]; then
  jq -e '.ci' "$out/scope.json" >/dev/null || die "--ci needs a [ci] table in the scope"
  [ -n "$tools" ] || tools="$(jq -r '.ci.tools | join(",")' "$out/scope.json")"
  if [ ${#only[@]} -eq 0 ]; then mapfile -t only < <(jq -r '.ci.targets[]' "$out/scope.json"); fi
  for n in "${only[@]}"; do
    jq -e --arg n "$n" '.ci.targets | index($n)' "$out/scope.json" >/dev/null || die "--ci only scans the targets listed in ci.targets, not $n"
  done
fi

IFS=',' read -r -a tool_list <<< "$tools"
for t in "${tool_list[@]}"; do
  case "$t" in
    schemathesis) command -v schemathesis >/dev/null 2>&1 || die "schemathesis not found. pipx install schemathesis==4.35.3" ;;
    nuclei) command -v nuclei >/dev/null 2>&1 || die "nuclei not found. go install github.com/projectdiscovery/nuclei/v3/cmd/nuclei@v3.11.1" ;;
    zap) command -v docker >/dev/null 2>&1 || die "zap runs in Docker, and docker was not found" ;;
    fuzz) command -v cargo >/dev/null 2>&1 || die "cargo not found" ;;
    *) die "unknown tool: $t" ;;
  esac
done

if [ -f "$out/scope.json" ]; then
  for n in "${only[@]+"${only[@]}"}"; do
    jq -e --arg n "$n" 'any(.targets[]; .name == $n)' "$out/scope.json" >/dev/null || die "target $n is not in the scope"
  done
  names="$(printf '%s\n' "${only[@]+"${only[@]}"}" | jq -R 'select(length > 0)' | jq -s .)"
  jq --argjson names "$names" 'if ($names | length) > 0 then .targets |= map(select(.name as $n | $names | index($n))) else . end' \
    "$out/scope.json" > "$out/scope.selected.json"
  [ "$(jq '.targets | length' "$out/scope.selected.json")" -gt 0 ] || die "no targets selected"
  rps="$(jq -r '.requests_per_second' "$out/scope.json")"
  minutes="$(jq -r '.max_minutes' "$out/scope.json")"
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

app_pid=""
stop_app() { if [ -n "$app_pid" ]; then kill "$app_pid" 2>/dev/null || true; wait "$app_pid" 2>/dev/null || true; fi; }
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

targets() { jq -c '.targets[]' "$out/scope.selected.json"; }

run_schemathesis() {
  local t name url spec rc
  while IFS= read -r t; do
    name="$(jq -r '.name' <<< "$t")"; url="$(jq -r '.url' <<< "$t")"; spec="$(jq -r '.openapi // empty' <<< "$t")"
    if [ -z "$spec" ]; then record schemathesis "$name" skipped 0 srt "no openapi in the scope"; continue; fi
    case "$spec" in http://*|https://*) ;; *) spec="$root/$spec" ;; esac
    say "schemathesis -> $name"
    set +e
    limit $((minutes * 60 + 60)) bash "$here/sandbox.sh" net "$out/scope.selected.json" "$root" -- \
      schemathesis run "$spec" --url "$url" --checks all --rate-limit "${rps}/s" --max-time $((minutes * 60)) \
      --report json --report-json-path "$out/schemathesis-$name.json" > "$out/schemathesis-$name.log" 2>&1
    rc=$?
    set -e
    if [ -f "$out/schemathesis-$name.json" ] && [ "$rc" -le 1 ]; then record schemathesis "$name" ok "$rc" "$sandbox_kind" ""
    else record schemathesis "$name" error "$rc" "$sandbox_kind" "see schemathesis-$name.log"; fi
  done < <(targets)
}

run_nuclei() {
  local t name url rc extra=()
  if [ "$update" = 1 ]; then nuclei -duc -silent -update-templates >/dev/null 2>&1 || say "nuclei template update failed; using the templates already present"; fi
  [ -n "${ARMATURE_NUCLEI_TEMPLATES:-}" ] && extra=(-t "$ARMATURE_NUCLEI_TEMPLATES")
  mkdir -p "$HOME/.config/nuclei" "$HOME/.cache/nuclei" "$HOME/.pdcp"
  while IFS= read -r t; do
    name="$(jq -r '.name' <<< "$t")"; url="$(jq -r '.url' <<< "$t")"
    say "nuclei -> $name"
    set +e
    ARMATURE_SANDBOX_WRITE="$ARMATURE_SANDBOX_WRITE:$HOME/.config/nuclei:$HOME/.cache/nuclei:$HOME/.pdcp" \
    limit $((minutes * 60 + 60)) bash "$here/sandbox.sh" net "$out/scope.selected.json" "$root" -- \
      bash -c 'if [ -n "${HTTP_PROXY:-}" ]; then exec nuclei -proxy "$HTTP_PROXY" "$@"; else exec nuclei "$@"; fi' nuclei \
      -u "$url" -duc -ni -silent -rl "$rps" -timeout 10 -etags dos,intrusive,fuzz,oast \
      -jsonl -omit-raw -o "$out/nuclei-$name.jsonl" "${extra[@]+"${extra[@]}"}" > "$out/nuclei-$name.log" 2>&1
    rc=$?
    set -e
    touch "$out/nuclei-$name.jsonl"
    if [ "$rc" = 0 ]; then record nuclei "$name" ok 0 "$sandbox_kind" ""
    else record nuclei "$name" error "$rc" "$sandbox_kind" "see nuclei-$name.log"; fi
  done < <(targets)
}

run_zap() {
  local t name url kind script rc net=()
  script=zap-baseline.py
  [ "$(jq -r '.zap_active_scan' "$out/scope.json")" = true ] && script=zap-full-scan.py
  while IFS= read -r t; do
    name="$(jq -r '.name' <<< "$t")"; url="$(jq -r '.url' <<< "$t")"; kind="$(jq -r '.kind' <<< "$t")"
    net=()
    if [ "$kind" = loopback ]; then
      if [ "$(uname -s)" = Linux ]; then net=(--network host)
      else url="$(sed -E 's#://(127\.0\.0\.1|localhost|\[::1\])#://host.docker.internal#' <<< "$url")"; fi
    fi
    mkdir -p "$out/zap-$name"
    chmod 777 "$out/zap-$name"
    say "zap ($script) -> $name"
    set +e
    limit $((minutes * 60 + 300)) docker run --rm "${net[@]+"${net[@]}"}" -v "$out/zap-$name:/zap/wrk:rw" "$zap_image" \
      "$script" -t "$url" -J zap.json -m "$minutes" -I > "$out/zap-$name.log" 2>&1
    rc=$?
    set -e
    if [ -f "$out/zap-$name/zap.json" ] && [ "$rc" -le 2 ]; then
      cp "$out/zap-$name/zap.json" "$out/zap-$name.json"; record zap "$name" ok "$rc" docker ""
    else record zap "$name" error "$rc" docker "see zap-$name.log"; fi
  done < <(targets)
}

run_fuzz() {
  local manifest="$root/fuzz/Cargo.toml" ft rc
  if [ ! -f "$manifest" ]; then record fuzz - skipped 0 "$sandbox_kind" "no fuzz/Cargo.toml"; return; fi
  command -v cargo-fuzz >/dev/null 2>&1 || die "cargo-fuzz not found. cargo install cargo-fuzz@0.13.2 --locked"
  cargo fetch --manifest-path "$manifest" >/dev/null
  mapfile -t fuzz_targets < <(cd "$root" && cargo +nightly fuzz list)
  [ ${#fuzz_targets[@]} -gt 0 ] || { record fuzz - skipped 0 "$sandbox_kind" "no fuzz targets"; return; }
  for ft in "${fuzz_targets[@]}"; do
    say "cargo fuzz -> $ft ($fuzz_seconds s, offline)"
    set +e
    (cd "$root" && limit $((fuzz_seconds + 600)) bash "$here/sandbox.sh" offline "$root" -- \
      env CARGO_NET_OFFLINE=true cargo +nightly fuzz run "$ft" -- -max_total_time="$fuzz_seconds") > "$out/fuzz-$ft.log" 2>&1
    rc=$?
    set -e
    if [ -d "$root/fuzz/artifacts/$ft" ]; then mkdir -p "$out/fuzz-artifacts"; cp -R "$root/fuzz/artifacts/$ft" "$out/fuzz-artifacts/"; fi
    record fuzz "$ft" done "$rc" "$sandbox_kind" "fuzz-$ft.log"
  done
}

for t in "${tool_list[@]}"; do "run_$t"; done
stop_app
app_pid=""
set +e
python3 "$here/findings.py" "$out" "${confirmed[@]+"${confirmed[@]}"}"
rc=$?
set -e
say "results in $out"
exit "$rc"
