#!/usr/bin/env bash
set -u -o pipefail
export LC_ALL=C GIT_NO_LAZY_FETCH=1 GIT_OPTIONAL_LOCKS=0 GIT_NO_REPLACE_OBJECTS=1
die() { printf 'OVERLAP CHECK: could not run: %s\n' "$1"; exit 2; }
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || die 'cannot find the folder of this script'
unset -f item_id_valid item_first_link item_named plan_files
. "$here/../../hooks/item-dir.sh" 2>/dev/null && declare -F item_id_valid item_first_link item_named >/dev/null || die 'cannot load hooks/item-dir.sh'
. "$here/../build-slice/plan-slices.sh" 2>/dev/null && declare -F plan_files >/dev/null || die 'cannot load build-slice/plan-slices.sh'

plan_max_bytes=1048576
record_max_bytes=50000000

rec() { local IFS=$'\t'; printf '%s\n' "$*" >> "$T/rec"; }
unreadable() { rec UNREADABLE "$1" "$2"; }
capped() {
  awk -v max_lines="${1:-20000}" -v max_bytes="${2:-2000000}" '{ bytes += length($0) + 1 } NR > max_lines || bytes > max_bytes { exit 3 } 1'
}
nul_lines() { tr '\n\000' '\001\n'; }
archived() { [[ $archived_paths == *$'\n'"docs/plan/archive/$1"$'\n'* ]]; }
within_budget() {
  [ "$(wc -c < "$T/rec")" -le "$record_max_bytes" ] || { unreadable "$1" 'over the total limit'; return 1; }
}

folders() {
  local tip=$1; shift
  { git ls-tree -z "$tip" -- docs docs/plan docs/plan/items docs/plan/archive && git ls-tree -r -z -l "$tip" -- "$@"; } 2>/dev/null |
    nul_lines | awk "$IS_ID_AWK"'
    {
      tab = index($0, "\t"); split(substr($0, 1, tab - 1), field, " "); path = substr($0, tab + 1); depth = split(path, part, "/")
      not_followed = field[1] == "120000" || field[1] == "160000"
      if (path == "docs" || path == "docs/plan" || path == "docs/plan/items" || path == "docs/plan/archive") {
        if (not_followed) print "link - -"
        next
      }
      if (depth < 4 || (part[3] != "items" && part[3] != "archive") || !is_id(part[4])) next
      if (depth == 4) { if (not_followed) print "link", part[3], part[4]; next }
      if (!seen[part[3], part[4]]++) print "dir", part[3], part[4]
      file = part[5]
      if (file != "plan.md" && file != "APPROVED") next
      if (depth == 5) print file, part[3], part[4], field[1], field[3], field[4]
      else if (!seen[part[3], part[4], file]++) print file, part[3], part[4], "040000"
    }' | capped
}
report_odd() {
  local kind at item mode what
  while read -r kind at item mode _; do
    case $kind in
      link) what='item folders' ;;
      APPROVED) [[ $mode != 100* ]] || continue; what=marker ;;
      *) continue ;;
    esac
    if [ "$item" = - ]; then item='a branch'; elif archived "$item"; then continue; fi
    unreadable "$item" "$what"
  done < "$T/ls"
}
entry() { mode='' hash='' size=0; read -r _ _ _ mode hash size < <(grep -F -- "$1 $where $id " "$T/ls"); }
named_by() {
  local kind at item mode hash size marker_branch
  rm -rf "$T/marks"; mkdir "$T/marks" || die 'cannot make a temporary folder'
  while read -r kind at item mode hash size; do
    [[ $kind == APPROVED && $at == "$1" && $mode == 100* ]] || continue
    [ "$at" != archive ] || ! archived "$item" || continue
    if [[ $size =~ ^[0-9]{1,5}$ ]] && mkdir "$T/marks/$item" &&
      git cat-file blob "$hash" > "$T/marks/$item/APPROVED" 2>/dev/null; then
      marker_branch=''
      { IFS= read -r _; IFS= read -r _; IFS= read -r _; IFS= read -r marker_branch; } < "$T/marks/$item/APPROVED"
      [ "${marker_branch%$'\r'}" != "$branch" ] || ! item_id_valid "$item" || matches=$((matches + 1))
    else unreadable "$item" marker; fi
  done < "$T/ls"
  item_branch=$branch; item_named "$T/marks"; id=$item_named_id
}
pick_item() {
  local at matches=0
  id='' where=''
  if [[ $branch == item/* ]]; then
    item_id_valid "${branch#item/}" || return 0
    id=${branch#item/}
    folders "$tip" ":(literal)docs/plan/items/$id" ":(literal)docs/plan/archive/$id" > "$T/ls" || { unreadable "$id" 'item folders'; id=''; return 0; }
    report_odd
  else
    folders "$tip" docs/plan/items docs/plan/archive > "$T/ls" || { unreadable 'a branch' 'item folders'; return 0; }
    report_odd
    named_by items
    [ -n "$id" ] || [ "$matches" -ge 2 ] || named_by archive
    [ "$matches" -lt 2 ] || unreadable 'a branch' 'two markers'
  fi
  for at in items archive; do
    ! grep -qxF -- "dir $at $id" "$T/ls" || { where=$at; return 0; }
  done
  id=''
}

planned() {
  if plan_files | capped > "$T/plan" && [ -s "$T/plan" ]; then
    awk -v item="$1" 'BEGIN { FS = OFS = "\t" } { print ($1 == "FILE" || $1 == "WORD" ? $1 : "BAD"), item, $2, $3 }' "$T/plan" >> "$T/rec"
  else unreadable "$1" plan; fi
}
branch_plan() {
  local mode hash size
  entry plan.md
  if [ -z "$mode" ]; then rec NOPLAN "$id"
  elif [[ $mode != 100* || ! $size =~ ^[0-9]{1,7}$ ]] || [ "$size" -gt "$plan_max_bytes" ]; then unreadable "$id" plan
  elif git cat-file blob "$hash" > "$T/blob" 2>/dev/null; then planned "$id" < "$T/blob"
  else unreadable "$id" plan; fi
}
label() {
  local mode hash size plan marked_hash='' marked_id='' blanks=$'\r \t' approved=0
  entry plan.md; plan=$hash
  entry APPROVED
  if [[ $mode == 100* ]]; then
    { IFS= read -r _; IFS= read -r marked_hash; IFS= read -r marked_id; } < <(git cat-file blob "$hash" 2>/dev/null)
    marked_hash=${marked_hash//[$blanks]/} marked_id=${marked_id//[$blanks]/}
    [ -n "$plan" ] && [ "$marked_hash" = "$plan" ] && [ "$marked_id" = "$id" ] && approved=1
  fi
  rec TIP "$id" "$when" "$date" "$approved"
}
tops() {
  git ls-tree -z "$2" 2>/dev/null | nul_lines | capped |
    awk -v owner="$1" '{ tab = index($0, "\t"); split($0, field, " "); print "TOP\t" owner "\t" field[2] "\t" substr($0, tab + 1) }' >> "$T/rec" ||
    unreadable "$1" 'top folder'
}
changed() {
  local base
  if base=$(git merge-base "$main" "$2" 2>/dev/null) &&
    git diff-tree -r --no-renames --name-only -z "$base" "$2" 2>/dev/null | tr '\n\000\t' '\001\n\001' | capped 100000 8000000 > "$T/changed"; then
    awk -v item="$1" '{ print "CHANGED\t" item "\t-\t" $0 }' "$T/changed" >> "$T/rec"
  else unreadable "$1" 'changed files'; fi
  tops "$1" "$2"
}

own_plan() {
  local dir=docs/plan/items/$me file size
  [ -e "$dir" ] || [ -L "$dir" ] || dir=docs/plan/archive/$me
  file=$dir/plan.md
  if item_first_link . docs/plan/archive "$dir" "$file"; then unreadable "$me" plan; return; fi
  [ -e "$file" ] || die 'this item has no plan.md'
  if [ -f "$file" ] && size=$(wc -c < "$file") && [ "$size" -le "$plan_max_bytes" ]; then planned "$me" < "$file"
  else unreadable "$me" plan; fi
}
branches() {
  local tip when date ref symref branch id where
  local format='%(objectname) %(committerdate:unix) %(committerdate:format:%d/%m/%Y) %(refname) %(symref)'
  git for-each-ref --format="$format" refs/heads refs/remotes/origin > "$T/refs" 2> "$T/err" && [ ! -s "$T/err" ] &&
    git for-each-ref --merged="$main" --format='%(refname)' refs/heads refs/remotes/origin > "$T/merged" ||
    die 'the branches cannot be listed'
  while read -r tip when date ref symref; do
    [[ -z $symref && $ref != refs/heads/main && $ref != refs/remotes/origin/main ]] || continue
    ! grep -qxF -- "$ref" "$T/merged" || continue
    branch=${ref#refs/heads/}; branch=${branch#refs/remotes/origin/}
    pick_item
    [ -n "$id" ] || continue
    printf '%s\n' "$ref" >> "$T/picked"
    ! grep -qxF -- "$id $tip" "$T/read" || continue
    printf '%s %s\n' "$id" "$tip" >> "$T/read"
    [ "$id" = "$me" ] || ! archived "$id" || continue
    within_budget "$id" || continue
    [ "$id" = "$me" ] || { branch_plan; label; }
    changed "$id" "$tip"
  done < "$T/refs"
  ref=$(git symbolic-ref -q HEAD) || ref=''
  [ "$ref" = refs/heads/main ] || grep -qxF -- "$ref" "$T/picked" || { within_budget "$me" && changed "$me" "$head"; }
}

COMPARE_AWK='
  function name(item) { return length(item) > 200 ? "an item whose id cannot be shown" : item }
  function show(path) { return length(path) > 200 || path ~ /[^A-Za-z0-9._\/@+-]/ ? "a file whose name cannot be shown" : path }
  function at_top(set, word, other) { return (("origin/main", word) in set) || ((me, word) in set) || ((other, word) in set) }
  function kept(path) { return index(path "/", "docs/plan/") != 1 }
  function add(item, type, path, task) {
    count[item]++
    kind[item, count[item]] = type; entry[item, count[item]] = path; entry_task[item, count[item]] = task
  }
  function plant(path,   part, depth, i, node) {
    depth = split(path, part, "/")
    node = 0
    for (i = 1; i <= depth; i++) {
      if (!((node, part[i]) in child)) {
        child[node, part[i]] = ++nodes
        sibling[nodes] = first_child[node]; first_child[node] = nodes
      }
      node = child[node, part[i]]
    }
    here_path[node] = path
  }
  function load_here(   i, path, folder) {
    for (i = 1; i <= count[me]; i++) {
      path = entry[me, i]
      folder = sub(/\/$/, "", path)
      if (!kept(path)) continue
      if (kind[me, i] == "WORD") here_word[path] = 1
      else {
        here_source[kind[me, i] == "CHANGED" ? "changed" : "planned", path] = 1
        if (folder) here_folder[path] = 1
      }
      plant(path)
    }
  }
  function load_there(other,   i, path, folder) {
    split("", there); split("", there_folder); split("", there_source)
    for (i = 1; i <= count[other]; i++) {
      path = entry[other, i]
      if (kind[other, i] == "WORD" && !at_top(top_name, path, other)) continue
      folder = sub(/\/$/, "", path) || (kind[other, i] == "WORD" && at_top(top_folder, path, other))
      if (!kept(path)) continue
      there[path] = 1
      if (folder) there_folder[path] = 1
      there_source[kind[other, i] == "CHANGED" ? "changed" : "planned", path] = 1
    }
  }
  function is_here(path, other) {
    return (("planned", path) in here_source) || (("changed", path) in here_source) || ((path in here_word) && at_top(top_name, path, other))
  }
  function source(planned, changed) { return planned ? (changed ? "planned and changed" : "planned") : "changed" }
  function pair(other, here, path,   here_is_folder, there_is_folder, from_here, from_there, a, b, line) {
    here_is_folder = (here in here_folder) || ((here in here_word) && at_top(top_folder, here, other))
    there_is_folder = path in there_folder
    from_here = source((("planned", here) in here_source) || ((here in here_word) && at_top(top_name, here, other)), ("changed", here) in here_source)
    from_there = source(("planned", path) in there_source, ("changed", path) in there_source)
    a = show(here (here_is_folder ? "/" : "")); b = show(path (there_is_folder ? "/" : ""))
    if (here == path && !here_is_folder && !there_is_folder) line = "  same file: " a " (" from_here " here, " from_there " there)"
    else line = "  possible: " a " (" from_here " here), " b " (" from_there " there)"
    print "1\t" other "\t1\t" here "\t" path "\t" line
    hit[other] = 1
  }
  function compare(other, path,   part, depth, i, node) {
    depth = split(path, part, "/")
    node = 0
    for (i = 1; i <= depth; i++) {
      if (!((node, part[i]) in child)) return
      node = child[node, part[i]]
      if ((node in here_path) && is_here(here_path[node], other)) pair(other, here_path[node], path)
    }
    below(other, node, path)
  }
  function below(other, node, path,   stack, size, next_node) {
    stack[size = 1] = node
    while (size) {
      node = stack[size--]
      for (next_node = first_child[node]; next_node != ""; next_node = sibling[next_node]) {
        if ((next_node in here_path) && is_here(here_path[next_node], other)) pair(other, here_path[next_node], path)
        stack[++size] = next_node
      }
    }
  }
  BEGIN { FS = "\t" }
  $1 == "TOP" { top_name[$2, $4] = 1; if ($3 == "tree") top_folder[$2, $4] = 1 }
  $1 == "UNREADABLE" { print "2\t" $2 "\t\tUNREADABLE: " name($2) " (" $3 ")" }
  $1 == "NOPLAN" { print "3\t" $2 "\t\tNOTE: no plan yet: " name($2) }
  $1 == "TIP" {
    if (!($2 in newest) || $3 + 0 > newest[$2]) { newest[$2] = $3 + 0; date[$2] = $4; approved[$2] = $5 }
    else if ($3 + 0 == newest[$2] && !$5) approved[$2] = 0
  }
  $1 == "FILE" || $1 == "WORD" { add($2, $1, $4, $3) }
  $1 == "CHANGED" { add($2, $1, $4) }
  $1 == "BAD" { bad[$2, $3] = 1 }
  END {
    for (item in count) for (i = 1; i <= count[item]; i++) {
      if (kind[item, i] == "CHANGED") continue
      path = entry[item, i]; key = item SUBSEP entry_task[item, i]
      task[key] = 1
      if (kind[item, i] == "FILE" || at_top(top_name, path, item)) good[key] = 1
      first = path; sub(/\/.*/, "", first)
      if (kind[item, i] == "FILE" && !at_top(top_name, first, item) && index(path, "docs/plan/") != 1)
        print "3\t" item "\t" entry_task[item, i] " " path "\tNOTE: new or shortened name: " show(path) " (" name(item) " " entry_task[item, i] ")"
    }
    for (key in bad) task[key] = 1
    for (key in task) if ((key in bad) || !(key in good)) {
      split(key, cell, SUBSEP)
      print "2\t" cell[1] "\t" cell[2] "\tUNREADABLE: " name(cell[1]) (cell[2] == "0" ? " (plan)" : " " cell[2] " (Files)")
    }
    load_here()
    for (other in newest) {
      load_there(other)
      for (path in there) compare(other, path)
      if (other in hit) print "1\t" other "\t0\t\t\tOVERLAP: " name(other) " (" (approved[other] ? "approved" : "not approved") ", last commit " date[other] ")"
    }
  }'

SHOW_AWK='
  function rest() { if (extra) print "  and " extra " more"; extra = 0 }
  function many(k, one, more) { if (k) sum = sum (sum == "" ? "" : ", ") k " " (k == 1 ? one : more) }
  BEGIN { FS = "\t" }
  { key = $1 FS $2; if (key != last) { rest(); last = key; shown = 0 } }
  $1 == 1 && $3 == 0 { items++; print $NF; next }
  $1 == 2 { if ($NF ~ /\(Files\)$/) cells++; else other++ }
  { if (++shown <= 100) print $NF; else extra++ }
  END {
    rest()
    print "NOT SEEN: uncommitted or unpushed work, forks, branches no marker names"
    if (!items && (cells || other)) sum = "0 items overlap"
    many(items, "item overlaps", "items overlap"); many(cells, "cell unreadable", "cells unreadable"); many(other, "other thing unreadable", "other things unreadable")
    print "OVERLAP CHECK: " (sum == "" ? "none found" : sum)
    exit sum != ""
  }'

me=${1:-}
[[ $# == 1 && ${#me} -le 200 ]] && item_id_valid "$me" || die 'give one item id of letters, digits, . _ or -, not starting with -'
root=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)} || root=''
{ [ -n "$root" ] && cd "$root" 2>/dev/null; } || die 'no project root'
prefix=$(git rev-parse --show-prefix 2>/dev/null) && [ -z "$prefix" ] || die 'the project folder is not the top of a git repository'
! item_first_link . docs docs/plan docs/plan/items && [ -d docs/plan/items ] || die 'docs/plan/items is missing or a link'
main=$(git rev-parse -q --verify 'refs/remotes/origin/main^{commit}') || die 'origin/main is missing, so fetch first'
head=$(git rev-parse -q --verify 'HEAD^{commit}') || die 'HEAD is missing'
T=$(mktemp -d) || die 'cannot make a temporary folder'
trap 'rm -rf "$T"' EXIT
: > "$T/rec" && : > "$T/picked" && : > "$T/read" || die 'cannot write the temporary folder'
git ls-tree -z --name-only "$main" -- docs/plan/archive/ 2>/dev/null | nul_lines > "$T/done" || die 'origin/main cannot be read'
archived_paths=$'\n'$(cat "$T/done")$'\n'
tops origin/main "$main"
own_plan
branches
awk -v me="$me" "$COMPARE_AWK" "$T/rec" > "$T/found" && sort -u "$T/found" > "$T/sorted" || die 'the comparison failed'
awk "$SHOW_AWK" "$T/sorted" > "$T/out"; status=$?
[ "$status" -le 1 ] && [ -s "$T/out" ] || die 'the result cannot be written'
cat "$T/out"; exit "$status"
