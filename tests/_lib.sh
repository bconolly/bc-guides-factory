check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
absent() { grep -q "$@"; [ $? -eq 1 ]; }
no_yaml_breaks() { LC_ALL=C absent -aP '\r|\xc2\x85|\xe2\x80[\xa8\xa9]' "$1"; }
plain_yaml() {
  no_yaml_breaks "$1" &&
    LC_ALL=C absent -aP '\x00|(^|[\[{,])[ \t]*(-[ \t]+)*\?|\\(x[0-9A-Fa-f]{2}|u[0-9A-Fa-f]{4}|U[0-9A-Fa-f]{8})|"[^"]*\\$|"[^"]*\\[^"]*"[ \t]*:|!\S*binary' "$1"
}
uses_ends_on_its_line() {
  LC_ALL=C awk 'col && !/^[ \t]*$/ { match($0, /^[ \t]*/); if (RLENGTH >= col && $0 !~ /^[ \t]*#/) more = 1; col = 0 }
    /^ +(- )?uses:/ { col = index($0, "uses") }
    END { exit more }' "$1"
}
actions_pinned() {
  local line='^ +(- )?uses: [A-Za-z0-9_.-]+/[A-Za-z0-9_./-]+@[0-9a-f]{40}' end='$' uses
  [ -z "${2:-}" ] || end='( +#.*)?$'
  plain_yaml "$1" && uses=$(LC_ALL=C grep -ai uses "$1") && LC_ALL=C absent -avE "$line$end" <<<"$uses" && uses_ends_on_its_line "$1"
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
export -f absent no_yaml_breaks plain_yaml uses_ends_on_its_line actions_pinned no_gate in_order report_after_sbom
