#!/usr/bin/env bash
# Comment ratchet: no file may gain comment lines beyond its recorded baseline.
# Usage: scripts/comment-ratchet.sh [--check | --update]
#   --check   (default) exit 1 if a file's count exceeds the baseline, or a new file has comments
#   --update  rewrite the baseline from the working tree (owner use only)
# Counted: whole-line and trailing comments in .sh .py .ps1 .yml .toml .sql .rs .ts .tsx .cjs.
# Not counted: shebangs, empty comments, Rust /// and //!, lint pragmas (noqa, shellcheck disable,
# #[allow), '# vN' pin tags, capabilities/rag/library/ (parsed by library.py) and the vendored
# security-audit skill. A trailing comment is a marker with a space before and after it.
set -euo pipefail
ROOT="$(git -C "$(dirname "$0")/.." rev-parse --show-toplevel)"
BASELINE="$ROOT/scripts/comment-baseline.txt"
mode=check
case "${1:-}" in
  ""|--check) ;;
  --update) mode=update ;;
  *) echo "usage: comment-ratchet.sh [--check | --update]" >&2; exit 2 ;;
esac

# count_file <path>: prints the number of counted comment lines.
count_file() {
  local marker
  case "$1" in
    *.sh|*.py|*.ps1|*.yml|*.toml) marker='#' ;;
    *.sql) marker='--' ;;
    *.rs|*.ts|*.tsx|*.cjs) marker='//' ;;
  esac
  awk -v m="$marker" -v rust="$([[ $1 == *.rs ]] && echo 1 || echo 0)" '
    # The comment text on a line, or "\001" when there is none.
    function text_after(line,   t, p, rest) {
      t = line; sub(/^[[:space:]]+/, "", t)
      if (substr(t, 1, length(m)) == m) return substr(t, length(m) + 1)
      while ((p = index(line, " " m)) > 0) {
        rest = substr(line, p + 1 + length(m))
        if (rest == "" || rest ~ /^[ \t]/) return rest
        line = rest
      }
      return "\001"
    }
    FNR == 1 && /^#!/ { next }
    {
      t = text_after($0)
      if (t == "\001") next
      if (rust && (substr(t, 1, 1) == "/" || substr(t, 1, 1) == "!")) next
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", t)
      if (t == "") next
      if ($0 ~ /noqa|shellcheck disable|#\[allow/) next
      if (t ~ /^v[0-9][0-9.]*$/) next
      n++
    }
    END { print n + 0 }' "$1"
}

# current: prints "path count" for every file with a counted comment, sorted.
current() {
  cd "$ROOT"
  git ls-files --cached --others --exclude-standard | sort -u | while IFS= read -r f; do
    case "$f" in
      *.sh|*.py|*.ps1|*.yml|*.toml|*.sql|*.rs|*.ts|*.tsx|*.cjs) ;;
      *) continue ;;
    esac
    case "$f" in
      capabilities/rag/library/*|*/.claude/skills/security-audit/*|.claude/skills/security-audit/*|template/.claude/skills/security-audit/*) continue ;;
    esac
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    n=$(count_file "$f")
    [ "$n" -gt 0 ] && printf '%s %s\n' "$f" "$n"
  done
  return 0
}

if [ "$mode" = update ]; then
  current > "$BASELINE"
  echo "baseline written: $(wc -l < "$BASELINE" | tr -d ' ') files"
  exit 0
fi

now=$(current)
bad=0
while IFS= read -r line; do
  [ -n "$line" ] || continue
  path=${line% *}; n=${line##* }
  base=$(awk -v p="$path" '{ c = $NF; sub(/ [0-9]+$/, ""); if ($0 == p) { print c; exit } }' "$BASELINE" 2>/dev/null || true)
  if [ -z "$base" ]; then
    echo "FAIL $path: $n comment lines, not in the baseline (a new file starts at 0)"; bad=1
  elif [ "$n" -gt "$base" ]; then
    echo "FAIL $path: $n comment lines, baseline $base"; bad=1
  fi
done <<< "$now"
[ "$bad" -eq 0 ] && echo "comment ratchet ok"
exit "$bad"
