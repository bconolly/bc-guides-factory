IS_ID_AWK='
  function is_id(s) { return s ~ /^[A-Za-z0-9._-]+$/ }'
PLAN_SLICES_AWK="$IS_ID_AWK"'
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
      if (is_id(t) && is_id(s) && tolower(t) != "task") slice_of[t] = s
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
    if (length(w) > 1000) { got["bad"] = 1; return }
    w = cut_ends(w)
    if (w ~ /^[.\/]+$/) { got["bad"] = 1; return }
    sub(/^([.]\/)+/, "", w)
    if (tolower(w) == "n/a") { got["bad"] = 1; return }
    if (w !~ /[\/*?]|[.][A-Za-z]/) {
      if (w !~ /^[A-Za-z0-9._@+-]+$/ || w !~ /[A-Za-z0-9]/) {
        if (w !~ /^[[:punct:]]*$/ || index(w, "\\")) got["bad"] = 1
        return
      }
      at = "WORD"
    } else {
      if (w ~ /[.][.]|^\/|[^A-Za-z0-9._\/@+*?-]/) { got["bad"] = 1; return }
      if (w ~ /[\/]([.]?[\/]|[.]$)/) { gsub(/[\/]([.]?[\/])+/, "/", w); sub(/[\/][.]$/, "/", w) }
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
    if (piece[2] ~ /^\003*$/) { got["bad"] = 1; return }
    n = split(piece[2], alt, "\003")
    if (n > 200) { got["bad"] = 1; n = 200 }
    for (i = 1; i <= n; i++) cell_word(piece[1] alt[i] piece[3], task, got)
  }
  function files_cell(s, task,   i, n, part, out, group, w, got) {
    gsub(/\003/, "\001", s)
    n = split(s, part, "`")
    s = ""
    if (n && n % 2 == 0) got["bad"] = 1
    for (i = 1; i <= n; i++) {
      if (i % 2) s = s part[i]
      else if (i == n) s = s " " part[i]
      else if (part[i] ~ /[ \t]|(^|[}])[^{}]*[,;]/) { got["bad"] = 1; s = s " " }
      else {
        if (s != "" && !index(" \t,;([<{\"\047", substr(s, length(s), 1))) s = s "\001"
        s = s part[i]
        if (part[i + 1] !~ /^[])>}"\047:!.]*([ \t,;]|$)/) s = s "\001"
      }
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
  function template_row(c, files,   cell) {
    cell = files ? c[files] : ""
    gsub(/`/, "", cell)
    return strip(c[2]) == "(example) T1" && strip(cell) == "src/lib.rs"
  }
  function bad_row(id) { print "BAD\t" id; return 1 }
  function files_row(c, n, line, cols, files,   task) {
    task = strip(c[2])
    if (template_row(c, files)) return 0
    if (!is_id(task) || length(task) > 200) task = line
    if (index(c[2], "(example)") || !files || n != cols) print "BAD\t" task
    else files_cell(c[files], task)
    return 1
  }
  function separator(row) { return row ~ /^[ \t]*[|]([ \t]*:?-+:?[ \t]*[|])+([ \t]*:?-+:?)?[ \t]*$/ }
  function files_column(c, n,   at) {
    at = column(c, n, "files")
    return column(c, at, "files") ? 0 : at
  }
  function is_header(c,   name) {
    name = tolower(c[2]); gsub(/[`*]/, "", name)
    name = strip(name)
    return name == "task" || name ~ /^task ?id($|[^a-z0-9._-])/
  }
  function read_files(   l, body, mark, rest, lead, prefix, open, bare, line, row_max, long, sep, sec, fence, held, top, at, rows, cols, files, c, n, table, was) {
    row_max = 8000
    while ((getline l) > 0) {
      line++; sub(/\r$/, "", l)
      was = table; table = 0
      body = l; if (fence && index(prefix, ">")) sub(/^[ \t]*(>[ \t]*)+/, "", body)
      mark = ""
      if (match(body, /^[ \t]*((([-*+]|[0-9]+[.)])[ \t]|>)[ \t]*)*(```+|~~~+)/)) {
        mark = substr(body, 1, RLENGTH); rest = substr(body, RLENGTH + 1)
        match(mark, /[`~]/); lead = substr(mark, 1, RSTART - 1); mark = substr(mark, RSTART)
      }
      if (fence) {
        if (index(mark, open) == 1 && (lead rest) !~ /[^ \t]/) fence = 0
        else if (prefix != "" && sec && l ~ /^[ \t]*[|]/) rows += bad_row(line)
        continue
      }
      if (mark != "" && !(mark ~ /^`/ && index(rest, "`"))) {
        fence = line; open = mark; prefix = lead; continue
      }
      table = (l ~ /^[ \t]*[|]/)
      long = length(l) > row_max
      sep = !long && separator(l)
      if (held != "") {
        n = row_cells(held, c); held = ""
        if (is_header(c)) {
          if (sep) { cols = n; files = files_column(c, n); continue }
          rows += bad_row(at); files = 0
        } else {
          rows += files_row(c, n, at, cols, files)
          if (sep && top) files = 0
        }
      }
      if (l ~ /^## /) { sec = (tolower(l) ~ /^## slices and tasks/); files = 0 }
      if (!sec) continue
      if (!table) {
        bare = was ? l : ""; gsub(/\\[|]/, "", bare)
        if (l !~ /^#+([ \t]|$)/ && (index(bare, "|") || l ~ /^[ \t]*(:?-+:?[ \t]*|>[ \t>]*)[|]/)) { rows += bad_row(line); table = 1 }
        continue
      }
      if (sep) { if (!was) files = 0; continue }
      held = long ? "|" : l; at = line; top = !was
    }
    if (held != "") rows += files_row(c, row_cells(held, c), at, cols, files)
    if (fence) print "BAD\t" fence
    else if (!rows) print "BAD\t0"
  }'
plan_files() { LC_ALL=C tr '\000' '\001' | LC_ALL=C awk "$PLAN_SLICES_AWK"' BEGIN { read_files() }'; }
