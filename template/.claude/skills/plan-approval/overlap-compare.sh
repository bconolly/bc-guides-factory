# The overlap check's comparison, loaded by check-overlap.sh. It runs nothing by itself.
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
