#!/usr/bin/env bash
. "$CAPS/_lib/ask.sh"

setup_scope() { jq -r .scope "$(manifest_of "$1")"; }

setup_names() {
  local n
  for n in $(all_names); do
    if ! validate_one "$n" >/dev/null; then echo "cap: $n has an invalid manifest, so it is not listed (run cap.sh validate)" >&2
    elif [ "$(setup_scope "$n")" != none ]; then echo "$n"
    fi
  done
}

setup_list() {
  local n i=0 state
  printf 'Capabilities for %s\n' "$project"
  for n in "$@"; do
    i=$((i+1)); state="not added"
    [ -z "$(recorded_version "$n" "$(setup_scope "$n")")" ] || state=added
    printf '  %-2s %-16s %-10s %s\n' "$i" "$n" "$state" "$(jq -r .description "$(manifest_of "$n")")"
  done
}

setup_problem() {
  local miss out
  miss="$(missing_requires "$1")"
  if [ -n "$miss" ]; then echo "missing: $miss"; return 0; fi
  jq -e '.commands.check' "$(manifest_of "$1")" >/dev/null || return 0
  out="$(run_command "$1" check </dev/null 2>&1)" || echo "${out:-the check command failed}"
}

setup_current() {
  local out
  jq -e '.commands.current' "$(manifest_of "$1")" >/dev/null || { echo '{}'; return 0; }
  out="$(run_command "$1" current </dev/null)" &&
    jq -es 'length == 1 and (.[0] | type) == "object"' >/dev/null 2>&1 <<<"$out" || return 1
  printf '%s' "$out"
}

setup_answer() {
  local i="$1" n="$2" type="$3" prompt="$4" flag="$5" def="$6" when="$7" have="$8"
  if [ "$type" = secret ]; then
    if [ "$have" = true ] && ! ask_confirm "$prompt is already set. Replace it?"; then return 0; fi
    ask_value secret "$prompt (hidden)" || return 1
    secrets[i]="$ASK_ANSWER"
    return 0
  fi
  ask_value "$type" "$prompt" "$def" || return 1
  summary+=("$n: $prompt: $ASK_ANSWER")
  if [ "$type" != yesno ]; then arg_owner+=("$i" "$i"); arg_val+=("$flag" "$ASK_ANSWER")
  elif [ "$ASK_ANSWER" = "$when" ]; then arg_owner+=("$i"); arg_val+=("$flag")
  fi
}

setup_ask() {
  local i="$1" n="$2" m cur type prompt flag def when have
  m="$(manifest_of "$n")"
  cur="$(setup_current "$n")" || refuse "$n: its current command did not print one JSON object, so nothing was installed"
  printf '\n%s\n' "$n" >&2
  jq -r '.setup.notes[]? | "  \(.)"' "$m" >&2
  while IFS= read -r -d '' type <&3; do
    IFS= read -r -d '' prompt <&3; IFS= read -r -d '' flag <&3
    IFS= read -r -d '' def <&3; IFS= read -r -d '' when <&3; IFS= read -r -d '' have <&3
    setup_answer "$i" "$n" "$type" "$prompt" "$flag" "$def" "$when" "$have" || return 1
  done 3< <(jq -j --argjson cur "$cur" '
    def clean: tostring | if test("[[:cntrl:]]") then "" else . end;
    .setup.questions[]? | (.type, .ask, .flag // "", ($cur[.id] // .default // "" | clean), .when // "", ($cur[.id] == true | tostring)) | ., "\u0000"' "$m")
}

setup_check() {
  local n problem
  ready=(); missing=0
  printf '\nChecking what they need\n'
  for n in "$@"; do
    problem="$(setup_problem "$n")"
    if [ -z "$problem" ]; then ready+=("$n"); printf '  %-16s ok\n' "$n"; continue; fi
    missing=1
    printf '  %-16s %s\n' "$n" "${problem//$'\n'/$'\n'                   }"
    printf '  %-16s Install or start it, then run this again.\n' ""
  done
}

setup_install() {
  local i j n args failed=""
  for i in "${!ready[@]}"; do
    n="${ready[i]}"; args=()
    for ((j = 0; j < ${#arg_val[@]}; j++)); do [ "${arg_owner[j]}" != "$i" ] || args+=("${arg_val[j]}"); done
    bash "$CAPS/cap.sh" install "$n" --project "$project" -- ${args[@]+"${args[@]}"} \
      < <([ -z "${secrets[i]+set}" ] || printf '%s\n' "${secrets[i]}") || failed="$failed $n"
  done
  [ -z "$failed" ] || { echo "cap: not installed:$failed" >&2; return 1; }
}

setup_stop() { echo "cap: nothing installed"; exit "$1"; }

do_setup() {
  local names=() ready=() secrets=() arg_owner=() arg_val=() summary=() picked=() missing=0 n i list
  resolve_project
  for n in project local; do check_record_path "$(record_file "$n")"; done
  for n in $(setup_names); do names+=("$n"); done
  [ "${#names[@]}" -gt 0 ] || refuse "there is no capability to set up"
  setup_list "${names[@]}"
  ask_pick "${#names[@]}" $'\nAdd which? (for example 1 3, or q to quit): ' || setup_stop 0
  for i in $ASK_ANSWER; do picked+=("${names[i-1]}"); done
  setup_check "${picked[@]}"
  [ "${#ready[@]}" -gt 0 ] || setup_stop 1
  if [ "$missing" = 1 ]; then
    list="$(printf ', %s' "${ready[@]}")"
    ask_confirm $'\n'"Continue with ${list#, } only?" || setup_stop 1
  fi
  for i in "${!ready[@]}"; do setup_ask "$i" "${ready[i]}" || setup_stop "$missing"; done
  printf '\nSummary for %s\n' "$project"
  for n in "${ready[@]}"; do
    printf '  install %s\n' "$n"
    jq -r '.setup.notes[]? | "    \(.)"' "$(manifest_of "$n")"
  done
  [ "${#summary[@]}" -eq 0 ] || printf '  %s\n' "${summary[@]}"
  ask_confirm "Install?" || setup_stop "$missing"
  setup_install || exit 1
  exit "$missing"
}
