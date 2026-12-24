#!/usr/bin/env bash
set -euo pipefail
CAPS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$CAPS/../scripts/lib/frontmatter.sh"
. "$CAPS/_lib/ask.sh"
. "$CAPS/_lib/plain.sh"
usage() {
  cat >&2 <<'EOF'
usage: cap.sh list      [--project DIR]
       cap.sh validate
       cap.sh setup     [--project DIR] [--add NAME]... [--set NAME.ID=VALUE]...
                        [--secret-stdin NAME.ID] [--yes]
       cap.sh install   NAME [--project DIR] [-- ARGS...]
       cap.sh status    NAME [--project DIR]
       cap.sh uninstall NAME [--project DIR] [-- ARGS...]
       cap.sh run       NAME [--project DIR] [-- ARGS...]
       cap.sh doctor    [--project DIR]
The contract is in capabilities/README.md. Exit 0 ok, 1 a check or command failed, 2 refused.
EOF
  exit 2
}
command -v jq >/dev/null 2>&1 || { echo "cap: jq is required" >&2; exit 2; }
refuse() { echo "cap: $(clean "$*")" >&2; exit 2; }

cmd="${1:-}"; [ -n "$cmd" ] || usage; shift
name=""; project="$PWD"; extra=()
add=(); sets=(); secret_for=""; yes=0
case "$cmd" in install|status|uninstall|run) [ $# -ge 1 ] || usage; name="$1"; shift ;; list|validate|doctor|setup) ;; *) usage ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    --project) [ $# -ge 2 ] || refuse "--project needs a folder"; project="$2"; shift 2 ;;
    --) shift; extra=("$@"); break ;;
    --add|--set|--secret-stdin|--yes)
      [ "$cmd" = setup ] || refuse "unknown argument: $1"
      if [ "$1" = --yes ]; then yes=1; shift; continue; fi
      [ $# -ge 2 ] || refuse "$1 needs a value"
      case "$1" in
        --add) add+=("$2") ;;
        --set) sets+=("$2") ;;
        *) [ -z "$secret_for" ] && [ -n "$2" ] || refuse "--secret-stdin takes one NAME.ID, once"; secret_for="$2" ;;
      esac
      shift 2 ;;
    *)
      shown="${1%%=*}"
      [ "$cmd" != setup ] || [[ "$shown" == --* ]] || shown="(not shown)"
      refuse "unknown argument: $shown" ;;
  esac
done
case "$cmd" in install|uninstall|run) ;; *) [ "${#extra[@]}" -eq 0 ] || refuse "extra arguments are only for install, uninstall and run" ;; esac

manifest_of() { printf '%s/%s/capability.json' "$CAPS" "$1"; }
valid_name() { [[ "$1" =~ ^[a-z0-9][a-z0-9-]*$ ]]; }
record_ok() { [ ! -L "$1" ] && [ -f "$1" ] && jq -e '.schema == 1 and (.capabilities | type) == "object"' "$1" >/dev/null 2>&1; }
all_names() { local d; for d in "$CAPS"/*/; do d="${d%/}"; [ -f "$d/capability.json" ] && [ ! -L "$d" ] && basename "$d"; done; }

SETUP_RULES='
  def text: type == "string" and length > 0 and (test("[[:cntrl:]]") | not);
  def fits(re): text and test(re);
  def only($allowed; $where): keys[] | select(IN($allowed[]) | not) | "\($where) has an unknown field: \(.)";
  def default_ok($type): {usd: $num, yesno: $yesno, dir: $dir}[$type | tostring] as $re | $re != null and fits($re);
  def question_problems:
    if type != "object" then "each setup question must be an object" else
      . as $q | "setup question \(.id | tostring)" as $w |
      only(["id", "type", "ask", "flag", "default", "when", "optional"]; $w),
      (if .id | fits("^[a-z][a-z0-9_]*$") | not then "\($w): id must be lower case letters, digits and _" else empty end),
      (if .type | IN("usd", "dir", "yesno", "secret") | not then "\($w): type must be usd, dir, yesno or secret" else empty end),
      (if .ask | text | not then "\($w): ask must be a line of text" else empty end),
      (if .type == "secret" then (if has("flag") then "\($w): a secret takes no flag" else empty end)
       elif .flag | fits("^--[a-z0-9]+(-[a-z0-9]+)*$") | not then "\($w): flag must have the form --name"
       elif .flag | IN("--project", "--add", "--set", "--secret-stdin", "--yes", "--wipe") then "\($w): flag is a reserved name" else empty end),
      (if has("default") and (.default | default_ok($q.type) | not) then "\($w): default must suit the type, and a secret has none" else empty end),
      (if .type == "yesno" then (if .when | fits($yesno) | not then "\($w): when must be yes or no" else empty end)
       elif has("when") then "\($w): when is only for yesno" else empty end),
      (if has("optional") | not then empty elif .type != "dir" then "\($w): optional is only for dir"
       elif .optional | type != "boolean" then "\($w): optional must be true or false" else empty end)
    end;
  def setup_problems:
    if type != "object" then "setup must be an object" else
      only(["notes", "questions"]; "setup"),
      (if has("notes") and (.notes | type != "array" or any(.[]; text | not)) then "setup.notes must be a list of lines of text" else empty end),
      (if has("questions") | not then empty elif .questions | type != "array" then "setup.questions must be a list" else
        (.questions[] | question_problems),
        ([.questions[] | objects] as $qs |
          (if [$qs[].id] | length != (unique | length) then "setup question ids must differ" else empty end),
          (if [$qs[] | .flag | strings] | length != (unique | length) then "setup question flags must differ" else empty end),
          (if [$qs[] | select(.type == "secret")] | length > 1 then "setup may ask for one secret at most" else empty end))
      end)
    end;
'

validate_one() {
  local n="$1" m; m="$(manifest_of "$n")"
  valid_name "$n" || { echo "$(clean "$n"): folder name must match [a-z0-9][a-z0-9-]*"; return 1; }
  [ -f "$m" ] && [ ! -L "$m" ] || { echo "$n: capability.json missing or a symbolic link"; return 1; }
  jq -e . "$m" >/dev/null 2>&1 || { echo "$n: capability.json is not valid JSON"; return 1; }
  local problems
  problems="$(jq -r --arg n "$n" --arg names "$(all_names | tr '\n' ' ')" --arg num "$SPEND_NUM_RE" --arg yesno "$ASK_YESNO_RE" --arg dir "$ASK_DIR_RE" "$JQ_CLEAN$SETUP_RULES"'
    def strs: type == "array" and all(.[]; type == "string");
    def relpath: type == "string" and (startswith("/") | not) and (split("/") | index("..") | not) and length > 0;
    [ (if .schema != 1 then "schema must be 1" else empty end),
      (if .name != $n then "name must equal the folder name" else empty end),
      (if (.version | type) != "string" or (.version | test("^[0-9]+\\.[0-9]+\\.[0-9]+$") | not) then "version must be MAJOR.MINOR.PATCH" else empty end),
      (if (.description | type) != "string" or (.description | length) == 0 then "description is required" else empty end),
      (if (.scope | IN("local", "project", "none") | not) then "scope must be local, project or none" else empty end),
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
        (.depends[] | select(. as $d | ($names | split(" ") | index($d)) == null) | "depends names an unknown capability: \(.)") end),
      (if has("setup") then .setup | setup_problems else empty end)
    ] | .[] | clean' "$m" 2>&1)" || { echo "$n: cannot check capability.json"; return 1; }
  [ -z "$problems" ] || { printf '%s\n' "$problems" | sed "s/^/$n: /"; return 1; }
  local c script
  while IFS= read -r script; do
    [ -f "$CAPS/$n/$script" ] && [ ! -L "$CAPS/$n/$script" ] || { echo "$n: command script $(clean "$script") is missing or a symbolic link"; c=1; }
  done < <(jq -r '.commands[][0]' "$m")
  [ -z "${c:-}" ]
}

enter_project() {
  local resolved
  [ -d "$project" ] || refuse "project folder not found: $project"
  resolved="$(CDPATH= cd -- "$project" 2>/dev/null && pwd -P)" || refuse "project folder cannot be entered: $project"
  project="$resolved"
}
resolve_project() {
  enter_project
  case "$project/" in "$CAPS"/*|"$(dirname "$CAPS")/") refuse "run this for your project, not the factory. Use --project DIR." ;; esac
}
record_file() { case "$1" in local) echo "$project/.armature/capabilities.local.json" ;; project) echo "$project/.armature/capabilities.json" ;; esac; }
check_record_path() {
  local f="$1"
  armature_plain "$project" "$f" || refuse "$f or its .armature folder is a symbolic link or not a plain file"
  [ ! -e "$f" ] || record_ok "$f" || refuse "$f is not a capability record (schema 1)"
}
read_record() { local f="$1"; if [ -f "$f" ]; then cat "$f"; else echo '{"schema":1,"capabilities":{}}'; fi; }
recorded_version() { read_record "$(record_file "$2")" | jq -r --arg n "$1" "$JQ_CLEAN"'.capabilities[$n].version // empty | clean'; }
write_record() {
  local f="$1" json="$2" tmp
  check_record_path "$f"
  mkdir -p "$project/.armature" &&
    tmp="$(mktemp "$project/.armature/.record.XXXXXX")" &&
    printf '%s\n' "$json" | jq -S . > "$tmp" && mv -f "$tmp" "$f"
}
check_open() {
  local need
  if need="$(armature_unwritable "$project" "$@")" || need="$(armature_unreadable "$project" "read, write and search" "$(record_file project)" "$(record_file local)")"; then
    refuse "nothing changed: give yourself $need, then run this again"
  fi
}
marker_of() { printf '%s/.armature/%s.incomplete' "$project" "$1"; }
check_marker_path() { armature_plain "$project" "$1" || refuse "$1 is not a plain file"; }
clear_marker() { rm -f "$1"; rmdir "$project/.armature" 2>/dev/null || true; }
ignore_local() {
  local p="/${1#"$project"/}" ex
  git -C "$project" rev-parse --git-dir >/dev/null 2>&1 || return 0
  git -C "$project" check-ignore -q "${p#/}" 2>/dev/null && return 0
  ex="$(git -C "$project" rev-parse --git-path info/exclude)"
  case "$ex" in /*) ;; *) ex="$project/$ex" ;; esac
  if [ -L "$ex" ]; then echo "cap: $(clean "$ex is a symbolic link, so $p was not added to it")" >&2; return 0; fi
  grep -qxF -- "$p" "$ex" 2>/dev/null && return 0
  mkdir -p "$(dirname "$ex")"
  { [ ! -s "$ex" ] || [ -z "$(tail -c1 "$ex")" ] || printf '\n'; printf '%s\n' "$p"; } >> "$ex"
  echo "cap: $(clean "added ${p#/} to $ex so it stays out of git")"
}
need_known() { [ -f "$(manifest_of "$1")" ] || refuse "unknown capability: $1 (see cap.sh list)"; validate_one "$1" >&2 || refuse "capability $1 has an invalid manifest"; }
missing_requires() { local r out=""; while IFS= read -r r; do command -v "$r" >/dev/null 2>&1 || out="$out $r"; done < <(jq -r '.requires[]' "$(manifest_of "$1")"); echo "${out# }"; }
run_command() {
  local n="$1" key="$2"; shift 2
  local argv=() a
  while IFS= read -r -d '' a; do [ "$a" = "{project}" ] && a="$project"; argv+=("$a"); done < <(jq -j --arg k "$key" '.commands[$k][] | ., "\u0000"' "$(manifest_of "$n")")
  bash "$CAPS/$n/${argv[0]}" "${argv[@]:1}" "$@"
}

do_list() {
  local n with=0; [ "$project" != "$PWD" ] || [ -d "$PWD/.armature" ] && with=1
  if [ "$with" = 1 ]; then resolve_project; fi
  printf '%-12s %-8s %-8s %s\n' NAME VERSION SCOPE DESCRIPTION
  for n in $(all_names); do
    local m; m="$(manifest_of "$n")"
    local line; line="$(jq -r "$JQ_CLEAN"'[.name, .version, .scope, .description] | map(. // "" | clean) | @tsv' "$m" 2>/dev/null)" || { echo "$(clean "$n")  (invalid manifest)"; continue; }
    IFS=$'\t' read -r nm ver sc desc <<<"$line"
    local mark=""
    if [ "$with" = 1 ] && [ "$sc" != none ]; then
      local rv; rv="$(recorded_version "$n" "$sc")"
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

load_cap() { need_known "$name"; resolve_project; m="$(manifest_of "$name")"; IFS=$'\t' read -r sc v < <(jq -r '[.scope, .version] | @tsv' "$m"); }

do_install() {
  local m sc v miss f; load_cap
  [ "$sc" != none ] || refuse "$name is run per use and installs nothing. See capabilities/$name/$(jq -r .docs "$m")"
  miss="$(missing_requires "$name")"; [ -z "$miss" ] || refuse "$name needs: $miss"
  local mark json rc=0; mark="$(marker_of "$name")"
  check_open "$mark"
  f="$(record_file "$sc")"; check_record_path "$f"
  check_marker_path "$mark"
  mkdir -p "$project/.armature"; : > "$mark"
  [ "$sc" != local ] || ignore_local "$mark"
  run_command "$name" install "${extra[@]+"${extra[@]}"}" || rc=$?
  [ "$rc" = 0 ] || { echo "cap: $name install failed (exit $rc); the record is unchanged" >&2; exit 1; }
  json="$(read_record "$f" | jq --arg n "$name" --arg v "$v" --arg d "$(date -u +%Y-%m-%d)" '.capabilities[$n] = {version: $v, installed: $d}')" &&
    write_record "$f" "$json" || { echo "cap: $name installed, but ${f#"$project"/} could not be written" >&2; exit 1; }
  rm -f "$mark"
  [ "$sc" != local ] || ignore_local "$f"
  echo "cap: recorded $name $v in ${f#"$project"/}"
}

do_uninstall() {
  local m sc v f; load_cap
  [ "$sc" != none ] || refuse "$name installs nothing, so there is nothing to uninstall"
  check_open
  f="$(record_file "$sc")"; check_record_path "$f"
  local mark; mark="$(marker_of "$name")"; check_marker_path "$mark"
  run_command "$name" uninstall "${extra[@]+"${extra[@]}"}" || { echo "cap: $name uninstall failed (exit $?); record kept" >&2; exit 1; }
  if [ -f "$f" ]; then write_record "$f" "$(read_record "$f" | jq --arg n "$name" 'del(.capabilities[$n])')"; fi
  clear_marker "$mark"
  echo "cap: removed $name from ${f#"$project"/}"
}

do_run() {
  local m miss d; need_known "$name"; m="$(manifest_of "$name")"
  enter_project
  jq -e '.commands.run' "$m" >/dev/null || refuse "$name has no run command"
  miss="$(missing_requires "$name")"; [ -z "$miss" ] || refuse "$name needs: $miss"
  for d in $(jq -r '.depends[]?' "$m"); do
    need_known "$d"
    miss="$(missing_requires "$d")"; [ -z "$miss" ] || refuse "$name depends on $d, which needs: $miss"
  done
  run_command "$name" run "${extra[@]+"${extra[@]}"}"
}

do_status() {
  local m sc v f rv; load_cap
  echo "$name $v (scope: $sc)"
  if [ "$sc" = none ]; then echo "  run per use; nothing is installed"; return 0; fi
  f="$(record_file "$sc")"; check_record_path "$f"
  rv="$(read_record "$f" | jq -r --arg n "$name" "$JQ_CLEAN"'.capabilities[$n] | if . then "\(.version), installed \(.installed)" | clean else empty end')"
  echo "  record: ${rv:-not recorded in ${f#"$project"/}}"
  if jq -e '.commands.status' "$m" >/dev/null; then run_command "$name" status; fi
}

do_doctor() {
  resolve_project
  local fails=0 warns=0 sc f n need
  ok() { echo "ok   $*"; }; warn() { echo "WARN $*"; warns=$((warns+1)); }; fail() { echo "FAIL $*"; fails=$((fails+1)); }
  if need="$(armature_unreadable "$project")"; then warn "$(clean "an unfinished install cannot be ruled out: give yourself $need")"; fi
  for sc in project local; do
    f="$(record_file "$sc")"; [ -e "$f" ] || [ -L "$f" ] || continue
    if ! record_ok "$f"; then fail "${f#"$project"/} is not a valid record"; continue; fi
    while IFS= read -r n <&3; do
      local m rv mv ms miss pf; m="$(manifest_of "$n")"
      if ! valid_name "$n" || [ ! -f "$m" ]; then fail "$n is recorded but this factory has no such capability"; continue; fi
      validate_one "$n" >/dev/null || { fail "$n has an invalid manifest (run cap.sh validate)"; continue; }
      IFS=$'\t' read -r ms mv < <(jq -r '[.scope, .version] | @tsv' "$m")
      [ "$ms" = "$sc" ] || { fail "$n is recorded in ${f#"$project"/} but its scope is $ms"; continue; }
      rv="$(jq -r --arg n "$n" "$JQ_CLEAN"'.capabilities[$n].version | clean' "$f")"
      if [ "$rv" = "$mv" ]; then ok "$n $mv recorded and current"; else warn "$n recorded at $rv, factory has $mv: run cap.sh install $n to update"; fi
      miss="$(missing_requires "$n")"; [ -z "$miss" ] || fail "$n needs: $miss"
      while IFS= read -r pf; do [ -e "$project/$pf" ] || fail "$n should have written $(clean "$pf")"; done < <(jq -r '.provides.project_files[]' "$m")
      if jq -e '.commands.status' "$m" >/dev/null; then
        if run_command "$n" status >/dev/null 2>&1; then ok "$n status command succeeded"; else fail "$n status command failed (run cap.sh status $n)"; fi
      fi
    done 3< <(jq -r "$JQ_CLEAN"'.capabilities | keys[] | clean' "$f")
  done
  local mark
  for mark in "$project"/.armature/*.incomplete; do
    [ -e "$mark" ] || [ -L "$mark" ] || continue
    n="${mark##*/}"; n="${n%.incomplete}"
    if valid_name "$n" && [ -f "$(manifest_of "$n")" ]; then warn "$n: the last install did not complete: run cap.sh install $n and deal with what it reports"
    else warn "$(clean "$n"): the last install did not complete, and this factory has no such capability"; fi
  done
  local declared agent t
  declared="$(for n in $(all_names); do jq -r '.provides.reviewer_tools[]?' "$(manifest_of "$n")" 2>/dev/null; done | sort -u)"
  for agent in "$project"/.claude/agents/*.md; do
    [ -f "$agent" ] || continue
    while IFS= read -r t; do
      [ -n "$t" ] || continue
      if printf '%s\n' "$declared" | grep -qxF -- "$t"; then ok "$(clean "${agent##*/} tool $t is declared by a capability")"
      else warn "$(clean "${agent##*/} lists $t, which no capability manifest declares")"; fi
    done < <(agent_tools "$agent" | grep '^mcp__' || true)
  done
  echo "doctor: $fails failed, $warns warnings"
  [ "$fails" -eq 0 ]
}

case "$cmd" in
  list) do_list ;; validate) do_validate ;; install) do_install ;; status) do_status ;; uninstall) do_uninstall ;; run) do_run ;; doctor) do_doctor ;;
  setup) . "$CAPS/_lib/setup.sh"; do_setup ;;
esac
