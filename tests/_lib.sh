check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
absent() { grep -q "$@"; [ $? -eq 1 ]; }
refused() { printf '%q:%s %s\n' "$1" "${3:+$3:}" "$2" >&2; return 1; }
no_line() {
  local at status
  { at=$(LC_ALL=C grep -anP -m1 "$2"); status=$?; } 2>/dev/null
  [ "$status" -ne 1 ] || return 0
  [ "$status" -eq 0 ] || { refused "$1" 'the search failed; accepted: a readable file'; return 1; }
  refused "$1" "$3" "${at%%:*}"
}
no_yaml_breaks() { no_line "$1" '\r|\xc2\x85|\xe2\x80[\xa8\xa9]' 'a line break other than LF; accepted: LF line endings' <"$1"; }
outside_run_text() {
  LC_ALL=C awk 'col { match($0, /^ */); if (RLENGTH >= col || /^[ \t]*$/) { print ""; next } col = 0 }
    /^[ \t]*#/ { print ""; next }
    { print }
    /^ *(- )?run: [|>][-+0-9]*$/ { col = index($0, "run") }' "$1" || refused "$1" 'the file cannot be read; accepted: a readable file'
}
awk_rules() {
  local at
  at=$(LC_ALL=C awk 'function no(why) { print NR ":" why; bad = 1; exit }'"$3") && return 0
  refused "$1" "${at#*:}; accepted: $2" "${at%%:*}"
}
plain_yaml() {
  local node='(?:^[ \t]*(?:-[ \t]+)*|:[ \t]+)(?:&\S*[ \t]+)*' quoted='(?:"[^"\\]*"|'\''[^'\'']*'\'')' outside
  local item="(?:[ \t]*$quoted[ \t]*|[^][{}\"'!#,]*)"
  local closed="(?:$quoted|\\[(?:$item(?:,|(?=\\])))*\\]|\\{[^][{}\"'!#]*\\})[ \t]*(?:#.*)?\$"
  no_yaml_breaks "$1" &&
    no_line "$1" '\x00|\xef\xbb\xbf' 'a NUL byte or a byte order mark; accepted: plain UTF-8 text' <"$1" &&
    no_line "$1" '(^|[\[{,])[ \t]*(-[ \t]+)*\?' 'a ? key; accepted: key: value on one line' <"$1" &&
    no_line "$1" '\\(x[0-9A-Fa-f]{2}|u[0-9A-Fa-f]{4}|U[0-9A-Fa-f]{8})' 'an escape; accepted: the character itself' <"$1" &&
    no_line "$1" '"[^"]*\\[^"]*"[ \t]*:' 'an escaped key; accepted: a bare key' <"$1" &&
    no_line "$1" '^(---|\.\.\.|%)' 'a document marker or directive; accepted: one document without them' <"$1" || return 1
  outside=$(outside_run_text "$1") || return 1
  no_line "$1" "$node!" 'a tag; accepted: the value without one' <<<"$outside" &&
    no_line "$1" "$node(?!$closed)[\"'\\[{]" 'a quoted value or a list that is not flat and closed at the end of its line; accepted: a bare key, and a value, a list of plain or quoted items or a plain {map}, closed on one line' <<<"$outside"
}
uses_ends_on_its_line() {
  local at
  at=$(LC_ALL=C awk 'col && !/^[ \t]*$/ { match($0, /^[ \t]*/); if (RLENGTH >= col && $0 !~ /^[ \t]*#/) { print NR; exit 1 } col = 0 }
    /^ +(- )?uses:/ { col = index($0, "uses") }' "$1") || refused "$1" 'a uses: value that goes on to the next line; accepted: the whole value on one line' "$at"
}
images_pinned() {
  local outside
  outside=$(outside_run_text "$1") || return 1
  awk_rules "$1" 'image: name@sha256:<64 hex> unquoted on one line, under container: or a service written as a block' '
    function pinned(   v) { v = $0; sub(/[ \t]+#.*$/, "", v); sub(/^.*@sha256:/, "", v); return length(v) == 64 }
    BEGIN {
      at = "(^[ \t]*(-[ \t]+)*|[[{,][ \t]*)(&[^ \t]*[ \t]+)*"
      key = at "[\"\047]?(image|container|services)[\"\047]?[ \t]*:"; alias = at "[*][^ \t]+[ \t]*:"
      ref = " [A-Za-z0-9][A-Za-z0-9._:\\/-]*@sha256:[0-9a-f]+([ \t]+#.*)?$"
    }
    /^[ \t]*$/ { next }
    {
      match($0, /^[ \t]*/); ind = RLENGTH
      if (value && ind >= value) no("an image that goes on to the next line")
      value = 0
      if (open && ind >= open && $0 !~ /^[ \t]*[A-Za-z0-9_.-]+:([ \t]|$)/) no("a container or service that is not a block of keys")
      open = 0
      if (svc && ind < svc) svc = child = 0
      if (svc) {
        if (!child) child = ind
        if (ind <= child) {
          if ($0 !~ /^[ \t]*[A-Za-z0-9_.-]+:([ \t]+&[^ \t]+)?([ \t]+#.*)?$/) no("a service that is not a block of keys")
          open = ind + 1
        }
      }
    }
    $0 ~ alias { no("an alias as a key") }
    tolower($0) ~ key {
      if ($0 ~ /^[ \t]*services:([ \t]+#.*)?$/) { svc = index($0, "s") ; child = 0 }
      else if ($0 ~ /^[ \t]*container:([ \t]+#.*)?$/) open = index($0, "c")
      else if ($0 ~ ("^[ \t]*(-[ \t]+)?(image|container):" ref) && pinned()) { match($0, /[ic]/); value = RSTART }
      else no("an image not pinned by its digest")
    }
    END { exit bad }' <<<"$outside"
}
read_only() {
  plain_yaml "$1" || return 1
  awk_rules "$1" 'one top-level permissions: block holding only contents: read, and no other mention' '
    !s && !/^[ \t]*#/ { t = $0; gsub(/"[^"\\]*"|\047[^\047]*\047/, "", t); if (t ~ /["\047]/) no("a quote before the permissions block that does not pair on its line") }
    tolower($0) ~ /permissions/ && ++n > 1 { no("a second mention of permissions") }
    s == 2 && !/^[ \t]*(#|$)/ { if (/^[ \t]/) no("the permissions block holds more than contents: read"); s = 3 }
    s == 1 && !/^[ \t]*(#|$)/ { if ($0 != "  contents: read") no("the permissions block is not contents: read"); s = 2 }
    /^permissions:$/ { s = 1 }
    /:[ \t]*["\047]?write/ { no("write access") }
    END { if (!bad && s < 2) { print ":no top-level permissions block"; bad = 1 } exit bad }' <"$1"
}
actions_pinned() {
  local part='(?!\.\.?[/@])[A-Za-z0-9_.-]+' end='$' line
  [ -z "${2:-}" ] || end='( +#.*)?$'
  line="^ +(- )?uses: [A-Za-z0-9][A-Za-z0-9-]*(/$part)+@[0-9a-f]{40}$end"
  local form='accepted: uses: owner/repo@<40 hex> on its own line'
  plain_yaml "$1" && { LC_ALL=C grep -aqi uses "$1" || refused "$1" "no uses: line; $form"; } &&
    no_line "$1" "^(?!$line)(?=.*(?i:uses))" "a line holding uses that is not a plain pinned uses: key; $form" <"$1" &&
    uses_ends_on_its_line "$1" && images_pinned "$1"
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
export -f absent refused no_line no_yaml_breaks outside_run_text awk_rules plain_yaml uses_ends_on_its_line images_pinned read_only actions_pinned no_gate in_order report_after_sbom
