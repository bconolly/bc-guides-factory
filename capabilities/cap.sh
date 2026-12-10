#!/usr/bin/env bash
set -euo pipefail
CAPS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
CALLER_PWD="$PWD"
usage() {
  cat >&2 <<'EOF'
usage: cap.sh list      [--project DIR]
       cap.sh validate
       cap.sh install   NAME [--project DIR] [-- ARGS...]
       cap.sh status    NAME [--project DIR]
       cap.sh uninstall NAME [--project DIR] [-- ARGS...]
       cap.sh doctor    [--project DIR]
The contract is in capabilities/README.md. Exit 0 ok, 1 a check or command failed, 2 refused.
EOF
  exit 2
}
refuse() { echo "cap: $*" >&2; exit 2; }
command -v jq >/dev/null 2>&1 || refuse "jq is required"

cmd="${1:-}"; [ -n "$cmd" ] || usage; shift
name=""; project="$CALLER_PWD"; extra=()
case "$cmd" in install|status|uninstall) [ $# -ge 1 ] || usage; name="$1"; shift ;; list|validate|doctor) ;; *) usage ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    --project) [ $# -ge 2 ] || refuse "--project needs a folder"; project="$2"; shift 2 ;;
    --) shift; extra=("$@"); break ;;
    *) refuse "unknown argument: $1" ;;
  esac
done
case "$cmd" in install|uninstall) ;; *) [ "${#extra[@]}" -eq 0 ] || refuse "extra arguments are only for install and uninstall" ;; esac

manifest_of() { printf '%s/%s/capability.json' "$CAPS" "$1"; }
all_names() { local d; for d in "$CAPS"/*/; do d="${d%/}"; [ -f "$d/capability.json" ] && [ ! -L "$d" ] && basename "$d"; done; }

validate_one() {
  local n="$1" m; m="$(manifest_of "$n")"
  [[ "$n" =~ ^[a-z0-9][a-z0-9-]*$ ]] || { echo "$n: folder name must match [a-z0-9][a-z0-9-]*"; return 1; }
  [ -f "$m" ] && [ ! -L "$m" ] || { echo "$n: capability.json missing or a symbolic link"; return 1; }
  jq -e . "$m" >/dev/null 2>&1 || { echo "$n: capability.json is not valid JSON"; return 1; }
  local problems
  problems="$(jq -r --arg n "$n" --arg names "$(all_names | tr '\n' ' ')" '
    def strs: type == "array" and all(.[]; type == "string");
    def relpath: type == "string" and (startswith("/") | not) and (split("/") | index("..") | not) and length > 0;
    [ (if .schema != 1 then "schema must be 1" else empty end),
      (if .name != $n then "name must equal the folder name" else empty end),
      (if (.version | type) != "string" or (.version | test("^[0-9]+\\.[0-9]+\\.[0-9]+$") | not) then "version must be MAJOR.MINOR.PATCH" else empty end),
      (if (.description | type) != "string" or (.description | length) == 0 then "description is required" else empty end),
      (if ([.scope] | inside(["local", "project", "none"]) | not) then "scope must be local, project or none" else empty end),
      (if (.requires | strs | not) or any(.requires[]?; test("^[A-Za-z0-9._+-]+$") | not) then "requires must be a list of command names" else empty end),
      (if (.commands | type) != "object" then "commands must be an object" else
        (.commands | to_entries[] | select((.value | strs | not) or (.value | length) == 0 or (.value[0] | relpath | not)) | "command \(.key) must be a list starting with a relative script path") end),
      (if .scope != "none" and ((.commands.install | type) != "array" or (.commands.uninstall | type) != "array") then "scope \(.scope) needs install and uninstall commands" else empty end),
      (if .scope == "none" and ((.commands.install != null) or (.commands.uninstall != null)) then "scope none must not have install or uninstall" else empty end),
      (if (.provides | type) != "object" then "provides must be an object" else empty end),
      (if (.provides.mcp_servers | strs | not) then "provides.mcp_servers must be a list" else empty end),
      (if (.provides.reviewer_tools | strs | not) then "provides.reviewer_tools must be a list" else
        (.provides.mcp_servers as $s | .provides.reviewer_tools[] | select((test("^mcp__[A-Za-z0-9_-]+__[A-Za-z0-9_-]+$") | not) or ((capture("^mcp__(?<s>[A-Za-z0-9_-]+?)__").s) as $x | ($s | index($x)) == null)) | "reviewer tool \(.) must be an exact mcp__<server>__<tool> name on a server in mcp_servers") end),
      (if (.provides.project_files | strs | not) or any(.provides.project_files[]?; relpath | not) then "provides.project_files must be relative paths" else empty end),
      (if .depends == null then empty elif (.depends | strs | not) then "depends must be a list" else
        (.depends[] | select(. as $d | ($names | split(" ") | index($d)) == null) | "depends names an unknown capability: \(.)") end)
    ] | .[]' "$m" 2>&1)" || { echo "$n: cannot check capability.json"; return 1; }
  [ -z "$problems" ] || { printf '%s\n' "$problems" | sed "s/^/$n: /"; return 1; }
  local c script
  while IFS= read -r script; do
    [ -f "$CAPS/$n/$script" ] && [ ! -L "$CAPS/$n/$script" ] || { echo "$n: command script $script is missing or a symbolic link"; c=1; }
  done < <(jq -r '.commands[][0]' "$m")
  [ -z "${c:-}" ]
}

resolve_project() {
  [ -d "$project" ] || refuse "project folder not found: $project"
  project="$(cd "$project" && pwd -P)"
  case "$project/" in "$CAPS"/*|"$(dirname "$CAPS")/") refuse "run this for your project, not the factory. Use --project DIR." ;; esac
}
record_file() { case "$1" in local) echo "$project/.armature/capabilities.local.json" ;; project) echo "$project/.armature/capabilities.json" ;; esac; }
check_record_path() {
  local f="$1"
  [ ! -L "$project/.armature" ] || refuse "$project/.armature is a symbolic link"
  [ ! -L "$f" ] || refuse "$f is a symbolic link"
  if [ -e "$f" ]; then jq -e '.schema == 1 and (.capabilities | type) == "object"' "$f" >/dev/null 2>&1 || refuse "$f is not a capability record (schema 1)"; fi
}
read_record() { local f="$1"; if [ -f "$f" ]; then cat "$f"; else echo '{"schema":1,"capabilities":{}}'; fi; }
write_record() {
  local f="$1" json="$2" tmp
  mkdir -p "$project/.armature"
  tmp="$(mktemp "$project/.armature/.record.XXXXXX")"
  printf '%s\n' "$json" | jq -S . > "$tmp" && mv -f "$tmp" "$f"
}
ignore_local_record() {
  git -C "$project" rev-parse --git-dir >/dev/null 2>&1 || return 0
  git -C "$project" check-ignore -q .armature/capabilities.local.json 2>/dev/null && return 0
  local ex; ex="$(git -C "$project" rev-parse --git-path info/exclude)"
  case "$ex" in /*) ;; *) ex="$project/$ex" ;; esac
  mkdir -p "$(dirname "$ex")"; printf '/.armature/capabilities.local.json\n' >> "$ex"
  echo "cap: added .armature/capabilities.local.json to $ex so it stays out of git"
}
need_known() { [ -f "$(manifest_of "$1")" ] || refuse "unknown capability: $1 (see cap.sh list)"; validate_one "$1" >&2 || refuse "capability $1 has an invalid manifest"; }
missing_requires() { local r out=""; while IFS= read -r r; do command -v "$r" >/dev/null 2>&1 || out="$out $r"; done < <(jq -r '.requires[]' "$(manifest_of "$1")"); echo "${out# }"; }
run_command() {
  local n="$1" key="$2"; shift 2
  local argv=() a
  while IFS= read -r -d '' a; do [ "$a" = "{project}" ] && a="$project"; argv+=("$a"); done < <(jq -j --arg k "$key" '.commands[$k][] | ., "\u0000"' "$(manifest_of "$n")")
  (cd "$CALLER_PWD" && bash "$CAPS/$n/${argv[0]}" "${argv[@]:1}" "$@")
}

do_list() {
  local n with=0; [ "$project" != "$CALLER_PWD" ] || [ -d "$CALLER_PWD/.armature" ] && with=1
  if [ "$with" = 1 ]; then resolve_project; fi
  printf '%-12s %-8s %-8s %s\n' NAME VERSION SCOPE DESCRIPTION
  for n in $(all_names); do
    local m; m="$(manifest_of "$n")"
    local line; line="$(jq -r '[.name, .version, .scope, .description] | @tsv' "$m" 2>/dev/null)" || { echo "$n  (invalid manifest)"; continue; }
    IFS=$'\t' read -r nm ver sc desc <<<"$line"
    local mark=""
    if [ "$with" = 1 ] && [ "$sc" != none ]; then
      local rv; rv="$(read_record "$(record_file "$sc")" | jq -r --arg n "$n" '.capabilities[$n].version // empty')"
      [ -z "$rv" ] || mark=" [recorded $rv]"
    fi
    printf '%-12s %-8s %-8s %s%s\n' "$nm" "$ver" "$sc" "$desc" "$mark"
  done
}

do_validate() {
  local n bad=0
  for n in $(all_names); do if validate_one "$n"; then echo "ok   $n"; else bad=1; fi; done
  return "$bad"
}

do_install() {
  need_known "$name"; resolve_project
  local m sc miss f rc=0; m="$(manifest_of "$name")"; sc="$(jq -r .scope "$m")"
  [ "$sc" != none ] || refuse "$name is run per use and installs nothing. See capabilities/$name/$(jq -r .docs "$m")"
  miss="$(missing_requires "$name")"; [ -z "$miss" ] || refuse "$name needs: $miss"
  f="$(record_file "$sc")"; check_record_path "$f"
  run_command "$name" install "${extra[@]+"${extra[@]}"}" || rc=$?
  [ "$rc" -eq 0 ] || { echo "cap: $name install failed (exit $rc); nothing recorded" >&2; exit 1; }
  write_record "$f" "$(read_record "$f" | jq --arg n "$name" --arg v "$(jq -r .version "$m")" --arg d "$(date -u +%Y-%m-%d)" '.capabilities[$n] = {version: $v, installed: $d}')"
  [ "$sc" != local ] || ignore_local_record
  echo "cap: recorded $name $(jq -r .version "$m") in ${f#"$project"/}"
}

do_uninstall() {
  need_known "$name"; resolve_project
  local m sc f rc=0; m="$(manifest_of "$name")"; sc="$(jq -r .scope "$m")"
  [ "$sc" != none ] || refuse "$name installs nothing, so there is nothing to uninstall"
  f="$(record_file "$sc")"; check_record_path "$f"
  run_command "$name" uninstall "${extra[@]+"${extra[@]}"}" || rc=$?
  [ "$rc" -eq 0 ] || { echo "cap: $name uninstall failed (exit $rc); record kept" >&2; exit 1; }
  if [ -f "$f" ]; then write_record "$f" "$(read_record "$f" | jq --arg n "$name" 'del(.capabilities[$n])')"; fi
  echo "cap: removed $name from ${f#"$project"/}"
}

do_status() {
  need_known "$name"; resolve_project
  local m sc f rv; m="$(manifest_of "$name")"; sc="$(jq -r .scope "$m")"
  echo "$name $(jq -r .version "$m") (scope: $sc)"
  if [ "$sc" = none ]; then echo "  run per use; nothing is installed"; return 0; fi
  f="$(record_file "$sc")"; check_record_path "$f"
  rv="$(read_record "$f" | jq -r --arg n "$name" '.capabilities[$n] | if . then "\(.version), installed \(.installed)" else empty end')"
  echo "  record: ${rv:-not recorded in ${f#"$project"/}}"
  if jq -e '.commands.status' "$m" >/dev/null; then run_command "$name" status; fi
}

do_doctor() {
  resolve_project
  local fails=0 warns=0 sc f n
  ok() { echo "ok   $*"; }; warn() { echo "WARN $*"; warns=$((warns+1)); }; fail() { echo "FAIL $*"; fails=$((fails+1)); }
  for sc in project local; do
    f="$(record_file "$sc")"; [ -e "$f" ] || [ -L "$f" ] || continue
    if [ -L "$f" ] || ! jq -e '.schema == 1 and (.capabilities | type) == "object"' "$f" >/dev/null 2>&1; then fail "${f#"$project"/} is not a valid record"; continue; fi
    for n in $(jq -r '.capabilities | keys[]' "$f"); do
      local m rv mv miss pf; m="$(manifest_of "$n")"
      if ! [[ "$n" =~ ^[a-z0-9][a-z0-9-]*$ ]] || [ ! -f "$m" ]; then fail "$n is recorded but this factory has no such capability"; continue; fi
      validate_one "$n" >/dev/null || { fail "$n has an invalid manifest (run cap.sh validate)"; continue; }
      [ "$(jq -r .scope "$m")" = "$sc" ] || { fail "$n is recorded in ${f#"$project"/} but its scope is $(jq -r .scope "$m")"; continue; }
      rv="$(jq -r --arg n "$n" '.capabilities[$n].version' "$f")"; mv="$(jq -r .version "$m")"
      if [ "$rv" = "$mv" ]; then ok "$n $mv recorded and current"; else warn "$n recorded at $rv, factory has $mv: run cap.sh install $n to update"; fi
      miss="$(missing_requires "$n")"; [ -z "$miss" ] || fail "$n needs: $miss"
      while IFS= read -r pf; do [ -e "$project/$pf" ] || fail "$n should have written $pf"; done < <(jq -r '.provides.project_files[]' "$m")
      if jq -e '.commands.status' "$m" >/dev/null; then
        if run_command "$n" status >/dev/null 2>&1; then ok "$n status command succeeded"; else fail "$n status command failed (run cap.sh status $n)"; fi
      fi
    done
  done
  local declared agent t
  declared="$(for n in $(all_names); do jq -r '.provides.reviewer_tools[]?' "$(manifest_of "$n")" 2>/dev/null; done | sort -u)"
  for agent in "$project"/.claude/agents/*.md; do
    [ -f "$agent" ] || continue
    while IFS= read -r t; do
      [ -n "$t" ] || continue
      if printf '%s\n' "$declared" | grep -qxF -- "$t"; then ok "$(basename "$agent") tool $t is declared by a capability"
      else warn "$(basename "$agent") lists $t, which no capability manifest declares"; fi
    done < <(awk 'NR==1&&$0!="---"{exit} NR>1&&$0=="---"{exit} NR>1&&/^tools:/{sub(/^tools: */,"");print;exit}' "$agent" | tr ',' '\n' | sed 's/^ *//;s/ *$//' | grep '^mcp__' || true)
  done
  echo "doctor: $fails failed, $warns warnings"
  [ "$fails" -eq 0 ]
}

case "$cmd" in
  list) do_list ;; validate) do_validate ;; install) do_install ;; status) do_status ;; uninstall) do_uninstall ;; doctor) do_doctor ;;
esac
