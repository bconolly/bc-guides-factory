check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
absent() { grep -q "$@"; [ $? -eq 1 ]; }
refused() { printf '%q:%s %s\n' "$1" "${3:+$3:}" "$2" >&2; return 1; }
no_line() {
  local at status
  { at=$(LC_ALL=C grep -anP -m1 "$2"); status=$?; } 2>/dev/null
  [ "$status" -eq 1 ] || { [ "$status" -ne 0 ] || refused "$1" "$3" "${at%%:*}"; return 1; }
}
no_yaml_breaks() { no_line "$1" '\r|\xc2\x85|\xe2\x80[\xa8\xa9]' 'a line break other than LF' <"$1"; }
outside_run_text() {
  LC_ALL=C awk 'col { match($0, /^ */); if (RLENGTH >= col || /^[ \t]*$/) { print ""; next } col = 0 }
    { print }
    /^ *(- )?run: [|>][-+0-9]*$/ { col = index($0, "run") }' "$1"
}
plain_yaml() {
  local node='(?:^[ \t]*(?:-[ \t]+)*|:[ \t]+)(?:&\S*[ \t]+)*'
  local closed='(?:"[^"\\]*"|'\''[^'\'']*'\''|\[[^][{}"'\''!#]*\]|\{[^][{}"'\''!#]*\})[ \t]*(?:#.*)?$'
  no_yaml_breaks "$1" &&
    no_line "$1" '\x00|\xef\xbb\xbf' 'a NUL byte or a byte order mark' <"$1" &&
    no_line "$1" '(^|[\[{,])[ \t]*(-[ \t]+)*\?' 'a ? key' <"$1" &&
    no_line "$1" '\\(x[0-9A-Fa-f]{2}|u[0-9A-Fa-f]{4}|U[0-9A-Fa-f]{8})' 'an escape' <"$1" &&
    no_line "$1" '"[^"]*\\[^"]*"[ \t]*:' 'an escaped key' <"$1" &&
    no_line "$1" '^(---|\.\.\.|%)' 'a document marker or directive' <"$1" &&
    outside_run_text "$1" | no_line "$1" "$node!" 'a tag' &&
    outside_run_text "$1" | no_line "$1" "$node(?!$closed)[\"'\\[{]" 'a quoted value or a list that is not flat and closed at the end of its line'
}
uses_ends_on_its_line() {
  local at
  at=$(LC_ALL=C awk 'col && !/^[ \t]*$/ { match($0, /^[ \t]*/); if (RLENGTH >= col && $0 !~ /^[ \t]*#/) { print NR; exit 1 } col = 0 }
    /^ +(- )?uses:/ { col = index($0, "uses") }' "$1") || refused "$1" 'a uses: value that goes on to the next line' "$at"
}
actions_pinned() {
  local part='(?!\.\.?[/@])[A-Za-z0-9_.-]+' end='$' line
  [ -z "${2:-}" ] || end='( +#.*)?$'
  line="^ +(- )?uses: [A-Za-z0-9][A-Za-z0-9-]*(/$part)+@[0-9a-f]{40}$end"
  plain_yaml "$1" && { LC_ALL=C grep -aqi uses "$1" || refused "$1" 'no uses: line'; } &&
    no_line "$1" "^(?!$line)(?=.*(?i:uses))" 'a line holding uses that is not a plain pinned uses: key' <"$1" &&
    uses_ends_on_its_line "$1"
}
no_gate() { absent -iE 'thresholds|fail-under|fail-uncovered|"break"[[:space:]]*:|(^|[[:space:]])break[[:space:]]*:' "$1"; }
in_order() {
  local file=$1 last=0 at text; shift
  for text; do
    at=$(grep -nF -- "$text" "$file" | head -1 | cut -d: -f1)
    [ -n "$at" ] && [ "$at" -gt "$last" ] || return 1
    last=$at
  done
}
report_after_sbom() {
  in_order "$1" 'name: sbom-rust' 'Install mutation and coverage tools' 'Mutation testing on changed code' 'Coverage summary, Rust' &&
    in_order "$1" 'name: sbom-web' 'Coverage summary, web' 'Mutation testing on changed files'
}
export -f absent refused no_line no_yaml_breaks outside_run_text plain_yaml uses_ends_on_its_line actions_pinned no_gate in_order report_after_sbom
