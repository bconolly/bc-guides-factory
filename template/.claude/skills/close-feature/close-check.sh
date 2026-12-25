#!/usr/bin/env bash
set -u
export LC_ALL=C
failed=0
fail() { printf 'CLOSE: %s\n' "$1"; failed=1; }
report_each() {
  local line
  while IFS= read -r line; do
    case $line in '') ;; 'REMOVED: '*) echo "$line" ;; *) fail "$line" ;; esac
  done <<<"$1"
}

id=${1:-}
[[ $# == 1 && $id =~ ^[A-Za-z0-9._-]+$ && $id != . && $id != .. ]] || { fail 'give one item id of letters, digits, . _ or -'; exit 1; }
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || { fail 'cannot find the folder of this script'; exit 1; }
root=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)} || root=""
{ [ -n "$root" ] && cd "$root" 2>/dev/null; } || { fail 'no project root'; exit 1; }
items=docs/plan/items
live=$items/$id
done_dir=docs/plan/archive/$id

plain() { [ ! -L "$1" ] && [ -f "$1" ] && [ -r "$1" ]; }
present() { [ -e "$1" ] || [ -L "$1" ]; }
need() { plain "$1" || { fail "$1 is missing, a link, not a regular file or unreadable"; return 1; }; }

ROWS_AWK='
  function strip(s) { sub(/\r$/, "", s); gsub(/^[ \t`*_]+|[ \t`*_]+$/, "", s); return s }
  function is_id(s) { return s ~ /^[A-Za-z0-9._-]+$/ }
  function unpiped() { return $0 ~ /^[ \t]*[`*_]*[A-Za-z0-9._-]+[`*_]*[ \t]*\|/ }
  function is_row(name) {
    if (unpiped()) { print name " line " FNR " is a table row with no leading |"; return 0 }
    return $0 ~ /^[ \t]*\|/ && $0 !~ /^[ \t]*\|[ \t:|\r-]*$/
  }'

check_places() {
  local p
  for p in docs docs/plan docs/plan/archive "$items"; do
    [ ! -L "$p" ] || fail "$p is a symbolic link"
  done
  ! present "$items" || { [ -d "$items" ] && [ -x "$items" ]; } || fail "$items is not a folder that can be searched"
  ! present "$live" || fail "$live still exists: move the whole folder to $done_dir"
}

check_archive() {
  local f links
  if [ -L "$done_dir" ] || [ ! -d "$done_dir" ]; then fail "$done_dir is not a folder of its own"; return; fi
  links=$(find "$done_dir" -type l 2>/dev/null) || fail "$done_dir cannot be listed"
  [ -z "$links" ] || fail "$done_dir holds a symbolic link"
  for f in APPROVED plan.md progress.md; do need "$done_dir/$f"; done
  ! present "$done_dir/deferred.md" || need "$done_dir/deferred.md"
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
        if (words ~ /[^ \t\r"]/) { id = $0; sub(/ .*/, "", id); noted[++notes] = id; at[notes] = FNR }
      }
      if (!is_row("progress.md") || $2 ~ /^[ \t]*slice /) next
      id = strip($2); state = tolower(strip($3))
      if (state == "state" || state == "status") next
      if (!is_id(id)) { print "progress.md line " FNR " has no readable task id"; next }
      if (id in seen) print "task " id " has more than one row in progress.md"
      seen[id] = 1
      if (state != "done") open_as[id] = state ~ /^[a-z-]+$/ ? state : "in an unknown state"
    }
    END {
      for (i = 1; i <= notes; i++) {
        if (!table || at[i] < table) continue
        if (noted[i] in planned) removed[noted[i]] = 1
        else print "progress.md has a removal note for " noted[i] ", which is not in plan.md"
      }
      for (id in open_as) if (!(id in removed)) print "task " id " is " open_as[id] ", not done"
      if (fence) print "plan.md has a code block that is never closed"
      if (!n) print "plan.md names no task under ## Slices and tasks"
      for (i = 1; i <= n; i++)
        if (order[i] in removed) print "REMOVED: " order[i]
        else if (!(order[i] in seen)) print "task " order[i] " has no row in progress.md"
    }' "$done_dir/plan.md" "$done_dir/progress.md") || fail "the task rows in $done_dir cannot be read"
  report_each "$out"
}

check_findings() {
  local out file=$done_dir/deferred.md
  plain "$file" || return 0
  if plain "$done_dir/progress.md"; then
    out=$(bash "$here/../build-slice/check-deferred.sh" "$file" "$done_dir/progress.md" 2>/dev/null) ||
      fail "check-deferred.sh does not accept $file${out:+ ($out)}"
  fi
  out=$(awk -F'|' "$ROWS_AWK"'
    is_row("deferred.md") {
      id = strip($2); state = strip($6)
      if (state == "open" || state ~ /^planned([ \t]|$)/) {
        sub(/[ \t].*/, "", state)
        print "finding " (is_id(id) ? id : "on line " FNR) " is " state
      }
    }' "$file") || fail "$file cannot be read"
  report_each "$out"
}

check_marker() {
  local marker=docs/plan/APPROVED shared=(docs/plan/{intent,architecture,security}.md) f hashes want="" readable=1
  for f in "${shared[@]}"; do need "$f" || readable=0; done
  need "$marker" && [ "$readable" = 1 ] || return 0
  hashes=$(git hash-object --no-filters -- "${shared[@]}" 2>/dev/null) && want=$(printf '%s\n' "$hashes" | git hash-object --stdin 2>/dev/null) || want=""
  [ -n "$want" ] || { fail "git cannot hash the shared files"; return; }
  [ "$(sed -n 2p "$marker" | tr -d '\r \t')" = "$want" ] || fail "$marker does not match the shared files"
}

check_places
check_archive
if [ ! -L "$done_dir" ]; then check_tasks; check_findings; fi
check_marker
[ "$failed" = 0 ] || exit 1
echo "CLOSE CHECK: ok"
