#!/usr/bin/env bash
set -u -o pipefail
export LC_ALL=C
failed=0
fail() { printf 'CLOSE: %s\n' "$1"; failed=1; }
report_each() {
  local IFS=$'\n' line ended=0
  set -f
  for line in $1; do
    case $line in END) ended=1 ;; 'REMOVED: '*) echo "$line" || failed=1 ;; *) fail "$line" ;; esac
  done
  set +f
  [ "$ended" = 1 ] || fail "the $2 check did not finish"
}

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || { fail 'cannot find the folder of this script'; exit 1; }
unset -f item_id_valid item_first_link item_no_link_below
. "$here/../../hooks/item-dir.sh" 2>/dev/null && declare -F item_id_valid item_first_link item_no_link_below >/dev/null || { fail 'cannot load hooks/item-dir.sh'; exit 1; }
unset IS_ID_AWK
. "$here/../build-slice/plan-slices.sh" 2>/dev/null && [ -n "${IS_ID_AWK:-}" ] || { fail 'cannot load build-slice/plan-slices.sh'; exit 1; }
id=${1:-}
[[ $# == 1 ]] && item_id_valid "$id" || { fail 'give one item id of letters, digits, . _ or -, not starting with -'; exit 1; }
root=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)} || root=""
{ [ -n "$root" ] && cd "$root" 2>/dev/null; } || { fail 'no project root'; exit 1; }
items=docs/plan/items
live=$items/$id
done_dir=docs/plan/archive/$id

plain() { [ ! -L "$1" ] && [ -f "$1" ] && [ -r "$1" ]; }
present() { [ -e "$1" ] || [ -L "$1" ]; }
need() { plain "$1" || { fail "$1 is missing, a link, not a regular file or unreadable"; return 1; }; }
clean() { tr '\000' '\001' | awk '{ sub(/\r$/, ""); if (/[\001\r]/) exit 1 }'; }
need_record() { need "$1" && { clean <"$1" || { fail "$1 holds a NUL byte or a CR inside a line"; return 1; }; }; }
marker_line() { sed -n "$1p" "$2" | tr -d '\r \t'; }

ROWS_AWK="$IS_ID_AWK"'
  function strip(s) { sub(/\r$/, "", s); gsub(/^[ \t`*_]+|[ \t`*_]+$/, "", s); return s }
  function unpiped() { return $0 ~ /^[ \t]*[`*_]*[A-Za-z0-9._-]+[`*_]*[ \t]*\|/ }
  function is_row(name, strict) {
    if ($0 ~ /^[ \t]*\|/) return $0 !~ /^[ \t]*\|[ \t:|\r-]*$/
    if (strict ? index($0, "|") : unpiped()) print name " line " FNR " holds | but does not start with it"
    return 0
  }'

check_places() {
  local p
  for p in docs docs/plan docs/plan/archive "$items"; do
    ! item_first_link . "$p" || fail "$item_link is a symbolic link"
  done
  ! present "$items" || { [ -d "$items" ] && [ -x "$items" ]; } || fail "$items is not a folder that can be searched"
  ! present "$live" || fail "$live still exists: move the whole folder to $done_dir"
}

check_archive() {
  local f
  if [ -L "$done_dir" ] || [ ! -d "$done_dir" ]; then fail "$done_dir is not a folder of its own"; return; fi
  item_no_link_below "$done_dir"
  case $? in 0) ;; 1) fail "$done_dir holds a symbolic link at $item_link" ;; *) fail "$done_dir cannot be listed" ;; esac
  for f in APPROVED plan.md progress.md deferred.md; do need_record "$done_dir/$f"; done
}

check_tasks() {
  local out
  plain "$done_dir/plan.md" && plain "$done_dir/progress.md" || return 0
  out=$(awk -F'|' "$ROWS_AWK"'
    FILENAME == ARGV[1] {
      sub(/\r$/, "")
      if ($0 ~ /^[ \t]*(```|~~~)/) { fence = !fence; next }
      if (fence) next
      if ($0 ~ /^## /) { tasks = (tolower($0) ~ /^## slices and tasks/); next }
      if (!tasks || !is_row("plan.md")) next
      id = strip($2); h = tolower(id)
      if (h == "task id" || h == "task" || h ~ /^\(example\)/) next
      if (!is_id(id)) print "plan.md line " FNR " has no readable task id"
      else if (!(id in planned)) { planned[id] = 1; order[++n] = id }
      next
    }
    {
      if ($0 ~ /^[ \t]*\|/) table = FNR
      else if ($0 ~ /^[A-Za-z0-9._-]+ removed by owner: ".*"[ \t\r]*$/) {
        words = $0; sub(/^[^"]*"/, "", words); sub(/"[ \t\r]*$/, "", words)
        if (words ~ /[^ \t\r"]/) { id = $0; sub(/ .*/, "", id); noted[++notes] = id; at[notes] = FNR; next }
      }
      else if ($0 ~ /^repro-(before|after): "/) next
      if (!is_row("progress.md", 1)) next
      id = strip($2); state = tolower(strip($3))
      if (!rows++ && tolower(id) ~ /^task( id)?$/ && state ~ /^stat(e|us)$/) next
      if ($2 ~ /^[ \t]*slice /) next
      if (!is_id(id)) { print "progress.md line " FNR " has no readable task id"; next }
      if (id in seen) print "task " id " has more than one row in progress.md"
      seen[id] = 1
      if (state != "done") open_as[id] = state ~ /^[a-z-]+$/ ? state : "in an unknown state"
    }
    END {
      for (i = 1; i <= notes; i++) {
        if (!table || at[i] < table) continue
        if (!(noted[i] in removed)) print "REMOVED: " noted[i]
        removed[noted[i]] = 1
      }
      for (id in open_as) if (!(id in removed)) print "task " id " is " open_as[id] ", not done"
      if (fence) print "plan.md has a code block that is never closed"
      if (!n) print "plan.md names no task under ## Slices and tasks"
      for (i = 1; i <= n; i++) if (!(order[i] in seen) && !(order[i] in removed)) print "task " order[i] " has no row in progress.md"
      print "END"
    }' "$done_dir/plan.md" "$done_dir/progress.md") || fail "the task rows in $done_dir cannot be read"
  report_each "$out" task
}

check_findings() {
  local out file=$done_dir/deferred.md
  plain "$file" || return 0
  if plain "$done_dir/progress.md"; then
    out=$(bash "$here/../build-slice/check-deferred.sh" "$file" "$done_dir/progress.md" 2>/dev/null) ||
      fail "check-deferred.sh does not accept $file${out:+ ($out)}"
  fi
  out=$(awk -F'|' "$ROWS_AWK"'
    is_row("deferred.md", 1) {
      id = strip($2); state = strip($6)
      if (!rows++ && NF == 7 && id == "id" && state == "status") { header = 1; next }
      if (state == "open" || state ~ /^planned([ \t]|$)/) {
        sub(/[ \t].*/, "", state)
        print "finding " (is_id(id) ? id : "on line " FNR) " is " state
      }
    }
    END { if (!header) print "deferred.md has no table header (id ... status)"; print "END" }' "$file") || fail "$file cannot be read"
  report_each "$out" finding
}

check_item_marker() {
  local marker=$done_dir/APPROVED plan=$done_dir/plan.md hash
  plain "$marker" && plain "$plan" || return 0
  hash=$(git hash-object --no-filters -- "$plan" 2>/dev/null) || hash=""
  [ -n "$hash" ] && [ "$(marker_line 2 "$marker")" = "$hash" ] && [ "$(marker_line 3 "$marker")" = "$id" ] ||
    fail "$marker does not match $plan and the id $id: approve the plan again"
}

check_shared() {
  local f
  for f in docs/plan/{intent,architecture,security}.md; do need "$f"; done
}

check_design() {
  local out file=$done_dir/progress.md
  plain "$file" || return 0
  out=$(awk -v file="$file" '
    /^design accepted/ { n++; line = $0 }
    END {
      if (!n) print file " has no design accepted line: ask the owner about the shared design changes"
      else if (n > 1) print file " has more than one design accepted line"
      else if (line !~ /^design accepted, [0-9][0-9]\/[0-9][0-9]\/[0-9][0-9][0-9][0-9]: ".*"[ \t\r]*$/)
        print file " has a design accepted line that is not \047design accepted, <dd/mm/yyyy>: \"<words>\"\047"
      else {
        sub(/^[^"]*"/, "", line); sub(/"[ \t\r]*$/, "", line)
        if (line !~ /[^ \t\r"]/) print file " has a design accepted line with no words"
      }
      print "END"
    }' "$file") || fail "$file cannot be read"
  report_each "$out" design
}

check_places
check_archive
if [ ! -L "$done_dir" ]; then check_tasks; check_findings; check_item_marker; check_design; fi
check_shared
[ "$failed" = 0 ] || exit 1
echo "CLOSE CHECK: ok"
