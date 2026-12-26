PLAN_SLICES_AWK='
  function strip(s,   b, e) {
    b = 1; e = length(s)
    while (e >= b && index(" \t", substr(s, e, 1))) e--
    while (b <= e && index(" \t", substr(s, b, 1))) b++
    return substr(s, b, e - b + 1)
  }
  function column(c, n, name,   i, h, at) {
    for (i = 3; i < n; i++) { h = tolower(c[i]); gsub(/[ \t`*]/, "", h); if (h == name) at = i }
    return at + 0
  }
  function read_slices(plan_file,   l, sec, c, n, sc, t, s) {
    while ((getline l < plan_file) > 0) {
      if (l ~ /^## /) { sec = (tolower(l) ~ /^## slices and tasks/); sc = 3 }
      if (!sec || l !~ /^[ \t]*\|/) continue
      n = split(l, c, "|")
      if (tolower(c[2]) ~ /task[ ]*id/) {
        sc = column(c, n, "slice"); if (!sc) sc = 3
        continue
      }
      t = strip(c[2]); s = strip(c[sc])
      if (t ~ /^[A-Za-z0-9._-]+$/ && s ~ /^[A-Za-z0-9._-]+$/ && tolower(t) != "task") slice_of[t] = s
    }
  }
  function cut_ends(w,   b, e, ch) {
    b = 1; e = length(w)
    while (e >= b) {
      ch = substr(w, e, 1)
      if (!index(")]>\":!\047", ch) && !(ch == "." && e > b && !index("./", substr(w, e - 1, 1)))) break
      e--
    }
    while (b <= e && index("([<\"\047", substr(w, b, 1))) b++
    return substr(w, b, e - b + 1)
  }
  function cell_word(w, task, got,   at) {
    w = cut_ends(w)
    sub(/^([.]\/)+/, "", w)
    if (w == "") return
    if (tolower(w) == "n/a") { got["bad"] = 1; return }
    if (w !~ /[\/*]|[.][A-Za-z]/) {
      if (w !~ /^[A-Za-z0-9._@+-]+$/ || w !~ /[A-Za-z0-9]/) return
      at = "WORD"
    } else {
      if (w ~ /[.][.]|^\/|[^A-Za-z0-9._\/@+*?-]/) { got["bad"] = 1; return }
      if (match(w, /[*?]/)) {
        w = substr(w, 1, RSTART - 1)
        if (!sub(/[^\/]*$/, "", w) || w == "") { got["bad"] = 1; return }
      }
      at = "FILE"
    }
    if (got["n"] >= 200) { got["bad"] = 1; return }
    got["n"]++
    print at "\t" task "\t" w
  }
  function brace_word(w, task, got,   i, n, piece, alt) {
    if (w !~ /[{}]/) { cell_word(w, task, got); return }
    if (w !~ /^[^{}]*[{][^{}]*[}][^{}]*$/) { got["bad"] = 1; return }
    split(w, piece, /[{}]/)
    n = split(piece[2], alt, "\003")
    if (n > 200) { got["bad"] = 1; n = 200 }
    for (i = 1; i <= n; i++) cell_word(piece[1] alt[i] piece[3], task, got)
  }
  function files_cell(s, task,   i, n, part, out, group, w, got) {
    gsub(/\003/, "\001", s)
    n = split(s, part, "`")
    s = ""
    for (i = 1; i <= n; i++) {
      if (i % 2 == 0 && i < n && part[i] ~ /[ \t]/) { got["bad"] = 1; s = s " " }
      else s = s part[i]
    }
    while (match(s, /[{][^{}]*[}]/)) {
      group = substr(s, RSTART, RLENGTH); w = substr(s, RSTART + RLENGTH)
      out = out substr(s, 1, RSTART - 1)
      gsub(/[ \t,;]+/, "\003", group)
      out = out group; s = w
    }
    s = out s
    n = split(s, part, /[ \t,;]+/)
    for (i = 1; i <= n; i++) brace_word(part[i], task, got)
    if (got["bad"] || !got["n"]) print "BAD\t" task
  }
  function row_cells(row, c) {
    row = strip(row)
    sub(/[|]$/, "", row)
    gsub(/\\[|]/, "\002", row)
    return split(row "|", c, "|")
  }
  function files_row(c, n, line, cols, files,   task) {
    task = strip(c[2])
    if (task ~ /[(]example[)]/) return 0
    if (task !~ /^[A-Za-z0-9._-]+$/) task = line
    if (!files || n != cols) print "BAD\t" task
    else files_cell(c[files], task)
    return 1
  }
  function separator(row) { return row ~ /^[ \t]*[|]([ \t]*:?-+:?[ \t]*[|])+([ \t]*:?-+:?)?[ \t]*$/ }
  function read_files(   l, name, line, row_max, long, sep, sec, fence, held, wide, top, at, rows, cols, files, c, n, table, was) {
    row_max = 8000
    while ((getline l) > 0) {
      line++; sub(/\r$/, "", l)
      was = table; table = 0
      if (l ~ /^[ \t]*(```|~~~)/) { fence = fence ? 0 : line; continue }
      if (fence) continue
      table = (l ~ /^[ \t]*[|]/)
      long = length(l) > row_max
      sep = !long && separator(l)
      if (held != "") {
        n = row_cells(held, c)
        name = tolower(c[2]); gsub(/[`*]/, "", name)
        if (sep && (top || strip(name) ~ /^task ?id$/)) { cols = n; files = column(c, n, "files"); held = ""; continue }
        rows += files_row(c, n, at, cols, files); held = ""
      }
      if (wide && sep) files = 0
      wide = 0
      if (l ~ /^## /) { sec = (tolower(l) ~ /^## slices and tasks/); files = 0 }
      if (!sec || !table || sep) continue
      if (long) { print "BAD\t" line; rows++; wide = !was; continue }
      held = l; at = line; top = !was
    }
    if (held != "") rows += files_row(c, row_cells(held, c), at, cols, files)
    if (fence) print "BAD\t" fence
    else if (!rows) print "BAD\t0"
  }'
plan_files() { LC_ALL=C tr '\000' '\001' | LC_ALL=C awk "$PLAN_SLICES_AWK"' BEGIN { read_files() }'; }
