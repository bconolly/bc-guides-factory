#!/usr/bin/env bash
# Comment ratchet: no file may gain comment lines beyond its recorded baseline.
# Usage: scripts/comment-ratchet.sh [--check | --update]
#   --check   (default) exit 1 if a file's count exceeds the baseline, or a new file has comments
#   --update  rewrite the baseline from the working tree (owner use only)
# Exit 2 means the run was refused: bad option, a baseline that is a symlink, not a regular file
# or malformed, or a file name containing a newline.
# Counted: whole-line and trailing comments in .sh .py .ps1 .yml .toml .sql .rs .ts .tsx .cjs.
# Block comments and docstrings (/* */, """ """, <# #>) are not counted.
# Not counted: shebangs, empty comments, Rust /// and //!, bare lint pragmas (noqa, noqa: E402,
# shellcheck disable=SC2086, with nothing else in the comment) and '# vN' pin tags. A trailing
# comment is a marker with a space before and after it. A marker inside a string is counted, so a
# miscount can only fail the check, never hide a comment.
# Left alone: capabilities/rag/library/ (library.py parses its header comments), the vendored security-audit
# skill, and the factory's own installed harness (.claude/, .github/scripts/), copies of the counted template/.
set -euo pipefail
ROOT="$(git -C "$(dirname "$0")/.." rev-parse --show-toplevel)"
BASELINE="$ROOT/scripts/comment-baseline.txt"
mode=check
case "${1:-}" in
  ""|--check) ;;
  --update) mode=update ;;
  *) echo "usage: comment-ratchet.sh [--check | --update]" >&2; exit 2 ;;
esac

if [ -L "$BASELINE" ] || { [ -e "$BASELINE" ] && [ ! -f "$BASELINE" ]; }; then
  echo "refusing: $BASELINE is a symlink or not a regular file" >&2; exit 2
fi
# Only --update writes into the working tree.
if [ "$mode" = update ]; then tmp=$(mktemp "$ROOT/scripts/.comment-baseline.XXXXXX"); else tmp=$(mktemp); fi
trap 'rm -f "$tmp"' EXIT

# count_file <path>: prints the number of counted comment lines.
count_file() {
  local marker rust=0
  case "$1" in
    *.sh|*.py|*.ps1|*.yml|*.toml) marker='#' ;;
    *.sql) marker='--' ;;
    *.rs|*.ts|*.tsx|*.cjs) marker='//' ;;
  esac
  case "$1" in *.rs) rust=1 ;; esac
  awk -v m="$marker" -v rust="$rust" '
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
      if (t ~ /^(noqa(: *[A-Z]+[0-9]+([, ]+[A-Z]+[0-9]+)*)?|shellcheck disable=SC[0-9]+(,SC[0-9]+)*)$/) next
      if (t ~ /^v[0-9][0-9.]*$/) next
      n++
    }
    END { print n + 0 }' "./$1"
}

# current: prints "path count" for every file with a counted comment, sorted.
current() {
  cd "$ROOT"
  git -c core.quotePath=false ls-files -z --cached --others --exclude-standard | sort -zu |
  while IFS= read -r -d '' f; do
    case "$f" in
      *$'\n'*) echo "refusing: a file name contains a newline" >&2; exit 2 ;;
      *.sh|*.py|*.ps1|*.yml|*.toml|*.sql|*.rs|*.ts|*.tsx|*.cjs) ;;
      *) continue ;;
    esac
    case "$f" in
      capabilities/rag/library/*|*/.claude/skills/security-audit/*|.claude/*|.github/scripts/*) continue ;;
    esac
    if [ -f "$f" ] && [ ! -L "$f" ]; then
      n=$(count_file "$f")
      if [ "$n" -gt 0 ]; then printf '%s %s\n' "$f" "$n"; fi
    fi
  done
}

current > "$tmp"

if [ "$mode" = update ]; then
  chmod 644 "$tmp"
  mv -f "$tmp" "$BASELINE"
  echo "baseline written: $(wc -l < "$BASELINE" | tr -d ' ') files"
  exit 0
fi

if [ -f "$BASELINE" ] && grep -qvE '^.+ [0-9]{1,9}$' "$BASELINE"; then
  echo "refusing: $BASELINE has a line that is not 'path count'" >&2; exit 2
fi
bad=0
while IFS= read -r line; do
  path=${line% *}; n=${line##* }
  base=$(P="$path" awk '{ c = $NF; sub(/ [0-9]+$/, ""); if ($0 == ENVIRON["P"]) { print c; exit } }' "$BASELINE" 2>/dev/null || true)
  if [ -z "$base" ]; then
    echo "FAIL $path: $n comment lines, not in the baseline (a new file starts at 0)"; bad=1
  elif [ "$n" -gt "$base" ]; then
    echo "FAIL $path: $n comment lines, baseline $base"; bad=1
  fi
done < "$tmp"
if [ "$bad" -eq 0 ]; then echo "comment ratchet ok"; fi
exit "$bad"
