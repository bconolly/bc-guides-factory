PLAN_SLICES_AWK='
  function strip(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
  function read_slices(plan_file,   l, sec, c, n, i, h, sc, t, s) {
    while ((getline l < plan_file) > 0) {
      if (l ~ /^## /) { sec = (tolower(l) ~ /^## slices and tasks/); sc = 3 }
      if (!sec || l !~ /^[ \t]*\|/) continue
      n = split(l, c, "|")
      if (tolower(c[2]) ~ /task[ ]*id/) {
        sc = 3
        for (i = 3; i < n; i++) { h = tolower(c[i]); gsub(/[ \t`*]/, "", h); if (h == "slice") sc = i }
        continue
      }
      t = strip(c[2]); s = strip(c[sc])
      if (t ~ /^[A-Za-z0-9._-]+$/ && s ~ /^[A-Za-z0-9._-]+$/ && tolower(t) != "task") slice_of[t] = s
    }
  }'
