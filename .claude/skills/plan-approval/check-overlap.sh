#!/usr/bin/env bash
set -u -o pipefail
export LC_ALL=C GIT_NO_LAZY_FETCH=1 GIT_OPTIONAL_LOCKS=0 GIT_NO_REPLACE_OBJECTS=1
die() { printf 'OVERLAP CHECK: could not run: %s\n' "$1"; exit 2; }
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || die 'cannot find the folder of this script'
unset -f item_id_valid item_first_link item_named plan_files
. "$here/../../hooks/item-dir.sh" 2>/dev/null && declare -F item_id_valid item_first_link item_named >/dev/null || die 'cannot load hooks/item-dir.sh'
. "$here/../build-slice/plan-slices.sh" 2>/dev/null && declare -F plan_files >/dev/null || die 'cannot load build-slice/plan-slices.sh'

plan_max_bytes=1048576
marker_max_bytes=99999
record_max_bytes=50000000
marker_max=200
node_max=200000
pair_item_bytes=2000000
pair_total_bytes=10000000

append() { local to=$1; shift; "$@" >> "$to" || die 'cannot write the temporary folder'; }
rec() { local IFS=$'\t'; append "$T/rec" printf '%s\n' "$*"; }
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
  done < "$ls"
}
entry() { mode='' hash='' size=0; read -r _ _ _ mode hash size < <(grep -F -- "$1 $where $id " "$ls"); }
copy_blob() {
  [[ $1 == 100* && $2 =~ ^[0-9]{1,7}$ ]] && [ "$2" -le "$3" ] && { git cat-file blob "$4" > "$5"; } 2>/dev/null
}
cache_marker() {
  item_id_valid "$1" || return 1
  marker_dir=$T/blobs/$4/$1
  [[ $2 == 100* ]] || return 1
  [ ! -f "$marker_dir/$1/done" ] || return 0
  [ "$cached" -lt "$record_max_bytes" ] && mkdir -p "$marker_dir/$1" &&
    copy_blob "$2" "$3" "$marker_max_bytes" "$4" "$marker_dir/$1/APPROVED" && : > "$marker_dir/$1/done" || return 1
  cached=$((cached + $3))
}
copy_markers() {
  local kind at item mode hash size n=0
  : > "$T/marks.items" && : > "$T/marks.archive" || die 'cannot write the temporary folder'
  while read -r kind at item mode hash size; do
    [[ $kind == APPROVED && $mode == 100* ]] || continue
    [ "$at" != archive ] || ! archived "$item" || continue
    n=$((n + 1)); [ "$n" -le "$marker_max" ] || return 1
    if cache_marker "$item" "$mode" "$size" "$hash"; then append "$T/marks.$at" printf '%s\n' "$marker_dir"
    else unreadable "$item" marker; fi
  done < "$ls"
}
list_tip() {
  listed=$tip listed_ok=0
  within_budget 'a branch' || return 0
  folders "$tip" docs/plan/items docs/plan/archive > "$ls" || { unreadable 'a branch' 'item folders'; return 0; }
  report_odd
  if copy_markers; then listed_ok=1; else unreadable 'a branch' 'too many markers'; fi
}
named_by() {
  local d
  item_branch=$branch
  while IFS= read -r d; do
    item_named "$d"
    [ -z "$item_named_id" ] || { matches=$((matches + 1)); found=$item_named_id; }
  done < "$T/marks.$1"
}
pick_item() {
  local at matches=0 found=''
  id='' where=''
  if [[ $branch == item/* ]]; then
    item_id_valid "${branch#item/}" || return 0
    id=${branch#item/} ls=$T/ls
    folders "$tip" ":(literal)docs/plan/items/$id" ":(literal)docs/plan/archive/$id" > "$ls" || { unreadable "$id" 'item folders'; id=''; return 0; }
    report_odd
  else
    ls=$T/all
    [ "$listed" = "$tip" ] || list_tip
    [ "$listed_ok" = 1 ] || return 0
    named_by items
    [ "$matches" -gt 0 ] || named_by archive
    [ "$matches" != 1 ] || id=$found
    [ "$matches" -lt 2 ] || unreadable 'a branch' 'two markers'
  fi
  for at in items archive; do
    ! grep -qxF -- "dir $at $id" "$ls" || { where=$at; return 0; }
  done
  id=''
}

planned() {
  if plan_files | capped > "$T/plan" && [ -s "$T/plan" ]; then
    append "$T/rec" awk -v item="$1" -v plan="$2" 'BEGIN { FS = OFS = "\t" } { print ($1 == "FILE" || $1 == "WORD" ? $1 : "BAD"), item, $2, $3, plan }' "$T/plan"
  else unreadable "$1" plan; fi
}
branch_plan() {
  local mode hash size
  entry plan.md
  if [ -z "$mode" ]; then rec NOPLAN "$id"
  elif copy_blob "$mode" "$size" "$plan_max_bytes" "$hash" "$T/blob"; then planned "$id" "$1" < "$T/blob"
  else unreadable "$id" plan; fi
}
label() {
  local mode hash size plan marked_hash='' marked_id='' blanks=$'\r \t' approved=0
  entry plan.md; plan=$hash
  entry APPROVED
  if [ -n "$mode" ]; then
    if cache_marker "$id" "$mode" "$size" "$hash"; then
      { IFS= read -r _; IFS= read -r marked_hash; IFS= read -r marked_id; } < "$marker_dir/$id/APPROVED"
    else unreadable "$id" marker; fi
    marked_hash=${marked_hash//[$blanks]/} marked_id=${marked_id//[$blanks]/}
    [ -n "$plan" ] && [ "$marked_hash" = "$plan" ] && [ "$marked_id" = "$id" ] && approved=1
  fi
  rec "$1" "$id" "$when" "$date" "$approved"
}
tops() {
  if { git ls-tree -z "$2"; } 2>/dev/null | nul_lines | capped > "$T/tops"; then
    append "$T/rec" awk -v owner="$1" -v plan="$3" '{ tab = index($0, "\t"); split($0, field, " "); print "TOP\t" owner "\t" plan "\t" field[2] "\t" substr($0, tab + 1) }' "$T/tops"
  else unreadable "${4:-$1}" 'top folder'; fi
}
changed() {
  local base
  if base=$(git merge-base "$main" "$2" 2>/dev/null) &&
    { git diff-tree -r --no-renames --ignore-submodules=none --name-only -z "$base" "$2"; } 2>/dev/null | tr '\n\000\t' '\001\n\001' | capped 100000 8000000 > "$T/changed"; then
    append "$T/rec" awk -v item="$1" '{ print "CHANGED\t" item "\t-\t" $0 }' "$T/changed"
  else unreadable "$1" 'changed files'; fi
  tops "$1" "$2" "$3"
}

own_plan() {
  local dir=docs/plan/items/$me file size
  [ -e "$dir" ] || [ -L "$dir" ] || dir=docs/plan/archive/$me
  file=$dir/plan.md
  if item_first_link . docs/plan/archive "$dir" "$file"; then unreadable "$me" plan; return; fi
  [ -e "$file" ] || die 'this item has no plan.md'
  if [ -f "$file" ] && size=$(wc -c < "$file") && [ "$size" -le "$plan_max_bytes" ]; then planned "$me" 0 < "$file"
  else unreadable "$me" plan; fi
}
main_items() {
  local tip=$main where=items ls=$T/main id when=0 date
  date=$(git for-each-ref --format='%(committerdate:format:%d/%m/%Y)' refs/remotes/origin/main) || die 'the branches cannot be listed'
  folders "$main" docs/plan/items > "$ls" || { unreadable origin/main 'item folders'; return 0; }
  report_odd
  awk '$1 == "APPROVED" && $2 == "items" { print $3 }' "$ls" > "$T/open" || die 'the items on origin/main cannot be listed'
  [ "$(wc -l < "$T/open")" -le "$marker_max" ] || { unreadable origin/main 'too many markers'; return 0; }
  while read -r id; do
    [ "$id" != "$me" ] && ! archived "$id" || continue
    within_budget "$id" || continue
    plan_no=$((plan_no + 1)); branch_plan "$plan_no"; label MAIN
  done < "$T/open"
}
branches() {
  local tip when date ref symref branch id where ls listed='' listed_ok=0 plan_no=0
  local format='%(objectname) %(committerdate:unix) %(committerdate:format:%d/%m/%Y) %(refname) %(symref)'
  { git for-each-ref --sort=objectname --format="$format" refs/heads refs/remotes/origin > "$T/refs"; } 2> "$T/err" && [ ! -s "$T/err" ] &&
    { git for-each-ref --merged="$main" --format='%(refname)' refs/heads refs/remotes/origin; } 2>/dev/null |
      awk 'FILENAME == "-" { merged[$0] = 1; next } !($4 in merged)' - "$T/refs" > "$T/unmerged" ||
    die 'the branches cannot be listed'
  main_items
  while read -r tip when date ref symref; do
    [[ $ref == refs/* ]] || { unreadable 'a branch' 'commit date'; continue; }
    [[ -z $symref && $ref != refs/heads/main && $ref != refs/remotes/origin/main ]] || continue
    branch=${ref#refs/heads/}; branch=${branch#refs/remotes/origin/}
    pick_item
    [ -n "$id" ] || continue
    append "$T/picked" printf '%s\n' "$ref"
    ! grep -qxF -- "$id $tip" "$T/read" || continue
    append "$T/read" printf '%s %s\n' "$id" "$tip"
    [ "$id" = "$me" ] || ! archived "$id" || continue
    within_budget "$id" || continue
    plan_no=$((plan_no + 1))
    [ "$id" = "$me" ] || { branch_plan "$plan_no"; label TIP; }
    changed "$id" "$tip" "$plan_no"
  done < "$T/unmerged"
  ref=$(git symbolic-ref -q HEAD) || ref=''
  [ "$ref" = refs/heads/main ] || { [ -n "$ref" ] && grep -qxF -- "$ref" "$T/picked"; } || { within_budget "$me" && changed "$me" "$head" 0; }
}

COMPARE_AWK='
  function name(item) { return length(item) > 200 ? "an item whose id cannot be shown" : item }
  function show(path) { return length(path) > 200 || path ~ /[^A-Za-z0-9._\/@+-]/ ? "a file whose name cannot be shown" : path }
  function at_top(set, word, other) { return (("origin/main", word) in set) || (("-", word) in set) || ((me, word) in set) || ((other, word) in set) }
  function in_plan_top(plan, word) { return (("origin/main", word) in top_name) || ((plan, word) in plan_top) }
  function unreadable(item, at, what) { print "2\t" item "\t" at "\tUNREADABLE: " name(item) " " what }
  function kept(path) { return index(path "/", "docs/plan/") != 1 }
  function add(item, type, path, task, plan) {
    count[item]++
    kind[item, count[item]] = type; entry[item, count[item]] = path
    entry_task[item, count[item]] = task; entry_plan[item, count[item]] = plan
  }
  function keep(list, id, max) {
    if ((list, id) in listed_id) return
    listed_id[list, id] = 1
    if (++list_n[list] > max) more[list]++
    else list_text[list] = list_text[list] (list_n[list] > 1 ? ", " : "") id
  }
  function listed(list) {
    if (!(list in list_n)) return "none"
    return list_text[list] (list in more ? " and " more[list] " more" : "")
  }
  function label(list) {
    if (!(list in label_no)) { label_no[list] = ++labels; print "0\t" labels "\t" (list in list_n ? " by " listed(list) : "") }
    return label_no[list]
  }
  function before(a, b) { return length(a) < length(b) || (length(a) == length(b) && (a "") < (b "")) }
  function rank_there(path, id,   n, i) {
    if ((path, id) in there_seen) return
    there_seen[path, id] = 1
    n = there_n[path]++
    for (i = (n < list_max ? n : list_max) + 1; i > 1 && before(id, there_first[path, i - 1]); i--) there_first[path, i] = there_first[path, i - 1]
    there_first[path, i] = id
  }
  function there_by(path,   i, list) {
    if (!(path in there_n)) return 0
    list = "t" SUBSEP other_no SUBSEP path
    if (!(list in list_n)) {
      for (i = 1; i <= there_n[path] && i <= list_max; i++) keep(list, there_first[path, i], list_max)
      if (there_n[path] > list_max) more[list] = there_n[path] - list_max
    }
    return label(list)
  }
  function here_by(path, other,   word_ok, list, i, at) {
    if (("changed", path) in here_source) return 0
    word_ok = at_top(top_name, path, other); list = "h" SUBSEP word_ok SUBSEP path
    if (!(list in list_n)) for (i = 1; i <= here_n[path]; i++) {
      at = here_at[path, i]
      if (kind[me, at] == "WORD" && !word_ok) continue
      shared[entry_task[me, at]] = 1
      keep(list, entry_task[me, at], list_max)
    }
    return label(list)
  }
  function my_task(task) { if (!(task in mine_seen)) { mine_seen[task] = 1; mine[++mine_n] = task } }
  function summary(short,   i, task, held) {
    for (i = 1; i <= mine_n; i++) {
      task = mine[i]
      if (task in shared) keep("shares", task, summary_max)
      if ((task in shared) || (task in unread)) held = 1
      else if (!held) keep("free", task, summary_max)
    }
    print "4\t\t1\tSHARES FILES: " listed("shares")
    print "4\t\t2\tFREE TO BUILD: " (short ? "none" : listed("free"))
  }
  function plant(path,   part, depth, i, node) {
    depth = split(path, part, "/")
    node = 0
    for (i = 1; i <= depth; i++) {
      if (!((node, part[i]) in child)) {
        if (nodes >= node_max) { cut[me] = 1; return }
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
      if (kind[me, i] != "CHANGED") here_at[path, ++here_n[path]] = i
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
    split("", there_seen); split("", there_n); split("", there_first); other_no++
    for (i = 1; i <= count[other]; i++) {
      path = entry[other, i]
      if (kind[other, i] == "WORD" && !at_top(top_name, path, other)) continue
      folder = sub(/\/$/, "", path) || (kind[other, i] == "WORD" && at_top(top_folder, path, other))
      if (!kept(path)) continue
      there[path] = 1
      if (folder) there_folder[path] = 1
      there_source[kind[other, i] == "CHANGED" ? "changed" : "planned", path] = 1
      if (kind[other, i] != "CHANGED") rank_there(path, entry_task[other, i])
    }
  }
  function is_here(path, other) {
    return (("planned", path) in here_source) || (("changed", path) in here_source) || ((path in here_word) && at_top(top_name, path, other))
  }
  function source(planned, changed) { return planned ? (changed ? "planned and changed" : "planned") : "changed" }
  function pair(other, here, path,   here_is_folder, there_is_folder, from_here, from_there, a, b, rank, line, by_here, by_there) {
    if (written[other] > item_max || total > total_max) { cut[other] = 1; return }
    here_is_folder = (here in here_folder) || ((here in here_word) && at_top(top_folder, here, other))
    there_is_folder = path in there_folder
    from_here = source((("planned", here) in here_source) || ((here in here_word) && at_top(top_name, here, other)), ("changed", here) in here_source)
    from_there = source(("planned", path) in there_source, ("changed", path) in there_source)
    a = show(here (here_is_folder ? "/" : "")); b = show(path (there_is_folder ? "/" : ""))
    rank = here == path && !here_is_folder && !there_is_folder ? 1 : 2
    from_here = from_here " here\001"; from_there = from_there " there\002"
    if (rank == 1) line = "  same file: " a " (" from_here ", " from_there ")"
    else line = "  possible: " a " (" from_here "), " b " (" from_there ")"
    line = "1\t" other "\t" rank "\t" here "\t" path "\t" line
    written[other] += length(line) - 2; total += length(line) - 2
    by_here = here_by(here, other); by_there = there_by(path)
    print line "\t" by_here "\t" by_there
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
    while (size && !(other in cut)) {
      node = stack[size--]
      for (next_node = first_child[node]; next_node != ""; next_node = sibling[next_node]) {
        if ((next_node in here_path) && is_here(here_path[next_node], other)) pair(other, here_path[next_node], path)
        stack[++size] = next_node
      }
    }
  }
  function against(other,   path) {
    load_there(other)
    for (path in there) { if (other in cut) break; compare(other, path) }
    if (other in hit) print "1\t" other "\t0\t\t\tOVERLAP: " name(other) " (" (approved[other] ? "approved" : "not approved") ", last commit " date[other] ")"
  }
  BEGIN { FS = "\t"; list_max = 5; summary_max = 20 }
  $1 == "TOP" { top_name[$2, $5] = 1; plan_top[$3, $5] = 1; if ($4 == "tree") top_folder[$2, $5] = 1 }
  $1 == "UNREADABLE" { unreadable($2, "", "(" $3 ")") }
  $1 == "NOPLAN" { print "3\t" $2 "\t\tNOTE: no plan yet: " name($2) }
  $1 == "TIP" {
    if (!($2 in newest) || $3 + 0 > newest[$2]) { newest[$2] = $3 + 0; date[$2] = $4; approved[$2] = $5 }
    else if ($3 + 0 == newest[$2] && !$5) approved[$2] = 0
  }
  $1 == "MAIN" { main_date[$2] = $4; main_approved[$2] = $5 }
  $1 == "FILE" || $1 == "WORD" { add($2, $1, $4, $3, $5) }
  $1 == "CHANGED" { add($2, $1, $4) }
  $1 == "BAD" { bad[$2, $5, $3] = 1 }
  ($1 == "FILE" || $1 == "WORD" || $1 == "BAD") && $2 == me { my_task($3) }
  END {
    for (item in count) for (i = 1; i <= count[item]; i++) {
      if (kind[item, i] == "CHANGED") continue
      path = entry[item, i]; plan = entry_plan[item, i]; key = item SUBSEP plan SUBSEP entry_task[item, i]
      task[key] = 1
      if (kind[item, i] == "FILE" || in_plan_top(plan, path)) good[key] = 1
      first = path; sub(/\/.*/, "", first)
      if (kind[item, i] == "FILE" && !in_plan_top(plan, first) && index(path, "docs/plan/") != 1)
        print "3\t" item "\t" entry_task[item, i] " " path "\tNOTE: new or shortened name: " show(path) " (" name(item) " " entry_task[item, i] ")"
    }
    for (key in bad) task[key] = 1
    for (key in task) if ((key in bad) || !(key in good)) {
      split(key, cell, SUBSEP)
      if (cell[1] == me) unread[cell[3]] = 1
      unreadable(cell[1], cell[3], cell[3] == "0" ? "(plan)" : cell[3] " (Files)")
    }
    for (item in main_date) {
      if (!(item in newest)) { date[item] = main_date[item]; approved[item] = main_approved[item] }
      else if (!main_approved[item]) approved[item] = 0
    }
    load_here()
    for (other in main_date) against(other)
    for (other in newest) if (!(other in main_date)) against(other)
    for (item in cut) { unreadable(item, "", "(over the total limit)"); short = 1 }
    for (item in hit) { summary(short); break }
  }'

SHOW_AWK='
  function rest() { if (extra) print "  and " extra " more"; extra = 0 }
  function text(   t) {
    if ($1 != 1) return $NF
    t = $6; sub(/\001/, label[$7], t); sub(/\002/, label[$8], t)
    return t
  }
  function many(k, one, more) { if (k) sum = sum (sum == "" ? "" : ", ") k " " (k == 1 ? one : more) }
  BEGIN { FS = "\t" }
  $1 == 0 { label[$2] = $3; next }
  { key = $1 FS $2; if (key != last) { rest(); last = key; shown = 0 } }
  $1 == 1 && $3 == 0 { items++; print text(); next }
  $1 == 2 { if ($NF ~ /\(Files\)$/) cells++; else other++ }
  { if (++shown <= 100) print text(); else extra++ }
  END {
    rest()
    print "NOT SEEN: uncommitted or unpushed work, forks, branches no marker names, new top-level names without an extension"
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
cached=0
T=$(mktemp -d) || die 'cannot make a temporary folder'
trap 'rm -rf "$T"' EXIT
: > "$T/rec" && : > "$T/picked" && : > "$T/read" || die 'cannot write the temporary folder'
{ git ls-tree -z --name-only "$main" -- docs/plan/archive/; } 2>/dev/null | nul_lines > "$T/done" || die 'origin/main cannot be read'
archived_paths=$'\n'$(cat "$T/done")$'\n'
tops origin/main "$main" 0
tops - "$head" 0 "$me"
own_plan
branches
awk -v me="$me" -v node_max="$node_max" -v item_max="$pair_item_bytes" -v total_max="$pair_total_bytes" "$COMPARE_AWK" "$T/rec" > "$T/found" && sort -u "$T/found" > "$T/sorted" || die 'the comparison failed'
awk "$SHOW_AWK" "$T/sorted" > "$T/out"; status=$?
[ "$status" -le 1 ] && [ -s "$T/out" ] || die 'the result cannot be written'
cat "$T/out"; exit "$status"
