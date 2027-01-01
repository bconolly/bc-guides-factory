check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
absent() {
  local a value='' pattern='' file='' ended='' text
  for a; do
    if [ -n "$value" ]; then value=''; continue; fi
    case $ended$a in
      --) ended=1; continue ;;
      -?*)
        [[ $a =~ ^-[EFPaivx]*(e?)$ ]] || return 1
        [ -z "${BASH_REMATCH[1]}" ] || value=1 pattern=1
        continue ;;
    esac
    if [ -z "$pattern" ]; then pattern=1; elif [ "$a" = - ]; then return 1; else file=1; fi
  done
  if [ -n "$file" ]; then grep -q "$@"; else
    [ ! -t 0 ] && ! LC_ALL=C IFS= read -r -d '' text && [[ $text == *[!$'\n']* ]] || return 1
    grep -q "$@" < <(printf %s "$text")
  fi
  [ $? -eq 1 ]
}
split_part() {
  local suite n
  suite=${1#ARMATURE_}; suite=$(tr A-Z a-z <<<"${suite%_PART}")
  n=$(sed -n "s/^split=.*[ ']$suite:\([2-9]\)[ '].*/\1/p" "${BASH_SOURCE[0]%/*}/run-all.sh")
  PART=${!1-}
  [ -z "${!1+set}" ] || [[ $PART =~ ^[1-9]$ && $PART -le $n ]] || { echo "$1 must be 1 to $n, or unset, got '$PART'" >&2; exit 2; }
  unset "$1"
}
in_part() { [ -z "$PART" ] || [ "$PART" = "$1" ]; }
refused() { printf '%q:%s %s\n' "$1" "${3:+$3:}" "$2" >&2; return 1; }
no_line() {
  local at status
  { at=$(LC_ALL=C grep -anP -m1 "$2"); status=$?; } 2>/dev/null
  [ "$status" -ne 1 ] || return 0
  [ "$status" -eq 0 ] || { refused "$1" 'the search failed; accepted: a readable file'; return 1; }
  refused "$1" "$3" "${at%%:*}"
}
no_yaml_breaks() { no_line "$1" '\r|\xc2\x85|\xe2\x80[\xa8\xa9]' 'a line break other than LF; accepted: LF line endings' <"$1"; }
outside_block_text() {
  LC_ALL=C awk -v keep="${2:-}" 'function uncommented(s, any,   i, c, q, shut, start, after, t) {
      start = 1
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1); after = substr(s, i + 1, 1)
        if (q != "") {
          if (q == "\"" && c == "\\") i++
          else if (c == q && q == "\047" && after == q) i++
          else if (c == q) { q = ""; shut = i }
        }
        else if (c == " " || c == "\t") continue
        else if (c == "#" && (i == 1 || substr(s, i - 1, 1) ~ /[ \t]/)) { t = substr(s, 1, i - 1); sub(/[ \t]+$/, "", t); return t }
        else if ((start || any) && (c == "\"" || c == "\047")) { q = c; start = 0 }
        else if (start && (c == "&" || c == "!")) while (i < length(s) && substr(s, i + 1, 1) !~ /[ \t]/) i++
        else if (!(start && c == "-" && after ~ /^[ \t]?$/)) start = c ~ /[[{,]/ || (c == ":" && (after ~ /^[ \t]?$/ || i == shut + 1))
      }
      return s
    }
    col { match($0, /^ */); if (RLENGTH >= col || /^[ \t]*$/) { print (keep == "" ? "" : uncommented($0, 1)); next } col = 0 }
    /^[ \t]*#/ { print ""; next }
    { code = uncommented($0); print code }
    code ~ /^ *(- +)?[A-Za-z0-9_.-]+: [|>][-+0-9]*$/ { match(code, /^ *(- +)?/); col = RLENGTH + 1 }' "$1" || refused "$1" 'the file cannot be read; accepted: a readable file'
}
awk_rules() {
  local at
  at=$(LC_ALL=C awk 'function no(why, form) { print NR ":" why "; accepted: " form; bad = 1; exit }
    function carried() {
      if (!held || /^[ \t]*$/) return
      match($0, /^[ \t]*/)
      if (RLENGTH >= held && $0 !~ /^[ \t]*#/) no(what " value that goes on to the next line", "the whole value on one line")
      held = 0
    }'"$2"' END { exit bad }') && return 0
  refused "$1" "${at#*:}" "${at%%:*}"
}
plain_yaml() {
  local node='(?:^[ \t]*(?:-[ \t]+)*|:[ \t]+)(?:&[^ \t]*[ \t]+)*' quoted='(?:"[^"\\]*"|'\''[^'\'']*'\'')' outside text
  local item="(?:[ \t]*$quoted[ \t]*|[^][{}\"'!#,]*)"
  local closed="(?:$quoted|\\[(?:$item(?:,|(?=\\])))*\\]|\\{[^][{}\"'!#]*\\})[ \t]*\$"
  no_yaml_breaks "$1" &&
    no_line "$1" '\x00|\xef\xbb\xbf' 'a NUL byte or a byte order mark; accepted: plain UTF-8 text' <"$1" &&
    text=$(outside_block_text "$1" keep) &&
    no_line "$1" '(^|[\[{,])[ \t]*(-[ \t]+)*\?' 'a ? key; accepted: key: value on one line' <<<"$text" &&
    no_line "$1" '\\(x[0-9A-Fa-f]{2}|u[0-9A-Fa-f]{4}|U[0-9A-Fa-f]{8})' 'an escape; accepted: the character itself' <<<"$text" &&
    no_line "$1" '"[^"]*\\[^"]*"[ \t]*:' 'an escaped key; accepted: a bare key' <<<"$text" &&
    no_line "$1" '^(---|\.\.\.|%)' 'a document marker or directive; accepted: one document without them' <"$1" || return 1
  outside=$(outside_block_text "$1") || return 1
  no_line "$1" "$node!" 'a tag; accepted: the value without one' <<<"$outside" &&
    no_line "$1" "$node(?!$closed)[\"'\\[{]" 'a quoted value or a list that is not flat and closed at the end of its line; accepted: a bare key, and a value, a list of plain or quoted items or a plain {map}, closed on one line' <<<"$outside"
}
uses_ends_on_its_line() {
  awk_rules "$1" '{ carried() } /^ +(- )?uses:/ { held = index($0, "uses"); what = "a uses:" }' <"$1"
}
images_pinned() {
  local outside
  outside=$(outside_block_text "$1") || return 1
  awk_rules "$1" '
    function pinned(   v) { v = $0; sub(/^.*@sha256:/, "", v); return length(v) == 64 }
    BEGIN {
      at = "(^[ \t]*(-[ \t]+)*|[[{,][ \t]*)(&[^ \t]*[ \t]+)*"
      key = at "[\"\047]?(image|container|services)[\"\047]?[ \t]*:"; block = "^[ \t]*(-[ \t]+)*(&[^ \t]*[ \t]+)*"; flow = "[[{]([^][{}]*,|([^][{}\"\047]|\"[^\"]*\"|\047[^\047]*\047)*,)?[ \t]*(&[^ \t]*[ \t]+)*"; end = ":([ \t]|$)"
      alias = block "[*][^ \t]+[ \t]*" end "|" flow "[*][^ \t]+[ \t]*:"
      merged = block "(<<[ \t]*|([^:]|:[^ \t])*[$][{][{].*)" end "|" flow "<<[ \t]*:"
      ref = " [A-Za-z0-9][A-Za-z0-9._:\\/-]*@sha256:[0-9a-f]+$"
      rest = "[ \t]*$"
    }
    /^[ \t]*$/ { next }
    {
      carried()
      match($0, /^[ \t]*/); ind = RLENGTH
      if (open && ind >= open && $0 !~ /^[ \t]*[A-Za-z0-9_.-]+:([ \t]|$)/) no("a container or service that is not a block of keys", "key: value lines below it")
      open = 0
      while (n && ind < svc[n]) n--
      for (i = 1; i <= n; i++) {
        if (!child[i]) child[i] = ind
        if (ind <= child[i]) {
          if ($0 !~ ("^[ \t]*[A-Za-z0-9_.-]+:([ \t]+&[^ \t]+)?" rest)) no("a service that is not a block of keys", "the name and a colon alone, its keys below")
          open = ind + 1
        }
      }
    }
    $0 ~ alias { no("an alias as a key", "the key written out") }
    $0 ~ merged && !/^[ \t]*(-[ \t]+)+(&[^ \t]*[ \t]+)*("[^"\\]*"|\047[^\047]*\047)[ \t]*$/ { no("a merge or expression key", "the keys written out") }
    tolower($0) ~ key {
      if ($0 ~ ("^[ \t]*services:" rest)) { svc[++n] = index($0, "s"); child[n] = 0 }
      else if ($0 ~ /^[ \t]*services:/) no("a services: value on its line", "services: alone, each service a block below")
      else if ($0 ~ ("^[ \t]*container:" rest)) open = index($0, "c")
      else if ($0 ~ ("^[ \t]*(-[ \t]+)?(image|container):" ref) && pinned()) { match($0, /[ic]/); held = RSTART; what = $0 ~ /image:/ ? "an image:" : "a container:" }
      else no("an image not pinned by its digest", "image: or container: name@sha256:<64 hex> unquoted on one line, or a bare container: with image: below")
    }' <<<"$outside"
}
read_only() {
  local text
  plain_yaml "$1" || return 1
  awk_rules "$1" 'tolower($0) ~ /permissions/ && ++seen > 1 { no("a second mention of permissions", "one mention, the top-level block") }' <"$1" &&
    text=$(outside_block_text "$1" keep) || return 1
  awk_rules "$1" '
    !s { t = $0; gsub(/"[^"\\]*"|\047[^\047]*\047/, "", t); if (t ~ /["\047]/) no("a quote before the permissions block that does not pair on its line", "every quote closed on its line") }
    s == 2 && !/^[ \t]*$/ { if (/^[ \t]/) no("the permissions block holds more than contents: read", "nothing else in the block"); s = 3 }
    s == 1 && !/^[ \t]*$/ { if ($0 != "  contents: read") no("the permissions block is not contents: read", "two spaces and contents: read"); s = 2 }
    /^permissions:$/ { s = 1 }
    /:[ \t]*["\047]?write/ { no("write access", "read access only") }
    END { if (!bad && s < 2) { print ":no top-level permissions block; accepted: a top-level permissions: block holding contents: read"; bad = 1 } }' <<<"$text"
}
actions_pinned() {
  local part='(?!\.\.?[/@])[A-Za-z0-9_.-]+' end='$' line
  [ -z "${2:-}" ] || end='([ \t]+#.*)?$'
  line="^ +(- )?uses: [A-Za-z0-9][A-Za-z0-9-]*(/$part)+@[0-9a-f]{40}$end"
  local form='accepted: uses: owner/repo@<40 hex> on its own line'
  plain_yaml "$1" &&
    no_line "$1" "^(?!$line)(?=.*(?<![A-Za-z])(?i:uses)(?![A-Za-z]))" "a line holding uses that is not a plain pinned uses: key; $form" <"$1" &&
    { LC_ALL=C grep -aqP "$line" "$1" || refused "$1" 'no uses: line; accepted: at least one uses: owner/repo@<40 hex>'; } &&
    uses_ends_on_its_line "$1" && images_pinned "$1"
}
unconverted() {
  local root=$1 f=$2 empty=$3 raw stored dir blob out
  raw=$(git -C "$root" hash-object --no-filters -- "$f") && stored=$(git -C "$root" hash-object --path="$f" -- "$f") && [ "$raw" = "$stored" ] &&
    dir=$(git -C "$root" rev-parse --absolute-git-dir) && blob=$(git -C "$root" rev-parse --verify ":0:$f") &&
    out=$(set -o pipefail; git -C "$empty" --git-dir="$dir" --work-tree="$empty" cat-file --filters ":0:$f" | git -C "$root" hash-object --stdin --no-filters) &&
    [ "$out" = "$blob" ]
}
committed_as_read() {
  local root=$1 f empty listed='' n=0 verdict=0
  [ -e "$root/.git" ] || return 0
  empty=$(mktemp -d) || { refused "$root" 'cannot compare without an empty folder; accepted: a writable temporary folder'; return 1; }
  while IFS= read -r -d '' f; do
    case $f in /*) listed=${f#/}; continue ;; esac
    n=$((n+1))
    unconverted "$root" "$f" "$empty" ||
      { refused "$root/$f" 'git would commit or check out other bytes, or cannot tell; accepted: a readable file that no .gitattributes rule converts'; verdict=1; }
  done < <(git -C "$root" ls-files -z -- ':(glob)**/.github/workflows/**'; printf '/%s\0' "$?")
  rm -rf "$empty"
  [ "$listed" = 0 ] || { refused "$root" 'git cannot list the tracked files; accepted: a working repository'; return 1; }
  [ "$n" -gt 0 ] || { refused "$root" 'no tracked workflow; accepted: at least one under .github/workflows/'; return 1; }
  return "$verdict"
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
no_ctrl() { ! LC_ALL=C grep -q $'[\x01-\x08\x0b-\x1f\x7f]'; }
export -f absent unconverted committed_as_read refused no_line no_yaml_breaks outside_block_text awk_rules plain_yaml uses_ends_on_its_line images_pinned read_only actions_pinned no_gate in_order report_after_sbom no_ctrl
UNPRIV=(); [ "$(id -u)" != 0 ] || UNPRIV=(setpriv --reuid=65534 --regid=65534 --clear-groups)
permissions_bind() {
  chmod 755 "$1" && : > "$1/locked" && chmod 000 "$1/locked" &&
    ${UNPRIV[@]+"${UNPRIV[@]}"} test -x "$1" -a ! -r "$1/locked"
}
hand_over() { [ "${#UNPRIV[@]}" = 0 ] || chown -R 65534:65534 "$1"; }
take_back() { [ "${#UNPRIV[@]}" = 0 ] || chown -R "$(id -u):$(id -g)" "$1"; }
drop_scratch() { chmod -R u+rwX "$1" 2>/dev/null; rm -rf "$1"; }
tree_of() { (cd "$1" && find . -type f -exec sha256sum {} + | LC_ALL=C sort && find . | LC_ALL=C sort); }
skill_cmd() { local c; c=$(grep -o '`[^`]*`' "$1" | grep -F -- "$2") && [[ $c != *$'\n'* ]] && c=${c#\`} && printf '%s\n' "${c%\`}"; }
ROOT_AT='"$h" > docs/plan/APPROVED'; ITEM_AT='"$b" > docs/plan/items/<id>/APPROVED'
ARCH_AT='mkdir -p docs/plan/archive'; LEGACY_AT='mkdir -p docs/plan && printf'
PLAN_AT='> docs/plan/items/<id>/plan.md'; SEC_AT='> docs/plan/items/<id>/security.md'
CLR=.claude/skills/plan-approval/check-links.sh
DESIGN_LINE='design accepted, 30/12/2026: "Yes, close it"'
sign_design() { printf '\n%s\n' "$DESIGN_LINE" >> "$1"; }
unsign_design() { sed -i.bak '/^design accepted/d' "$1" && rm -f -- "$1.bak"; }
own_git_env() { export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null; unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE; }
fake_git() {
  local dir=$1 real; real=$(command -v git) || return 1
  printf '#!/bin/sh\ncase "$*" in %s) "%s" "$@"; exit 1 ;; esac\nexec "%s" "$@"\n' "${2// /\\ }" "$real" "$real" > "$dir/git" &&
    chmod +x "$dir/git" && "$dir/git" --version >/dev/null
}
cl_install() { mkdir -p "$1/.claude/hooks" "$1/.claude/skills/plan-approval" && cp "$ROOT/template/.claude/hooks/item-dir.sh" "$1/.claude/hooks/" && cp "$ROOT/template/$CLR" "$1/$CLR"; }
PHEAD=$'# Plan\n\n## Slices and tasks\n\n| Task id | Name | Slice | AC ids | Files | Size | Properties |\n|---|---|---|---|---|---|---|'
GHEAD=$'| task | state | turn | verdicts |\n|---|---|---|---|'
DHEAD=$'| id | task | finding | reviewer | status |\n|----|------|---------|----------|--------|'
prow() { printf '| %s | name | S1 First slice | AC-1 | a | 1 | n/a |' "$1"; }
grow() { printf '| %s | %s | 1 | base: %s, code: PASS, sec: PASS |' "$1" "$2" "${3:-x}"; }
edited() { local file=$1; shift; sed "$@" "$file" > "$Y/edited" || return 1; cmp -s "$file" "$Y/edited"; [ $? -eq 1 ]; }
status_is() { local want=$1; shift; "$@"; [ $? -eq "$want" ]; }
verdict() { status_is "$1" bash -c "$2; $3 \"\$1\"" _ "$4"; }
edit_verdict() { local want=$1 functions=$2 validator=$3 why; shift 3; edited "$@" || return 1; why=$(verdict "$want" "$functions" "$validator" "$Y/edited" 2>&1) || { printf '%s\n' "$why" >&2; return 1; }; }
edit_refused() { edit_verdict 1 "$@"; }
edit_accepted() { edit_verdict 0 "$@"; }
