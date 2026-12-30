#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1
PS_SH="$ROOT/template/.claude/skills/build-slice/plan-slices.sh"
. "$PS_SH" || exit 1
W=$(mktemp -d) || exit 1; trap 'drop_scratch "$W"' EXIT

HEAD3=$'## Slices and tasks\n\n| Task id | Name | Files |\n|---|---|---|'
read_as() { plan_files | tr '\t' ' ' | paste -sd ';' -; }
cell() { printf '%s\n| T1 | n | %s |\n' "$HEAD3" "$1" | read_as; }
is_cell() { local got; got=$(cell "$1"); [ "$got" = "$2" ] || { echo "cell [$1] gave [$got]"; return 1; }; }
is_plan() { local got; got=$(printf '%s\n' "${@:2}" | read_as); [ "$got" = "$1" ] || { echo "plan gave [$got]"; return 1; }; }

check "a plain and a backticked path are read" is_cell 'src/a.rs, `b.md`' 'FILE T1 src/a.rs;FILE T1 b.md'
check "spaces, commas and semicolons separate words" is_cell 'a/1 b/2,c/3;d/4' 'FILE T1 a/1;FILE T1 b/2;FILE T1 c/3;FILE T1 d/4'
check "braces expand, with an empty alternative and spaces" is_cell '`hooks/{a,b}.sh` src/x{,_test}.rs d/{e, f}' 'FILE T1 hooks/a.sh;FILE T1 hooks/b.sh;FILE T1 src/x.rs;FILE T1 src/x_test.rs;FILE T1 d/e;FILE T1 d/f'
check "nested braces are BAD and the other entries stay" is_cell 'a/{b,{c,d}} e.rs' 'FILE T1 e.rs;BAD T1'
check "an unclosed brace is BAD and the other entries stay" is_cell 'a/{b.rs, e.rs' 'FILE T1 e.rs;BAD T1'
check "two brace groups in one word are BAD" is_cell '{a,b}/{c,d} e.rs' 'FILE T1 e.rs;BAD T1'
check "brackets, closing punctuation and a leading ./ are trimmed" is_cell '(./src/a.rs). [b.md]: "c/d";' 'FILE T1 src/a.rs;FILE T1 b.md;FILE T1 c/d'
check "other words are WORD, and a folder keeps its slash" is_cell 'the Makefile, src/' 'WORD T1 the;WORD T1 Makefile;FILE T1 src/'
check "a glob becomes the folder before its first wildcard" is_cell 'src/*.rs a/b?/c d/**' 'FILE T1 src/;FILE T1 a/;FILE T1 d/'
check "a glob with no folder before it is BAD" is_cell '*.md e.rs' 'FILE T1 e.rs;BAD T1'
check "a lone star is BAD" is_cell '** e.rs' 'FILE T1 e.rs;BAD T1'
for bad in '../a.rs' 'a/..' '/etc/passwd' './/etc/x' 'a\b/c' 'a/$(id)' 'caf'$'\xc3\xa9''/x' 'a/'$'\x01' 'n/a' 'N/A:'; do
  check "a bad path is BAD and its neighbour stays: $(printf %q "$bad")" is_cell "$bad e.rs" 'FILE T1 e.rs;BAD T1'
done
for bad in '' '  ' 'n/a' '-' '"..."'; do
  check "a cell with nothing to read is BAD: '$bad'" is_cell "$bad" 'BAD T1'
done
check "a space inside backticks is BAD and nothing is read from that span" is_cell '`my file.md` `e.rs`' 'FILE T1 e.rs;BAD T1'
many() { local i; for ((i = 1; i <= $1; i++)); do printf 'd/%s ' "$i"; done; }
cap_is() { local got; got=$(printf '%s\n| T1 | n | %s |\n' "$HEAD3" "$(many "$1")" | plan_files); [ "$(grep -c '^FILE' <<<"$got")" = "$2" ] && [ "$(grep -c '^BAD' <<<"$got")" = "$3" ]; }
check "200 entries are read" cap_is 200 200 0
check "201 entries give the first 200 and BAD" cap_is 201 200 1
alts() { printf '{'; printf -- '-,%.0s' $(seq 1 $(($1 - 1))); printf '%s' '-}'; }
check "200 brace alternatives are read" is_cell "e.rs $(alts 200)" 'FILE T1 e.rs'
check "201 brace alternatives are BAD" is_cell "e.rs $(alts 201)" 'FILE T1 e.rs;BAD T1'
check "raw control bytes do not act as braces" is_cell $'d/\004a\005.rs e.rs' 'FILE T1 e.rs;BAD T1'
LONG=$(printf '%09000d' 0)
check "a very long header row is BAD and its rows are not read under an older header" is_plan 'FILE T1 a.rs;BAD 7;BAD T2' "$HEAD3" '| T1 | n | a.rs |' '' "| Task id | $LONG | Files |" '|---|---|---|' '| T2 | n | b.rs |'
check "a very long data row does not lose the header" is_plan 'BAD 5;FILE T2 b.rs' "$HEAD3" "| T1 | $LONG | a.rs |" '| T2 | n | b.rs |'
check "a very long row is BAD under its line number" is_cell "$(printf '%09000d' 0) e.rs" 'BAD 5'

check "a row with too few or too many cells is BAD" is_plan 'BAD T1;BAD T2;FILE T3 a.rs' "$HEAD3" '| T1 | a.rs |' '| T2 | n | a.rs | x |' '| T3 | n | a.rs |'
check "an escaped pipe does not add a cell" is_plan 'FILE T1 a.rs' "$HEAD3" '| T1 | x \| y | a.rs |'
check "a row without its closing pipe and with CRLF is read" is_plan 'FILE T1 a.rs' "$HEAD3"$'\r' '| T1 | n | a.rs'$'\r'
check "every row of a table with no Files column is BAD" is_plan 'BAD T1;BAD T2' '## Slices and tasks' '| Task id | Name |' '|---|---|' '| T1 | a.rs |' '| T2 | b |'
check "the Files column is found by its header in each table" is_plan 'FILE T1 a.rs;FILE T2 b.rs' '## Slices and tasks' '| Task id | **Files** | Name |' '|---|:---:|---|' '| T1 | a.rs | x |' '' '| Task id | Name | `Files` |' '|---|---|---|' '| T2 | c.rs | b.rs |'
check "a separator inside a table does not swallow the row above it" is_plan 'FILE T1 a.rs;FILE T2 b.rs' "$HEAD3" '| T1 | n | a.rs |' '|---|---|---|' '| T2 | n | b.rs |'
check "a second header directly under a table is a header" is_plan 'FILE T1 a.rs;FILE T2 b.rs' "$HEAD3" '| T1 | n | a.rs |' '| Task id | Files | Name |' '|---|---|---|' '| T2 | b.rs | n |'
stray() { is_plan 'FILE T1 a.rs;FILE T-taskid-1 c.rs;FILE T2 b.rs' "$HEAD3" '| T1 | n | a.rs |' '| T-taskid-1 | n | c.rs |' '|---|---|---|' '| T2 | n | b.rs |'; }
check "an id holding taskid before a stray separator is not taken for a header" stray
mid_header() { is_plan 'FILE T1 a.rs;FILE T2 b.rs' "$HEAD3" '| T1 | n | a.rs |' "| $1 | Files | Name |" '|---|---|---|' '| T2 | b.rs | n |'; }
for h in 'Task ID' 'TaskID' '`Task id`'; do check "a second header directly under a table is known: $h" mid_header "$h"; done
check "a bold header directly under a table is known" is_plan 'FILE T1 a.rs;FILE T2 b.rs' "$HEAD3" '| T1 | n | a.rs |' '| **Task id** | Files | Name |' '|---|---|---|' '| T2 | b.rs | n |'
check "a task id holding the word taskid is not taken for a header" is_plan 'FILE T-taskid-1 a.rs' "$HEAD3" '| T-taskid-1 | n | a.rs |'
check "rows after a blank line are read under the last header" is_plan 'FILE T1 a.rs;FILE T2 b.rs' "$HEAD3" '| T1 | n | a.rs |' '' '| T2 | n | b.rs |'
check "an odd task id is reported as its line number" is_plan 'FILE 5 a.rs;BAD 6' "$HEAD3" '| **T1** | n | a.rs |' '| a b | n | n/a |'
check "only the tasks section is read, without fences, examples and separators" is_plan 'FILE T2 b.rs' '| Task id | Files |' '|---|---|' '| T0 | z.rs |' "$HEAD3" '```' '| T1 | n | a.rs |' '```' '~~~' '## Slices and tasks' '~~~' '| (example) T1 | n | src/lib.rs |' '| T2 | n | b.rs |' '## Next' '| T3 | n | c.rs |'
check "an unclosed fence is BAD" is_plan 'FILE T1 a.rs;BAD 6' "$HEAD3" '| T1 | n | a.rs |' '```' '| T2 | n | b.rs |'
check "a plan with no task row gives one BAD line" is_plan 'BAD 0' '# Plan' 'words'
check "an empty plan gives one BAD line" test "$(printf '' | read_as)" = 'BAD 0'

never_run() {
  ( cd "$W" && : > glob.x && is_cell '$(touch ran) `touch ran` a/$(touch ran) *.x' 'WORD T1 ran;WORD T1 ran;BAD T1' && [ ! -e ran ] )
}
check "plan text is never run or expanded against the folder" never_run

for bad in 'Makefile?' '?' 'caf'$'\xc3\xa9' 'Make$x' 'a\b' 'Makefile:3' 'Makefile(new)' '`Makefile`<br>`Dockerfile`' '.' './' '..' 'src/{}.rs' '{}' 'x{ }' '/' \
  '`a.rs`/`b.rs`' '`a.rs`+`b.rs`' '`src/a.rs``src/b.rs`' 'd/`a.rs`' '`a`.rs' $'d/{a\003b}.rs'; do
  check "an unreadable word is BAD, not dropped or joined: $(printf %q "$bad")" is_cell "$bad e.rs" 'FILE T1 e.rs;BAD T1'
done
check "pure ASCII punctuation is dropped" is_cell 'e.rs - -> & + () ""' 'FILE T1 e.rs'
check "backticked paths beside brackets and punctuation are not joined" is_cell '(`a.rs`), `b.rs`. {`c/d`,`c/e`}' 'FILE T1 a.rs;FILE T1 b.rs;FILE T1 c/d;FILE T1 c/e'
check "doubled slashes and dot folders are normalised" is_cell 'src//a.rs src/./b.rs src/. a/././/c' 'FILE T1 src/a.rs;FILE T1 src/b.rs;FILE T1 src/;FILE T1 a/c'
check "an unpaired backtick is BAD and its words stay" is_cell 'a.rs `b.rs c.rs' 'FILE T1 a.rs;FILE T1 b.rs;FILE T1 c.rs;BAD T1'

check "a row after a blank line and before a separator is read, and later rows are BAD" is_plan 'FILE T1 a.rs;FILE T2 b.rs;BAD T3' "$HEAD3" '| T1 | n | a.rs |' '' '| T2 | n | b.rs |' '|---|---|---|' '| T3 | n | c.rs |'
check "a task named Files before a separator is not a header" is_plan 'FILE T1 a.rs;WORD T2 x' "$HEAD3" '| T1 | n | a.rs |' '' '| T2 | Files | x |' '|---|---|---|'
check "a row with a Files cell inside a table is not a header" is_plan 'FILE x b.rs;FILE T2 c.rs' "$HEAD3" '| x | Files | b.rs |' '|---|---|---|' '| T2 | n | c.rs |'
check "a header with a suffix directly under a table is a header" mid_header 'Task id (S2)'
check "a Task header directly under a table is known" mid_header 'Task'
check "a table headed Task is read" is_plan 'FILE T1 a.rs' '## Slices and tasks' '| Task | Files |' '|---|---|' '| T1 | a.rs |'
check "a table with another first cell gives visible BAD lines" is_plan 'BAD Id;BAD T1' '## Slices and tasks' '| Id | Files |' '|---|---|' '| T1 | a.rs |'
check "a row with a Files cell and no digit is not taken for a header" is_plan 'FILE T1 a.rs;WORD Parser x' "$HEAD3" '| T1 | n | a.rs |' '' '| Parser | Files | x |' '|---|---|---|'
check "a row without its leading pipe after a table is BAD" is_plan 'FILE T1 a.rs;BAD 6;BAD 7;FILE T4 d.rs' "$HEAD3" '| T1 | n | a.rs |' 'T2 | n | b.rs |' 'T3 | n | c.rs' '| T4 | n | d.rs |'
check "a table without outer pipes is BAD" is_plan 'FILE T1 a.rs;BAD 8;BAD 9' "$HEAD3" '| T1 | n | a.rs |' '' 'Task id | Name | Files' '---|---|---' 'T2 | n | b.rs'
check "a fence is closed only by its own marker" is_plan 'FILE T1 a.rs;FILE T3 c.rs' "$HEAD3" '| T1 | n | a.rs |' '````' '~~~' '```' '````x' '| T2 | n | b.rs |' '`````' '| T3 | n | c.rs |'
check "a backtick line that is not a fence hides nothing" is_plan 'FILE T1 a.rs' "$HEAD3" '```x``` inline' '| T1 | n | a.rs |'
check "only the template's example row is skipped" is_plan 'BAD 6;BAD 7;FILE T1 a.rs' "$HEAD3" '| (example) T1 | Parser | `src/lib.rs` |' '| (example) T1 | n | other.rs |' '| (example) T2 | n | src/lib.rs |' '| T1 | n | a.rs |'
check "two Files columns make the rows BAD" is_plan 'BAD T1' '## Slices and tasks' '| Task id | Files | Files |' '|---|---|---|' '| T1 | a.rs | b.rs |'
check "a new section forgets the header" is_plan 'FILE T1 a.rs;BAD T2' "$HEAD3" '| T1 | n | a.rs |' '## Slices and tasks' '| T2 | n | b.rs |'
check "a very long row inside a table and a stray separator keep the header" is_plan 'FILE T1 a.rs;BAD 6;FILE T2 b.rs' "$HEAD3" '| T1 | n | a.rs |' "| $(printf '%09000d' 0) |" '|---|---|---|' '| T2 | n | b.rs |'

NAMES=(a b_1 c-2 .d x@y z+w Ee)
SEPS=(' ' ', ' '; ' ',')
gen_group() {
  local i k=$((RANDOM % 4 + 1)) dir ext sep names=() list=''
  pick "${NAMES[@]}"; dir=$PICK; pick "${NAMES[@]}"; dir="$dir/$PICK"
  pick rs md sh; ext=$PICK; pick "${SEPS[@]}"; sep=$PICK
  G_PLAIN=''; G_TICK=''; G_WANT=()
  for ((i = 0; i < k; i++)); do
    pick "${NAMES[@]}"
    G_PLAIN="$G_PLAIN$dir/$PICK$i.$ext$sep"; G_TICK="$G_TICK\`$dir/$PICK$i.$ext\`$sep"
    list="$list${list:+,}$PICK$i"; G_WANT+=("$dir/$PICK$i.$ext")
  done
  G_BRACE="\`$dir/{$list}.$ext\`"; [ $((RANDOM % 2)) = 0 ] || G_BRACE="$dir/{$list}.$ext"
}
forms_agree() {
  local n p
  : > "$W/want"; for p in plain tick brace; do printf '%s\n' "$HEAD3" > "$W/$p"; done
  for ((n = 1; n <= 400; n++)); do
    gen_group
    printf '| T%s | n | %s |\n' "$n" "$G_PLAIN" >> "$W/plain"
    printf '| T%s | n | %s |\n' "$n" "$G_TICK" >> "$W/tick"
    printf '| T%s | n | %s |\n' "$n" "$G_BRACE" >> "$W/brace"
    for p in "${G_WANT[@]}"; do printf 'FILE\tT%s\t%s\n' "$n" "$p" >> "$W/want"; done
  done
  for p in plain tick brace; do plan_files < "$W/$p" | diff - "$W/want" >/dev/null || { echo "$p differs"; return 1; }; done
}
seed_rng 1807
check "property: paths written plain, backticked or braced give the same list" forms_agree

BITS=('|' '|' '|' ' ' ' ' $'\t' $'\n' $'\n' '`' '{' '}' ',' ';' '.' '..' '/' '*' '?' '\' '$(x)' '(' ')' '-' ':' 'a' 'B' '1' 'n/a' 'Files' 'Task id' '---' '## ' '```' $'\r' $'\x01' $'\x03' $'\e' $'\xff' $'\xc3')
gen_plan() {
  local i n=$((RANDOM % 60))
  { [ $((RANDOM % 4)) = 0 ] || printf '%s\n| T1 | n | ' "$HEAD3"
    for ((i = 0; i < n; i++)); do
      if [ $((RANDOM % 30)) = 0 ]; then printf '\0'; else pick "${BITS[@]}"; printf '%s' "$PICK"; fi
    done
  } > "$W/any"
}
shaped() {
  local out
  out=$(plan_files < "$W/any") || return 1
  [ -n "$out" ] && ! LC_ALL=C grep -qvE $'^((FILE|WORD)\t[A-Za-z0-9._-]+\t[A-Za-z0-9._/@+-]+|BAD\t[A-Za-z0-9._-]+)$' <<<"$out"
}
any_input() {
  local n
  for ((n = 0; n < 400; n++)); do gen_plan; shaped || { echo "case $n: $(od -c "$W/any" | head -20)"; return 1; }; done
}
seed_rng 2611
check "property: any input ends in entries or BAD, never a crash" any_input

WORDS=(a 1 b.rs / . .. '*' '?' '`' '{' '}' ',' ';' ':' '(' ')' '<br>' '\' '$' '-' '+' "'" '"' '!' '|' $'\001' $'\003' $'\xc3\xa9' $'\xe2\x80\x94' 'n/a')
gen_word() {
  local i k=$((RANDOM % 6 + 1))
  WORD=''
  for ((i = 0; i < k; i++)); do pick "${WORDS[@]}"; WORD="$WORD$PICK"; done
  [[ $WORD == *[a1]* ]] || WORD="${WORD}a"
}
no_word_is_lost() {
  local n out
  printf '%s\n' "$HEAD3" > "$W/any"
  for ((n = 1; n <= 600; n++)); do gen_word; printf '| T%s | n | zz/anchor %s |\n' "$n" "$WORD"; done >> "$W/any"
  out=$(plan_files < "$W/any" | awk -F'\t' '{ n[$2]++ } $1 == "BAD" { bad[$2] = 1 } END { for (i = 1; i <= 600; i++) if (n["T" i] < 2 && !bad["T" i]) print "T" i }')
  [ -z "$out" ] || { grep -aE "^\| ($(paste -sd '|' - <<<"$out")) " "$W/any" | head -5; return 1; }
}
seed_rng 3107
check "property: every word with a letter or digit gives an entry or BAD" no_word_is_lost

gen_rows() {
  local n id row name
  printf '%s\n' "$HEAD3"; ROWS=()
  for ((n = 1; n <= 12; n++)); do
    pick "T$n" "T$n" "T-taskid-$n" "**T$n**" "(example) T1" "Task$n"; id=$PICK
    pick n n Files 'Task id' Slice; name=$PICK
    row="| $id | $name | m$n/f |"
    case $((RANDOM % 12)) in
      0) echo ;; 1) echo '|---|---|---|' ;; 2) printf '\n| Task id | Name | Files |\n|---|---|---|\n' ;;
      3) echo '| Slice | Goal | Notes |'; echo '|---|---|---|' ;; 4) row=${row#| } ;; 5) printf '```\n~~~\n```\n' ;;
    esac
    printf '%s\n' "$row"; ROWS+=("$id")
    [ $((RANDOM % 4)) != 0 ] || echo '|---|---|---|'
  done
}
no_row_is_lost() {
  local k n out line
  for ((k = 0; k < 60; k++)); do
    gen_rows > "$W/gen"; mv "$W/gen" "$W/any"
    out=$(plan_files < "$W/any")
    for ((n = 1; n <= 12; n++)); do
      grep -qF "m$n/f" <<<"$out" && continue
      line=$(grep -nF "m$n/f" "$W/any" | cut -d: -f1)
      grep -qxF -e "BAD"$'\t'"${ROWS[n - 1]}" -e "BAD"$'\t'"$line" <<<"$out" || { echo "row $n lost"; cat "$W/any"; return 1; }
    done
  done
}
seed_rng 977
check "property: every task row gives an entry or BAD" no_row_is_lost

rep() { S="$1" awk -v n="$2" 'BEGIN { for (i = 0; i < n; i++) printf "%s", ENVIRON["S"] }'; }
in_time() { timeout 20 bash -c '. "$1"; plan_files' _ "$PS_SH" < "$W/any"; }
TICKS='```'
for m in '- ' '* ' '1. ' '10) ' '> '; do
  q='  '; [ "$m" != '> ' ] || q='> '
  check "a fence after '$m' is closed by its own closing line" is_plan 'FILE T1 a.rs' "$HEAD3" "$m$TICKS" "${q}code" "$q$TICKS" '| T1 | n | a.rs |'
done
check "a quoted fence line does not close a plain fence" is_plan 'FILE T1 a.rs;FILE T2 b.rs;BAD 11' "$HEAD3" '| T1 | n | a.rs |' "$TICKS" "> $TICKS" '## Next' "$TICKS" '| T2 | n | b.rs |' "$TICKS"
check "two tables around marked fences are both read" is_plan 'FILE T1 a.rs;FILE T2 b.rs' "$HEAD3" '| T1 | n | a.rs |' '' "- $TICKS" '  code' "  $TICKS" '' '| Task id | Name | Files |' '|---|---|---|' '| T2 | n | b.rs |' '' "- $TICKS" '  code' "  $TICKS"
for m in "    " "- " "> " "  "; do
  close="$m"; [ "$m" != '- ' ] || close='  '
  check "a row inside a fence opened after '$m' is BAD" is_plan 'BAD 7;FILE T1 a.rs' "$HEAD3" '| T1 | n | a.rs |' "$m$TICKS" '| T2 | n | b.rs |' "$close$TICKS"
done
check "a line starting #12 under a table is BAD" is_plan 'FILE T1 a.rs;BAD 6' "$HEAD3" '| T1 | n | a.rs |' '#12 | n | c.rs |'
check "a heading holding a pipe under a table is not a row" is_plan 'FILE T1 a.rs' "$HEAD3" '| T1 | n | a.rs |' '### a | b'
long_id() { printf 't%.0s' $(seq 1 "$1"); }
check "an id of 200 characters is printed" is_plan "FILE $(long_id 200) a.rs" "$HEAD3" "| $(long_id 200) | n | a.rs |"
check "an id over 200 characters is reported by its line number" is_plan 'FILE 5 a.rs' "$HEAD3" "| $(long_id 201) | n | a.rs |"
check "a header with no separator forgets the columns" is_plan 'FILE T1 a.rs;BAD 7;BAD T2' "$HEAD3" '| T1 | n | a.rs |' '' '| Task id | Files | Name |' '| T2 | b.rs | n |'
check "a table that starts with a separator forgets the columns" is_plan 'FILE T1 a.rs;BAD T2' "$HEAD3" '| T1 | n | a.rs |' '' '|---|---|---|' '| T2 | n | b.rs |'
for span in '`a,b.rs`' '`a;b.rs`' '`{a,b},c.rs`'; do
  check "a comma or semicolon inside a code span is BAD: $span" is_cell "$span e.rs" 'FILE T1 e.rs;BAD T1'
done
check "a quoted table row after a blank line is BAD" is_plan 'FILE T1 a.rs;BAD 7' "$HEAD3" '| T1 | n | a.rs |' '' '> | T2 | n | b.rs |'
blank_fence_is_quick() {
  { printf '%s\n%s' "$HEAD3" '```'; rep ' ' 500000; printf 'x\n'; rep ' ' 500000; printf '```\n| T1 | n | a.rs |\n%s' '```'; rep ' ' 500000; printf 'x\n```\n'; } > "$W/any"
  [ "$(in_time | tr '\t' ' ')" = 'FILE T1 a.rs' ]
}
check "long blank runs on fence lines are read in bounded time" blank_fence_is_quick

word_of() { printf '%s/a' "$(rep d $(($1 - 2)))"; }
check "a word of 1000 characters is read" is_cell "$(word_of 1000)" "FILE T1 $(word_of 1000)"
check "a word of 1001 characters is BAD and not printed" is_cell "$(word_of 1001) e.rs" 'FILE T1 e.rs;BAD T1'
output_is_small() {
  { printf '%s\n' "$HEAD3"; rep "| T1 | n | $(rep d 4000)/{$(rep a, 1900)a} |"$'\n' 125; } > "$W/any"
  local bytes; bytes=$(in_time | wc -c)
  [ "$bytes" -lt 10000 ] || { echo "$bytes bytes of output"; return 1; }
}
check "words over the limit are not printed, even from a 1 MB plan" output_is_small
lines_are() { local got; got=$(in_time | wc -l); [ "$got" -eq "$1" ] || { echo "$2 '$3': $got lines, not $1"; return 1; }; }
big_is_quick() {
  local i unit units=(' ' ')' '{' '{a,' '{a}' '`' './' 'a ' '\|' '|') one=(1 1 1 1 1 2 1 1 1 2) many=(120 120 120 240 120 120 120 24120 120 120)
  for i in "${!units[@]}"; do
    unit=${units[i]}
    { printf '%s\n' "$HEAD3"
      printf '| T1 | n | '; rep "$unit" $((450000 / ${#unit})); printf ' |\n'
      rep "$unit" $((450000 / ${#unit}))
    } > "$W/any"
    lines_are "${one[i]}" 'one long row of' "$unit" || return 1
    { printf '%s\n' "$HEAD3"; rep "| T1 | n | $(rep "$unit" $((7900 / ${#unit})))x |"$'\n' 120; } > "$W/any"
    lines_are "${many[i]}" 'many rows of' "$unit" || return 1
  done
}
check "a plan near 1 MB is read in bounded time" big_is_quick
long_prefix_is_quick() {
  { printf '%s\n' "$HEAD3"; rep "| T1 | n | $(rep d 4000)/{$(rep a, 1900)a} |"$'\n' 125; } > "$W/any"
  [ "$(in_time | grep -c '^BAD')" = 125 ]
}
check "a long prefix with many brace alternatives is read in bounded time" long_prefix_is_quick

slices_of() { LC_ALL=C awk -v f="$1" "$PLAN_SLICES_AWK"' BEGIN { read_slices(f); for (t in slice_of) print t "=" slice_of[t] }' </dev/null | LC_ALL=C sort | paste -sd ' ' -; }
printf '%s\n' '## Slices and tasks' '| Task id | Slice | Files |' '|---|---|---|' '| T1 | S1 | a |' '| Task id | Name | `Slice` |' '| T2 | n | S2 |' '| Task id | Name | Other |' '| T3 | S3 | x |' '## Else' '| T4 | S4 | a |' > "$W/slices"
check "read_slices still finds Slice by header and falls back to the second column" test "$(slices_of "$W/slices")" = '---=--- T1=S1 T2=S2 T3=S3'


OV_DIR="$ROOT/template/.claude"
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false \
  GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t \
  GIT_AUTHOR_DATE=2026-12-24T12:00:00Z GIT_COMMITTER_DATE=2026-12-24T12:00:00Z
g() { git -C "$R" "$@"; }
put() { mkdir -p "$R/$(dirname -- "$1")" && printf '%s\n' "${2:-$RANDOM $1}" > "$R/$1"; }
plan_of() { local i=0 c; mkdir -p "$R/docs/plan/items/$1"; { printf '%s\n' "$HEAD3"; for c in "${@:2}"; do i=$((i+1)); printf '| T%s | secretprose | %s |\n' "$i" "$c"; done; } > "$R/docs/plan/items/$1/plan.md"; }
save() { g add -A && g commit -qm x; }
on() { g checkout -q -B "$1" main; }
back() { save && g checkout -q main; }
item() { local f; on "$2"; plan_of "$1" "$3"; for f in "${@:4}"; do put "$f"; done; back; }
fresh() { R="$W/$1"; rm -rf "$R"; cp -R "$W/base" "$R"; }
run() { OUT=$(CLAUDE_PROJECT_DIR="$R" timeout "${LIMIT:-120}" bash "${OV:-$OV_DIR/skills/plan-approval/check-overlap.sh}" "$@" 2>&1); RC=$?; }
has() { grep -qxF -- "$1" <<<"$OUT" || { printf 'no line [%s] in:\n%s\n' "$1" "$OUT"; return 1; }; }
hasnt() { ! grep -qF -- "$1" <<<"$OUT" || { printf '[%s] is in:\n%s\n' "$1" "$OUT"; return 1; }; }
gives() { [ "$RC" = "$1" ] || { printf 'exit %s:\n%s\n' "$RC" "$OUT"; return 1; }; shift; local l; for l; do has "$l" || return 1; done; }
mine() { plan_of FEAT-a "$@"; run FEAT-a; }
SEEN='NOT SEEN: uncommitted or unpushed work, forks, branches no marker names, new top-level names without an extension'
R="$W/base"; git init -q -b main "$R" && put src/pay.rs && put src/ui/menu.rs && put Makefile && put tests/a.sh && save && g update-ref refs/remotes/origin/main HEAD

basic() {
  fresh basic; item FEAT-b item/FEAT-b 'src/ui/menu.rs' src/pay.rs docs/plan/x.md; plan_of FEAT-a 'src/pay.rs, src/ui/, docs/plan/x.md'
  run FEAT-a
  local want="OVERLAP: FEAT-b (not approved, last commit 24/12/2026)
  same file: src/pay.rs (planned here by T1, changed there)
  possible: src/ui/ (planned here by T1), src/ui/menu.rs (planned there by T1)
SHARES FILES: T1
FREE TO BUILD: none
$SEEN
OVERLAP CHECK: 1 item overlaps"
  [ "$RC" = 1 ] && [ "$OUT" = "$want" ] || { printf 'exit %s:\n%s\n' "$RC" "$OUT"; return 1; }
}
check "overlaps are listed as planned or changed, and docs/plan is left out" basic
none() { fresh none; item FEAT-b item/FEAT-b tests/a.sh tests/a.sh; mine src/pay.rs; gives 0 && [ "$OUT" = "$SEEN
OVERLAP CHECK: none found" ]; }
check "with nothing shared the result is none found" none
new_name() { fresh newname; item FEAT-b item/FEAT-b 'Dockerfile, tests/a.sh'; mine 'Dockerfile, src/pay.rs'; gives 0 "$SEEN"; }
check "the same new top-level name with no extension is not matched, and the result says so" new_name

marker() { put "docs/plan/${4:-items}/$1/APPROVED" $'01/01/2026\n'"$3"$'\n'"$1"$'\r\n'"$2"; }
mark() { marker "$1" "$2${3:-}" h; plan_of "$1" src/pay.rs; }
labels() {
  fresh labels; on claude/one; plan_of FEAT-b src/pay.rs; put src/pay.rs
  marker FEAT-b claude/one "$(g hash-object --no-filters -- docs/plan/items/FEAT-b/plan.md)"; back
  g checkout -q claude/one; sed -i 3s/.*/FEAT-z/ "$R/docs/plan/items/FEAT-b/APPROVED"; save; mine src/pay.rs
  has 'OVERLAP: FEAT-b (not approved, last commit 24/12/2026)' || return 1
  g reset -q --hard HEAD~1; g checkout -q main
  g update-ref refs/remotes/origin/claude/one claude/one; g update-ref refs/remotes/origin/item/FEAT-b claude/one; g branch -qD claude/one
  mine src/pay.rs
  gives 1 'OVERLAP: FEAT-b (approved, last commit 24/12/2026)' '  same file: src/pay.rs (planned here by T1, planned and changed there by T1)' 'OVERLAP CHECK: 1 item overlaps'
}
check "an approved item on origin branches only is one item, planned and changed" labels
archived_plan() { put "docs/plan/archive/$1/plan.md" "$HEAD3"$'\n'"| T1 | n | $2 |"; }
closed() {
  fresh closed; on claude/c; archived_plan FEAT-c src/pay.rs; marker FEAT-c claude/c h archive; back
  mine src/pay.rs; has 'OVERLAP: FEAT-c (not approved, last commit 24/12/2026)' || return 1
  put docs/plan/archive/FEAT-c/done; g add docs/plan/archive && g commit -qm a && g update-ref refs/remotes/origin/main HEAD; run FEAT-a; gives 0
}
check "a closed item is open until it is archived on origin/main" closed
landed() { g merge -q item/FEAT-b && g update-ref refs/remotes/origin/main HEAD; }
on_main() { fresh "$1"; on item/FEAT-b; plan_of FEAT-b src/pay.rs; marker FEAT-b item/FEAT-b "$(g hash-object --no-filters -- docs/plan/items/FEAT-b/plan.md)"; back; landed; mkdir -p "$R/docs/plan/items"; }
listed() { mine src/pay.rs; gives 1 'OVERLAP: FEAT-b (approved, last commit 24/12/2026)' '  same file: src/pay.rs (planned here by T1, planned there by T1)' 'OVERLAP CHECK: 1 item overlaps'; }
merged() { on_main merged; listed; }
check "an item whose branch is already in origin/main is still open" merged
branch_gone() { on_main deleted; g branch -qD item/FEAT-b; listed; }
check "an item open on origin/main with no branch is listed" branch_gone
archived_there() { on_main there; archived_plan FEAT-b src/pay.rs; save; g update-ref refs/remotes/origin/main HEAD; mkdir -p "$R/docs/plan/items"; mine src/pay.rs; gives 0; }
check "an item on origin/main that is also archived there is not listed" archived_there
unmarked() { fresh unmarked; item FEAT-b item/FEAT-b src/pay.rs; landed; mine src/pay.rs; gives 0; }
check "an item on origin/main with no marker is not listed" unmarked
own_on_main() { on_main ownmain; run FEAT-b; gives 0; }
check "the item being checked is not listed against itself from origin/main" own_on_main
both_plans() {
  fresh both; on item/FEAT-b; plan_of FEAT-b src/pay.rs
  marker FEAT-b item/FEAT-b "${1:-$(g hash-object --no-filters -- docs/plan/items/FEAT-b/plan.md)}"; back; landed
  g checkout -q item/FEAT-b; plan_of FEAT-b "src/pay.rs, $2"; [ -z "$1" ] || marker FEAT-b item/FEAT-b "$(g hash-object --no-filters -- docs/plan/items/FEAT-b/plan.md)"
  GIT_COMMITTER_DATE=2026-12-23T12:00:00Z back; mkdir -p "$R/docs/plan/items"; mine src/pay.rs "$2"
  gives 1 && [ "$OUT" = "OVERLAP: FEAT-b (not approved, last commit 23/12/2026)
  same file: src/pay.rs (planned here by T1, planned there by T1)
  same file: $2 (planned here by T2, planned there by T1)
SHARES FILES: T1, T2
FREE TO BUILD: none
$SEEN
OVERLAP CHECK: 1 item overlaps" ] || { echo "$OUT"; return 1; }
}
check "both plans count, and an unapproved branch takes the approval of origin/main away" both_plans '' tests/a.sh
check "an approved branch does not approve an item that origin/main does not" both_plans h tests/a.sh
main_only_plan() {
  on_main mainplan; g checkout -q item/FEAT-b; plan_of FEAT-b tests/a.sh; back; mkdir -p "$R/docs/plan/items"
  mine src/pay.rs; gives 1 '  same file: src/pay.rs (planned here by T1, planned there by T1)' 'OVERLAP CHECK: 1 item overlaps'
}
check "a branch claiming an item cannot hide what origin/main plans for it" main_only_plan
local_main() {
  fresh local; item FEAT-c item/FEAT-c src/ui/; plan_of FEAT-b tests/a.sh; marker FEAT-b main h; put src/ui/menu.rs; save
  mine tests/a.sh; gives 0
}
check "unpushed commits on main itself are not an item" local_main
origin_head() {
  fresh ohead; on claude/z; plan_of FEAT-b src/pay.rs; marker FEAT-b HEAD h; back; g update-ref refs/remotes/origin/claude/z claude/z; g branch -qD claude/z
  g symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/claude/z; mine src/pay.rs; gives 0
}
check "origin/HEAD is not read as a branch" origin_head
big_marker() { fresh bm; on claude/1; marker FEAT-b "claude/1"$'\n'"$(rep x 100000)" h; back; mine src/pay.rs; gives 1 'UNREADABLE: FEAT-b (marker)'; }
check "an oversized marker is unreadable" big_marker
head_counts() {
  fresh head; item FEAT-b item/FEAT-b src/pay.rs src/other; plan_of FEAT-a src/ui/; on claude/mine; put src/pay.rs; save
  run FEAT-a; has '  same file: src/pay.rs (changed here, planned there by T1)' || return 1
  g checkout -q --detach; run FEAT-a; has '  same file: src/pay.rs (changed here, planned there by T1)' || return 1
  g checkout -q item/FEAT-b; mine src/ui/; gives 0
}
check "HEAD's changes are this item's unless HEAD is another item's branch" head_counts

words() {
  fresh words; item FEAT-b item/FEAT-b 'Makefile, tests, zzword' src/new.rs; plan_of FEAT-a 'Makefile' 'tests/a.sh' 'all of it' 'src/pay.rs, *.md' 'SKILL.md'
  run FEAT-a
  gives 1 '  same file: Makefile (planned here by T1, planned there by T1)' '  possible: tests/a.sh (planned here by T2), tests/ (planned there by T1)' 'UNREADABLE: FEAT-a T3 (Files)' 'UNREADABLE: FEAT-a T4 (Files)' 'NOTE: new or shortened name: SKILL.md (FEAT-a T5)' 'OVERLAP CHECK: 1 item overlaps, 2 cells unreadable' && hasnt zzword && hasnt ' all'
}
check "a word counts only as a top-level name, and prose or a BAD cell is unreadable" words
no_plan() { fresh noplan; on item/FEAT-b; marker FEAT-b x ''; put src/pay.rs; back; mine src/pay.rs; gives 1 'NOTE: no plan yet: FEAT-b' 'OVERLAP: FEAT-b (not approved, last commit 24/12/2026)'; }
check "an item with no plan yet is noted" no_plan

L200=$(printf 'n%.0s' $(seq 1 201))
odd_ids_hidden() {
  local id='[A-Za-z0-9._-]{1,200}'
  ! sed -E 's/, (planned|planned and changed|changed) there/)/' <<<"$OUT" | grep -oE ' by [^)]*' | LC_ALL=C grep -qvxE " by $id(, $id)*( and [0-9]+ more)?"
}
hostile() {
  local n i bad
  fresh hostile; on item/FEAT-b; plan_of FEAT-b "src/, $L200/a"
  for bad in '$(touch ran)' 'OVERLAP CHECK: none found' $'e\e[2J' "$L200"; do printf '| %s | n | src/ |\n' "$bad"; done >> "$R/docs/plan/items/FEAT-b/plan.md"
  printf '| %s | n | src/pay.rs |\n' "$(rep z 200)" >> "$R/docs/plan/items/FEAT-b/plan.md"
  for bad in $'a\nOVERLAP CHECK: none found' $'t\tab' $'e\e[2J' 'sp ace' '$(touch ran)' 'x`y' "$L200" $'caf\xc3\xa9' '-rf' '*'; do put "src/$bad"; done
  put $'z\nMakefile'
  for ((i = 0; i < 30; i++)); do gen_text; put "src/h$i$(tr -d / <<<"$TEXT")"; done; back
  mine "src/, Makefile, $L200/a"
  n=$(grep -c 'a file whose name cannot be shown (changed there)' <<<"$OUT")
  [ "$RC" = 1 ] && [ "$n" -ge 10 ] && grep -qF "planned there by $(rep z 200)" <<<"$OUT" && odd_ids_hidden && hasnt "$L200" && hasnt secretprose && hasnt 'touch ran' && hasnt 'file: Makefile' && ! grep -qx 'OVERLAP CHECK: none found' <<<"$OUT" &&
    ! LC_ALL=C grep -qvE '^(  (possible|same file): ([A-Za-z0-9._/@+-]{1,200}|a file whose name cannot be shown).*|  and [0-9]+ more|OVERLAP: FEAT-b .*|SHARES FILES: (none|T1)|FREE TO BUILD: (none|T2)|NOTE: new or shortened name: a file whose name cannot be shown \(FEAT-[ab] T1\)|NOT SEEN: .*|OVERLAP CHECK: 1 item overlaps)$' <<<"$OUT" || { echo "$n: $OUT"; return 1; }
}
seed_rng 4099
check "property: hostile names and plan text never reach the output" hostile
capped_output() { local i; fresh cap; on item/FEAT-b; plan_of FEAT-b docs/x; for ((i = 100; i < 230; i++)); do put "src/f$i"; done; back; mine src/ n/a; gives 1 '  and 30 more' 'UNREADABLE: FEAT-a T2 (Files)' && [ "$(grep -c '^  possible' <<<"$OUT")" = 100 ]; }
check "one item shows at most 100 lines and counts the rest" capped_output
capped_unreadable() { local i c=(); for ((i = 0; i < 101; i++)); do c+=(n/a); done; fresh cells; mine "${c[@]}"; gives 1 '  and 1 more' 'OVERLAP CHECK: 0 items overlap, 101 cells unreadable' && [ "$(grep -c '^UNREADABLE' <<<"$OUT")" = 100 ]; }
check "unreadable lines are capped the same way and still counted" capped_unreadable

PATHS=(src/pay.rs src/ui/ src/ui/menu.rs src/ Makefile tests tests/a.sh n/e.rs)
random_cell() { local i; pick "${PATHS[@]}"; CELL=$PICK; for i in 1 2; do pick "${PATHS[@]}"; CELL="$CELL, $PICK"; done; }
bare() { sed -E -e '/^(SHARES FILES|FREE TO BUILD): /d' -e 's/ here by .*, (planned and changed|planned|changed) there/ here, \1 there/' -e 's/ (here|there) by [^)]*\)/ \1)/g'; }
pairs() { bare <<<"$OUT" | sed -nE -e 's/^  same file: (.*) \((.*) here, (.*) there\)$/\1|\2|\1|\3/p' -e 's/^  possible: (.*) \((.*) here\), (.*) \((.*) there\)$/\1|\2|\3|\4/p' | LC_ALL=C sort; }
symmetric() {
  local n a b
  for n in 1 2 3 4 5 6; do
    fresh sym; random_cell; item FEAT-a item/FEAT-a "$CELL" src/pay.rs; random_cell; pick src/ui/menu.rs tests/a.sh n/e.rs; item FEAT-b item/FEAT-b "$CELL" "$PICK"
    g checkout -q item/FEAT-a; run FEAT-a; a=$(pairs)
    g checkout -q item/FEAT-b; run FEAT-b; b=$(pairs | awk -F'|' '{ print $3 "|" $4 "|" $1 "|" $2 }' | LC_ALL=C sort)
    [ "$a" = "$b" ] || { printf 'case %s:\n%s\n--\n%s\n' "$n" "$a" "$b"; return 1; }
  done
}
seed_rng 5521
check "property: A overlaps B exactly as B overlaps A" symmetric
ordered() {
  local n
  fresh "$1"; item "$2" claude/1 "$3"; item "$4" claude/2 "$5"
  for n in "1:$2" "2:$4"; do g checkout -q "claude/${n%:*}"; marker "${n#*:}" "claude/${n%:*}" h; back; done
  mine "${@:6}"
}
any_order() {
  local first
  ordered o1 FEAT-b 'src/pay.rs, src/ui/' FEAT-c src/pay.rs src/ui/menu.rs src/pay.rs; first=$OUT
  ordered o2 FEAT-c src/pay.rs FEAT-b 'src/ui/, src/pay.rs' src/ui/menu.rs src/pay.rs
  [ "$first" = "$OUT" ] && has 'OVERLAP CHECK: 2 items overlap' || { printf '%s\n--\n%s\n' "$first" "$OUT"; return 1; }
  ordered o3 FEAT-c src/pay.rs FEAT-b 'src/ui/, src/pay.rs' src/pay.rs src/ui/menu.rs
  [ "$(bare <<<"$first")" = "$(bare <<<"$OUT")" ] && has 'SHARES FILES: T1, T2' && has 'FREE TO BUILD: none' && has 'OVERLAP CHECK: 2 items overlap' || { printf '%s\n--\n%s\n' "$first" "$OUT"; return 1; }
}
check "property: branch and row order never matter" any_order
read_only_run() {
  local before
  fresh ro; item FEAT-b claude/1 src/pay.rs src/pay.rs; plan_of FEAT-a src/pay.rs; g status >/dev/null; touch "$R/src/pay.rs"
  before=$(tree_of "$R"); run FEAT-a; [ "$RC" = 0 ] && [ "$before" = "$(tree_of "$R")" ]
}
check "property: a run changes no file, ref, index or config" read_only_run

both_sides() {
  fresh sides; item FEAT-b item/FEAT-b tests/a.sh; on claude/b2; plan_of FEAT-b zz.rs src/pay.rs; marker FEAT-b claude/b2 h; back
  mine Makefile src/pay.rs src/ui/menu.rs
  gives 1 '  same file: src/pay.rs (planned here by T2, planned there by T2)' 'SHARES FILES: T2' 'FREE TO BUILD: T1'
}
check "both sides are named, and a task after a waiting one is not free" both_sides
never_free() {
  local c
  fresh never; item FEAT-b item/FEAT-b src/pay.rs
  for c in n/a 'all of it' 'a.rs `b'; do
    mine Makefile src/ui/menu.rs "$c" tests/ src/pay.rs
    gives 1 'SHARES FILES: T5' 'FREE TO BUILD: T1, T2' || return 1
  done
  mine n/a Makefile src/pay.rs; gives 1 'SHARES FILES: T3' 'FREE TO BUILD: none' || return 1
  mine src/ Makefile; gives 1 'SHARES FILES: T1' 'FREE TO BUILD: none'
}
check "an unreadable cell is never free and holds later tasks, and a possible match shares" never_free
changed_file() {
  fresh chg; item FEAT-b item/FEAT-b src/pay.rs; on claude/mine; put src/pay.rs; save
  mine src/pay.rs Makefile
  gives 1 '  same file: src/pay.rs (planned and changed here, planned there by T1)' 'SHARES FILES: none' 'FREE TO BUILD: T1, T2'
}
check "a file this branch changed belongs to no task" changed_file
many_cells() { local i; CELLS=(); for ((i = 0; i < $1; i++)); do CELLS+=("$2"); done; }
long_lists() {
  local id first=() i all
  many_cells 25 src/pay.rs
  fresh lists; item FEAT-b item/FEAT-b src/pay.rs; on claude/b2; plan_of FEAT-b "${CELLS[@]}"; marker FEAT-b claude/b2 h; back; mine "${CELLS[@]}"
  all=$(printf 'T%s, ' {1..20}); all=${all%, }
  gives 1 '  same file: src/pay.rs (planned here by T1, T2, T3, T4, T5 and 20 more, planned there by T1, T2, T3, T4, T5 and 20 more)' \
    "SHARES FILES: $all and 5 more" 'FREE TO BUILD: none' || return 1
  many_cells 25 Makefile; mine "${CELLS[@]}"; printf '| %s | n | src/pay.rs |\n' "$(rep z 200)" >> "$R/docs/plan/items/FEAT-a/plan.md"; run FEAT-a
  gives 1 "SHARES FILES: $(rep z 200)" "FREE TO BUILD: $all and 5 more" &&
    has "  same file: src/pay.rs (planned here by $(rep z 200), planned there by T1, T2, T3, T4, T5 and 20 more)"
}
check "long task lists and long ids stay bounded" long_lists

POOL=(src/pay.rs src/ui/ src/ui/menu.rs tests/a.sh Makefile n/e.rs src/other.rs)
shares() { local q; for q in "${@:2}"; do [[ $1 == "$q" || ($1 == */ && $q == "$1"*) || ($q == */ && $1 == "$q"*) ]] && return 0; done; return 1; }
OLD="$W/old/.claude"; mkdir -p "$OLD/hooks" "$OLD/skills/plan-approval" "$OLD/skills/build-slice"
cp "$OV_DIR/hooks/item-dir.sh" "$OLD/hooks/"; cp "$OV_DIR/skills/build-slice/plan-slices.sh" "$OLD/skills/build-slice/"
BEFORE=c2b5ee776473163f8b5b172d96c81ec7a31a2506
old_present() {
  git -C "$ROOT" cat-file blob "$BEFORE:template/.claude/skills/plan-approval/check-overlap.sh" > "$OLD/skills/plan-approval/check-overlap.sh" 2>/dev/null && return 0
  echo "commit $BEFORE is not in this clone: check out with full history (actions/checkout fetch-depth: 0)"; return 1
}
check "the script as it was before tasks were named is in this clone" old_present
as_before() {
  local new=$OUT rc=$RC
  OV="$OLD/skills/plan-approval/check-overlap.sh" run FEAT-a
  [ "$rc" = "$RC" ] && [ "$(bare <<<"$new")" = "$OUT" ] || { printf 'exit %s, before %s:\n%.3000s\n--\n%.3000s\n' "$rc" "$RC" "$new" "$OUT"; return 1; }
}
free_exactly() {
  local n i t cells theirs free shared blocked file gone
  for ((n = 0; n < 25; n++)); do
    theirs=(); for ((i = RANDOM % 2; i < 2; i++)); do pick "${POOL[@]}"; theirs+=("$PICK"); done
    cells=(); free=''; shared=''; blocked=0; gone=''
    [ $((RANDOM % 2)) = 0 ] || { pick src/pay.rs tests/a.sh; gone=$PICK; }
    for ((t = 1; t <= 5; t++)); do
      if [ $((RANDOM % 6)) = 0 ]; then cells+=(n/a); blocked=1; continue; fi
      pick "${POOL[@]}"; file=$PICK; cells+=("$file")
      [ "$file" = "$gone" ] || ! shares "$file" "${theirs[@]}" || { blocked=1; shared="$shared${shared:+, }T$t"; }
      [ "$blocked" = 1 ] || free="$free${free:+, }T$t"
    done
    fresh gen; item FEAT-b item/FEAT-b "$(IFS=,; echo "${theirs[*]}")"
    [ -z "$gone" ] || { on claude/mine; put "$gone"; save; }
    mine "${cells[@]}"
    if grep -q '^OVERLAP: ' <<<"$OUT"; then has "SHARES FILES: ${shared:-none}" && has "FREE TO BUILD: ${free:-none}"
    else hasnt 'SHARES FILES' && hasnt 'FREE TO BUILD'; fi && as_before || { echo "case $n: ${theirs[*]} / ${cells[*]}"; return 1; }
  done
}
seed_rng 6203
check "property: a task is free exactly when nothing up to it is shared, and what is found is as before" free_exactly

drop_object() { local h; h=$(g rev-parse "$1") && rm -f "$R/.git/objects/${h:0:2}/${h:2}"; }
broken() {
  fresh broken; item FEAT-b item/FEAT-b src/ui/ src/pay.rs; plan_of FEAT-a tests/a.sh; drop_object "item/FEAT-b:$1"
  run FEAT-a; gives 1 "UNREADABLE: FEAT-b ($2)" && hasnt 'none found'
}
check "a plan that cannot be read is unreadable" broken docs/plan/items/FEAT-b/plan.md plan
check "a failed diff is unreadable changed files" broken src 'changed files'
check "item folders that cannot be listed are unreadable" broken docs 'item folders'
torn_plan() {
  local h f
  fresh torn; item FEAT-b item/FEAT-b src/pay.rs; plan_of FEAT-a tests/a.sh; h=$(g rev-parse item/FEAT-b:docs/plan/items/FEAT-b/plan.md); f="$R/.git/objects/${h:0:2}/${h:2}"
  chmod u+w "$f" && truncate -s -8 "$f" || return 1
  run FEAT-a; gives 1 'UNREADABLE: FEAT-b (plan)'
}
check "a plan cut short in the object store is unreadable" torn_plan
bad_marker() {
  fresh mark; on claude/1; plan_of FEAT-b src/pay.rs; put docs/plan/items/FEAT-b/APPROVED; back; plan_of FEAT-a tests/a.sh
  drop_object claude/1:docs/plan/items/FEAT-b/APPROVED; run FEAT-a; gives 1 'UNREADABLE: FEAT-b (marker)'
}
check "a marker that cannot be read is unreadable" bad_marker
orphan() { fresh orphan; g checkout -q --orphan item/FEAT-b; plan_of FEAT-b src/pay.rs; back; mine tests/a.sh; gives 1 'UNREADABLE: FEAT-b (changed files)'; }
check "with no merge base the changed files are unreadable" orphan
plan_limit() {
  fresh limit; on item/FEAT-b; mkdir -p "$R/docs/plan/items/FEAT-b"; { printf '%s\n' "$HEAD3"; "$@"; } > "$R/docs/plan/items/FEAT-b/plan.md"; back; plan_of FEAT-a tests/a.sh
  run FEAT-a; gives 1 'UNREADABLE: FEAT-b (plan)'
}
too_big() { printf '| T1 | n | src/pay.rs |\n## Notes\n'; rep "padding words"$'\n' 80000; }
check "a plan over 1 MB is unreadable" plan_limit too_big
many_lines() { rep "| T1 | n | d/{$(rep a, 199)a} |"$'\n' 101; }
check "reader output over the line cap is unreadable" plan_limit many_lines
many_bytes() { rep "| T1 | n | $(rep d 900)/{$(rep a, 199)a} |"$'\n' 13; }
check "reader output over the byte cap is unreadable" plan_limit many_bytes
linked() {
  fresh linked; on item/FEAT-b; mkdir -p "$R/docs/plan/items/FEAT-b"; ln -s $'## Slices and tasks\n|Task id|Files|\n|-|-|\n|T1|tests/a.sh|' "$R/docs/plan/items/FEAT-b/plan.md"; back
  plan_of FEAT-a tests/a.sh; mv "$R/docs/plan/items/FEAT-a/plan.md" "$R/real"; ln -s ../../../../real "$R/docs/plan/items/FEAT-a/plan.md"
  run FEAT-a; gives 1 'UNREADABLE: FEAT-a (plan)' 'UNREADABLE: FEAT-b (plan)' 'OVERLAP CHECK: 0 items overlap, 2 other things unreadable'
}
check "a linked plan is refused on a branch and in the working copy" linked

stopped() { run "${@:2}"; [ "$RC" = 2 ] && [ "$OUT" = "OVERLAP CHECK: could not run: $1" ] || { printf 'exit %s: %s\n' "$RC" "$OUT"; return 1; }; }
cannot_run() {
  local id='give one item id of letters, digits, . _ or -, not starting with -'
  fresh stop; stopped 'docs/plan/items is missing or a link' FEAT-a || return 1
  plan_of FEAT-a src/; stopped "$id" && stopped "$id" -x && stopped "$id" 'a/b' && stopped "$id" "$L200" && stopped 'this item has no plan.md' FEAT-z || return 1
  mkdir "$R/sub" && R="$R/sub" stopped 'the project folder is not the top of a git repository' FEAT-a || return 1
  for n in 0123456789012345678901234567890123456789 junk; do echo "$n" > "$R/.git/refs/heads/gone"; stopped 'the branches cannot be listed' FEAT-a || return 1; done; rm "$R/.git/refs/heads/gone"
  mv "$R/docs/plan/items" "$R/real" && ln -s ../../real "$R/docs/plan/items"; stopped 'docs/plan/items is missing or a link' FEAT-a || return 1
  rm "$R/docs/plan/items" && mv "$R/real" "$R/docs/plan/items" || return 1
  g update-ref -d refs/remotes/origin/main; stopped 'origin/main is missing, so fetch first' FEAT-a
}
check "a check that cannot run says why and exits 2" cannot_run
stub_tree() {
  d="$W/stub/.claude"; rm -rf "$W/stub"; mkdir -p "$d/hooks" "$d/skills/plan-approval" "$d/skills/build-slice"
  cp "$OV_DIR/hooks/item-dir.sh" "$d/hooks/" && cp "$OV_DIR/skills/build-slice/plan-slices.sh" "$d/skills/build-slice/" &&
    cp "$OV_DIR"/skills/plan-approval/*.sh "$d/skills/plan-approval/"
}
run_stub() { fresh stubbed; plan_of FEAT-a src/; OV="$d/skills/plan-approval/check-overlap.sh" run FEAT-a; }
stub() { local d; stub_tree && printf '%s\n' "$1" > "$d/skills/build-slice/plan-slices.sh" && run_stub; }
no_reader() { stub ':'; gives 2 'OVERLAP CHECK: could not run: cannot load build-slice/plan-slices.sh'; }
check "a reader that does not load stops the check" no_reader
silent_reader() { stub $'IS_ID_AWK=\'function is_id(s) { return 1 }\'\nplan_files() { cat >/dev/null; }'; gives 1 'UNREADABLE: FEAT-a (plan)'; }
check "a reader that prints nothing is unreadable" silent_reader
odd_reader() { stub $'IS_ID_AWK=\'function is_id(s) { return 1 }\'\nplan_files() { printf \'ODD\\tT1\\tx\\n\'; }'; gives 1 'UNREADABLE: FEAT-a T1 (Files)'; }
check "a reader line of an unknown kind is unreadable" odd_reader
inherited() { plan_files() { echo; }; export -f plan_files; no_reader; local rc=$?; unset -f plan_files; . "$PS_SH"; return $rc; }
check "an inherited function does not stand in for the reader" inherited

PART=skills/plan-approval/overlap-compare.sh
no_compare() { gives 2 'OVERLAP CHECK: could not run: cannot load plan-approval/overlap-compare.sh' && hasnt 'none found'; }
whole_part() { local d; stub_tree && run_stub && gives 0 'OVERLAP CHECK: none found'; }
check "a copy of the script with its parts runs" whole_part
spoilt_part() {
  local d how; for how in 'rm "$f"' ': > "$f"' 'echo "if (" >> "$f"' 'echo "false" >> "$f"' "sed -i '/^SHOW_AWK=/,\$d' \"\$f\"" "sed -i '/^COMPARE_AWK=/,/^  }'\''\$/d' \"\$f\""; do
    stub_tree || return 1; local f="$d/$PART"; eval "$how"; run_stub
    no_compare || { echo "after: $how"; return 1; }
  done
}
check "a missing, empty, broken or incomplete comparison part stops the check" spoilt_part
cut_part() {
  local d n total; stub_tree && run_stub && total=$(wc -l < "$d/$PART") && [ "$total" -gt 100 ] || return 1
  for ((n = 1; n < total; n++)); do
    head -n "$n" "$OV_DIR/$PART" > "$d/$PART"; OV="$d/skills/plan-approval/check-overlap.sh" run FEAT-a
    no_compare || { echo "cut after line $n"; return 1; }
  done
}
check "the comparison part cut after any line stops the check" cut_part
left_over() {
  local d; stub_tree && : > "$d/$PART" || return 1
  COMPARE_AWK='BEGIN { }' SHOW_AWK='BEGIN { print "OVERLAP CHECK: none found" }' run_stub; no_compare
}
check "a comparison left in the environment does not stand in for the part" left_over
part_alone() { local out; out=$(cd "$W" && bash "$OV_DIR/$PART" FEAT-a 2>&1) && [ -z "$out" ] || { echo "$out"; return 1; }; }
check "the comparison part runs nothing by itself" part_alone
short_files() {
  local f n; for f in "$OV_DIR"/skills/plan-approval/*.sh; do n=$(wc -l < "$f"); [ "$n" -le 400 ] || { echo "$f: $n lines"; return 1; }; done
}
check "no plan-approval script is over 400 lines" short_files

long_id() {
  local id; id=$(rep i 201)
  fresh longid; item "$id" "item/$id" src/pay.rs; mine src/pay.rs
  gives 1 'OVERLAP: an item whose id cannot be shown (not approved, last commit 24/12/2026)' && hasnt "$id"
}
check "an item id over 200 characters is never printed" long_id
newest() {
  fresh newest; on claude/one; plan_of FEAT-b src/pay.rs; marker FEAT-b claude/one "$(g hash-object --no-filters -- docs/plan/items/FEAT-b/plan.md)"; back
  g checkout -q -b item/FEAT-b claude/one; put src/new; save; g checkout -q main; mine src/pay.rs
  has 'OVERLAP: FEAT-b (approved, last commit 24/12/2026)' || return 1
  g checkout -q item/FEAT-b; plan_of FEAT-b 'src/pay.rs, x.y'; GIT_COMMITTER_DATE=2026-12-25T12:00:00Z back; mine src/pay.rs
  has 'OVERLAP: FEAT-b (not approved, last commit 25/12/2026)'
}
check "the newest tip of an item gives the date and the label" newest
own_limit() { fresh own; plan_of FEAT-a src/; too_big >> "$R/docs/plan/items/FEAT-a/plan.md"; run FEAT-a; gives 1 'UNREADABLE: FEAT-a (plan)'; }
check "this item's plan over 1 MB is unreadable" own_limit
crowd() {
  local blob tree index="$R/.git/crowd"
  blob=$(echo | g hash-object -w --stdin) && GIT_INDEX_FILE=$index g read-tree "$1" || return 1
  awk -v h="$blob" -v dir="$2" -v n="$3" -v below="${4:-}" 'BEGIN { for (i = 0; i < n; i++) print "100644 " h "\t" dir "f" i below }' | GIT_INDEX_FILE=$index g update-index --index-info
  tree=$(GIT_INDEX_FILE=$index g write-tree) && g update-ref "$1" "$(g commit-tree -p "$1" -m x "$tree")"
}
changed_limit() {
  fresh huge; item FEAT-b item/FEAT-b src/pay.rs; crowd refs/heads/item/FEAT-b big/ 100001
  mine tests/a.sh; gives 1 'UNREADABLE: FEAT-b (changed files)'
}
check "changed names over the cap are unreadable" changed_limit
seed_items() { local i; on seed; for ((i = 1; i <= $1; i++)); do plan_of "F$i" "${2//@/$i}"; done; back; }
seed_refs() { local i; for ((i = 1; i <= $1; i++)); do echo "update ${2:-refs/heads}/item/F$i seed"; done | g update-ref --stdin; }
after() { local n=0; while [[ ! $(g rev-parse "$1") > $2 ]]; do n=$((n+1)); g update-ref "refs/heads/$1" "$(g commit-tree -p "$1^" -m "a$n" "$1^{tree}")"; done; }
deep_and_many() {
  local i start
  fresh deep; plan_of M docs/x; marker M x h; save; g update-ref refs/remotes/origin/main HEAD; seed_items 8 src/ui/; crowd refs/heads/seed "$(rep a/ 999)" 3750
  seed_refs 4; seed_refs 4 refs/remotes/origin; on claude/z; put src/new; back; after claude/z "$(g rev-parse seed)"; g branch -qD seed
  start=$SECONDS; LIMIT=30 mine tests/a.sh; gives 0 || return 1
  for i in 5 6 7 8; do g update-ref "refs/heads/item/F$i" item/F1; done; g branch claude/h main; g symbolic-ref HEAD refs/heads/claude/h
  LIMIT=30 run FEAT-a
  echo "deep paths, twice: $((SECONDS - start))s"
  gives 1 'UNREADABLE: F8 (over the total limit)' 'UNREADABLE: FEAT-a (over the total limit)' 'UNREADABLE: a branch (over the total limit)' 'OVERLAP CHECK: 0 items overlap, 3 other things unreadable' && hasnt 'UNREADABLE: M ' && [ $((SECONDS - start)) -lt 30 ]
}
check "deep paths are walked quickly, one tip is read once and the total has a limit" deep_and_many
deep_mine() { g branch claude/mine main; crowd refs/heads/claude/mine "$@"; g symbolic-ref HEAD refs/heads/claude/mine; }
own_files() {
  local i start
  fresh own; for ((i = 1; i <= 20; i++)); do item "F$i" "item/F$i" "src/f$i"; done
  deep_mine big/ 95000
  start=$SECONDS; mine big/f7; echo "95000 own files, 20 items: $((SECONDS - start))s"
  gives 0 && [ $((SECONDS - start)) -lt 10 ]
}
check "this item's files are loaded once, however many items there are" own_files
shim() { local real; real=$(command -v "$1"); mkdir -p "$W/bin" && printf '#!/bin/sh\n%s\nexec %q "$@"\n' "$2" "$real" > "$W/bin/$1" && chmod +x "$W/bin/$1"; }
safe_git() {
  mkdir -p "$W/tmp"; shim git '[ "$GIT_NO_LAZY_FETCH$GIT_OPTIONAL_LOCKS$GIT_NO_REPLACE_OBJECTS" = 101 ] || exit 9'
  fresh env; plan_of FEAT-a src/; PATH="$W/bin:$PATH" TMPDIR="$W/tmp" run FEAT-a; gives 0 && [ -z "$(ls -A "$W/tmp")" ] || return 1
  TMPDIR="$W/gone" run FEAT-a; gives 2 'OVERLAP CHECK: could not run: cannot make a temporary folder' || return 1
  shim sort 'exit 1'; PATH="$W/bin:$PATH" run FEAT-a; rm "$W/bin/sort"; gives 2 'OVERLAP CHECK: could not run: the comparison failed'
}
check "git runs without fetching, locking or replacing, and the temporary folder goes" safe_git

crash_at() { shim git "case \"\$*\" in $1) kill -ABRT \$\$ ;; esac"; }
stops_on_crash() { crash_at "$1"; PATH="$W/bin:$PATH" stopped "$2" FEAT-a; }
reports_crash() { crash_at "$1"; PATH="$W/bin:$PATH" run FEAT-a; gives 1 "UNREADABLE: $2" && hasnt Aborted; }
crashed() {
  local at bad=0
  on_main crash; item FEAT-c item/FEAT-c src/pay.rs; plan_of FEAT-a src/pay.rs
  for at in '"for-each-ref --sort"*' '"for-each-ref --merged"*' '"for-each-ref --format"*'; do stops_on_crash "$at" 'the branches cannot be listed' || bad=1; done
  stops_on_crash '*docs/plan/archive/' 'origin/main cannot be read' || bad=1
  reports_crash '"ls-tree -z "????????????????????????????????????????' 'origin/main (top folder)' || bad=1
  reports_crash '"cat-file "*' 'FEAT-b (marker)' || bad=1
  reports_crash '"diff-tree "*' 'FEAT-c (changed files)' || bad=1
  rm "$W/bin/git"; return $bad
}
check "a git that crashes adds no shell line and is never a good answer" crashed

stray_word() {
  local first second
  for first in b:c c:b; do
    second=FEAT-${first#*:}; first=FEAT-${first%:*}
    fresh stray; item "$first" "item/$first" foo foo; item "$second" "item/$second" 'foo, zz'
    mine foo zz/new; has "OVERLAP: $first (not approved, last commit 24/12/2026)" && has "UNREADABLE: $second T1 (Files)" && hasnt 'file: zz' && hasnt 'possible: zz' && hasnt "OVERLAP: $second" || return 1
  done
}
check "a word at one item's top does not count for another" stray_word
own_word() { fresh oword; item FEAT-b item/FEAT-b foo; on claude/mine; put foo; save; mine foo; gives 1 '  same file: foo (planned and changed here, planned there by T1)'; }
check "a word at this item's top counts" own_word
plan_docs() {
  fresh pdocs; item FEAT-b item/FEAT-b docs/; item FEAT-c item/FEAT-c src/new docs/plan/x.md
  mine docs/plan/x.md; gives 0 || return 1
  mine docs/; has 'OVERLAP: FEAT-b (not approved, last commit 24/12/2026)' && hasnt 'OVERLAP: FEAT-c'
}
check "docs/plan is left out on either side" plan_docs
folder_link() { mkdir -p "$R/docs/plan/items" && ln -s ../../.. "$R/docs/plan/items/FEAT-b"; }
marker_link() { plan_of FEAT-b docs/x && ln -s x "$R/docs/plan/items/FEAT-b/APPROVED"; }
marker_folder() { plan_of FEAT-b docs/x && put docs/plan/items/FEAT-b/APPROVED/x; }
plan_folder() { put docs/plan/items/FEAT-b/plan.md/x; }
module_at() { put docs/x && g add -A && g update-index --add --cacheinfo "160000,$(g rev-parse main),$1" && mkdir -p "$R/$1"; }
plan_module() { module_at docs/plan/items/FEAT-b/plan.md; }
folder_module() { module_at docs/plan/items/FEAT-b; }
items_link() { mkdir -p "$R/docs/plan" && ln -s ../.. "$R/docs/plan/items"; }
plans_link() { mkdir -p "$R/docs" && ln -s .. "$R/docs/plan"; }
odd() { fresh odd; on "$2"; "$1"; back; mine tests/a.sh; gives 1 "UNREADABLE: $3" && hasnt 'none found'; }
for c in folder_link:item/FEAT-b folder_link:claude/1 folder_module:claude/1; do check "not read is not none found: ${c%:*} on ${c#*:}" odd "${c%:*}" "${c#*:}" 'FEAT-b (item folders)'; done
for c in marker_link:item/FEAT-b marker_link:claude/1 marker_folder:claude/1; do check "not read is not none found: ${c%:*} on ${c#*:}" odd "${c%:*}" "${c#*:}" 'FEAT-b (marker)'; done
for c in plan_folder plan_module; do check "not read is not none found: $c" odd "$c" item/FEAT-b 'FEAT-b (plan)'; done
for c in items_link plans_link; do check "not read is not none found: $c" odd "$c" claude/1 'a branch (item folders)'; done
own_plan_folder() { fresh opf; mkdir -p "$R/docs/plan/items/FEAT-a/plan.md"; run FEAT-a; gives 1 'UNREADABLE: FEAT-a (plan)'; }
check "a folder in place of this item's plan is unreadable" own_plan_folder
own_plan_pipe() { fresh opp; mkdir -p "$R/docs/plan/items/FEAT-a" && mkfifo "$R/docs/plan/items/FEAT-a/plan.md" || return 1; LIMIT=10 run FEAT-a; gives 1 'UNREADABLE: FEAT-a (plan)'; }
check "a pipe in place of this item's plan is not opened" own_plan_pipe
two_markers() { fresh two; on claude/1; marker FEAT-b claude/1 h; marker FEAT-c claude/1 h; archived_plan FEAT-d tests/a.sh; marker FEAT-d claude/1 h archive; }
two_read() { two_markers; back; mine tests/a.sh; gives 1 'UNREADABLE: a branch (two markers)' && hasnt 'OVERLAP:'; }
check "two markers naming one branch are unreadable, and no third one is used" two_read
old_markers() {
  fresh oldm; marker FEAT-b claude/1 h archive; marker FEAT-c claude/1 h archive; marker FEAT-d x h archive; ln -sf x "$R/docs/plan/archive/FEAT-d/APPROVED"; save; g update-ref refs/remotes/origin/main HEAD
  on claude/1; put src/pay.rs; back; mine tests/a.sh; gives 0
}
check "markers of items archived on origin/main do not count" old_markers
spaced_marker() {
  fresh spaced; on claude/1; plan_of FEAT-b src/pay.rs; marker FEAT-b claude/1 " $(g hash-object --no-filters -- docs/plan/items/FEAT-b/plan.md)"$' \t\r'
  sed -i $'3s/.*/ FEAT-b\t\r\r /' "$R/docs/plan/items/FEAT-b/APPROVED"; back; mine src/pay.rs
  has 'OVERLAP: FEAT-b (approved, last commit 24/12/2026)'
}
check "spaces, tabs and CRs in a marker are dropped, as at the close and the gate" spaced_marker

. "$OV_DIR/hooks/item-dir.sh"
same_pick() {
  local branch=$1 want got
  fresh pick; on "$branch"; "${@:2}"; put src/pay.rs; save || return 1
  item_resolve "$R"; want=; [ "$item_state" != item ] || want=$item_id
  g checkout -q main; plan_of PROBE src/pay.rs; run PROBE
  got=$(sed -n 's/^OVERLAP: \([^ ]*\) .*/\1/p' <<<"$OUT")
  [ "$got" = "$want" ] || { printf '%s: item_resolve [%s], script [%s]\n%s\n' "$branch" "$want" "$got" "$OUT"; return 1; }
}
two() { mark FEAT-b "$1"; mark FEAT-c "$1"; }
link_mark() { plan_of FEAT-b src/pay.rs; ln -s $'d\nh\ni\nclaude/x' "$R/docs/plan/items/FEAT-b/APPROVED"; }
link_dir() { plan_of FEAT-r src/pay.rs; put real/APPROVED $'d\nh\ni\n'"$1"; ln -s ../../../real "$R/docs/plan/items/FEAT-b"; }
both() { mark FEAT-b other; mark FEAT-c item/FEAT-b; }
cases=(
  'item/FEAT-b|plan_of FEAT-b src/pay.rs' 'item/FEAT-b|plan_of FEAT-c src/pay.rs' 'item/FEAT-b|both' 'item/-x|mark -x item/-x'
  'claude/x|mark FEAT-b claude/x' 'claude/x|mark FEAT-b claude/x '$'\r' 'claude/x|mark FEAT-b claude/y' 'claude/x|two claude/x'
  'claude/x|mark -x claude/x' 'claude/x|link_mark' 'claude/x|link_dir claude/x' 'item/FEAT-b|link_dir x'
  'caf'$'\xc3\xa9''|mark FEAT-b caf'$'\xc3\xa9')
for c in "${cases[@]}"; do
  read -r -d '' -a args <<<"${c#*|}"
  check "item_resolve and the check pick alike: ${c%|*}, $(printf %q "${c#*|}")" same_pick "${c%|*}" "${args[@]}"
done

moved_module() {
  fresh module; put .gitmodules $'[submodule "v"]\n\tpath = v\n\turl = ./v\n\tignore = all'; module_at v; save; g update-ref refs/remotes/origin/main HEAD
  on item/FEAT-b; plan_of FEAT-b docs/x; g update-index --cacheinfo "160000,$(g rev-parse main),v"; back
  mine v/; gives 1 '  possible: v/ (planned here by T1), v (changed there)'
}
check "a moved submodule counts as changed, whatever .gitmodules says to ignore" moved_module

small_files() ( trap '' XFSZ; ulimit -f "$1" || exit 1; "${@:2}" )
full_as_before() { run FEAT-a; hasnt 'over the total limit' && as_before; }
near_limit() {
  local i long
  long=$(rep t 199)
  fresh near; for ((i = 1; i <= $1; i++)); do item "F$i" "item/F$i" src/pay.rs; crowd "refs/heads/item/F$i" src/ "$2"; done
  plan_of FEAT-a; for i in 1 2 3 4 5; do printf '| %s%s | n | src/ |\n' "$long" "$i"; done >> "$R/docs/plan/items/FEAT-a/plan.md"
  small_files 12000 full_as_before
}
check "task names leave the limit for one item where it was" near_limit 1 15000
check "task names leave the limit for all items where it was" near_limit 9 9400
nested_result() { run FEAT-a; gives 1 'OVERLAP: FEAT-b (not approved, last commit 24/12/2026)' 'UNREADABLE: FEAT-b (over the total limit)' 'FREE TO BUILD: none'; }
nested_limit() {
  local i start cell='' cells=()
  for ((i = 1; i <= 300; i++)); do cell+=" $(rep a/ "$i")"; [ "${#cell}" -lt 6000 ] || { cells+=("$cell"); cell=''; }; done
  fresh nested; on item/FEAT-b; plan_of FEAT-b "${cells[@]}" ${cell:+"$cell"}; back; deep_mine "$(rep a/ 999)" 3750; plan_of FEAT-a src/pay.rs
  start=$SECONDS; LIMIT=60 small_files 40000 nested_result || return 1
  echo "nested folders: $((SECONDS - start))s"; [ $((SECONDS - start)) -lt 30 ]
}
check "the pairs one item can write are limited, and the item is then unreadable" nested_limit
total_result() { run FEAT-a && gives 1 && grep -qE '^UNREADABLE: F[0-9]+ \(over the total limit\)$' <<<"$OUT" || { echo "$OUT"; return 1; }; }
pair_total() {
  fresh total; seed_items 12 a/; seed_refs 12; g branch -qD seed; deep_mine "$(rep a/ 999)" 600; plan_of FEAT-a src/pay.rs
  small_files 40000 total_result
}
check "the pairs all items can write are limited" pair_total
main_first_result() {
  local i; run FEAT-a
  for i in 1 2 3; do has "OVERLAP: M$i (not approved, last commit 24/12/2026)" && hasnt "UNREADABLE: M$i " || return 1; done
  grep -qE '^UNREADABLE: F[0-9]+ \(over the total limit\)$' <<<"$OUT"
}
main_first() {
  local i
  fresh mfirst; for i in 1 2 3; do plan_of "M$i" a/; marker "M$i" x h; done; save; g update-ref refs/remotes/origin/main HEAD
  seed_items 12 a/; seed_refs 12; g branch -qD seed; deep_mine "$(rep a/ 999)" 600; mkdir -p "$R/docs/plan/items"; plan_of FEAT-a src/pay.rs
  small_files 40000 main_first_result
}
check "the items on origin/main are compared before the total limit is used" main_first
node_limit() { fresh nodes; deep_mine '' 250 "/$(rep a/ 999)x"; mine src/pay.rs; gives 1 'UNREADABLE: FEAT-a (over the total limit)'; }
check "the tree of this item's paths has a size limit" node_limit

second_claim() {
  fresh claim; item FEAT-b item/FEAT-b 'all of it'; on claude/x; marker FEAT-b claude/x h; plan_of FEAT-b zz/none.rs; back
  mine tests/a.sh; gives 1 'UNREADABLE: FEAT-b T1 (Files)'
}
check "another plan claiming the same id does not make a prose cell readable" second_claim
own_claim() { fresh ownclaim; on claude/x; marker FEAT-a claude/x h; put all; back; mine 'all of it'; gives 1 'UNREADABLE: FEAT-a T1 (Files)'; }
check "another branch's top-level file does not make this item's prose cell readable" own_claim

many_markers() {
  fresh marks; g branch claude/m main; crowd refs/heads/claude/m docs/plan/items/ 201 /APPROVED
  mine tests/a.sh; gives 1 'UNREADABLE: a branch (too many markers)'
}
check "a tip with over 200 markers is unreadable" many_markers
once_per_tip() {
  local i lists copies
  fresh once; on claude/1; plan_of FEAT-b src/pay.rs; marker FEAT-b claude/1 h; back; for i in 2 3 4 5; do g branch "claude/$i" claude/1; done
  : > "$W/calls"; shim git "printf '%s\n' \"\$*\" >> '$W/calls'"; plan_of FEAT-a src/pay.rs; PATH="$W/bin:$PATH" run FEAT-a
  lists=$(grep -c "^ls-tree -r -z -l $(g rev-parse claude/1) " "$W/calls"); copies=$(grep -c "^cat-file blob $(g rev-parse claude/1:docs/plan/items/FEAT-b/APPROVED)" "$W/calls")
  rm "$W/bin/git"; gives 1 '  same file: src/pay.rs (planned here by T1, planned there by T1)' || return 1
  [ "$lists $copies" = '1 1' ] || { echo "$lists listings, $copies marker reads"; return 1; }
}
check "many refs at one tip are listed and their marker read once" once_per_tip
odd_marker() {
  fresh imark; on item/FEAT-b; plan_of FEAT-b src/pay.rs; marker FEAT-b item/FEAT-b "$1"; back; plan_of FEAT-a tests/a.sh
  "${@:2}"; run FEAT-a; gives 1 'UNREADABLE: FEAT-b (marker)'
}
check "an oversized marker on an item branch is unreadable" odd_marker "$(rep x 100000)" true
check "a marker that cannot be read on an item branch is unreadable" odd_marker h drop_object item/FEAT-b:docs/plan/items/FEAT-b/APPROVED

full_result() { run FEAT-a; gives 2 'OVERLAP CHECK: could not run: cannot write the temporary folder' && hasnt 'none found'; }
full_disk() { fresh full; item FEAT-b item/FEAT-b src/pay.rs; crowd refs/heads/item/FEAT-b big/ 250; plan_of FEAT-a tests/a.sh; small_files 4 full_result; }
check "a record that cannot be written stops the check" full_disk

exact_first() {
  local i
  fresh exact; on item/FEAT-b; plan_of FEAT-b docs/x; for ((i = 100; i < 230; i++)); do put "src/f$i"; done; put zz.rs; back
  mine src/ zz.rs; gives 1 '  same file: zz.rs (planned here by T2, changed there)' '  and 31 more'
}
check "an exact match is shown before the possible ones" exact_first
detached_grep() {
  fresh detached; item FEAT-b item/FEAT-b src/pay.rs; on claude/mine; put src/pay.rs; save; g checkout -q --detach
  shim grep 'for a; do [ -n "$a" ] || exit 0; done'; plan_of FEAT-a src/ui/; PATH="$W/bin:$PATH" run FEAT-a; rm "$W/bin/grep"
  gives 1 '  same file: src/pay.rs (changed here, planned there by T1)'
}
check "a detached HEAD counts where grep takes an empty pattern as any line" detached_grep
no_date() {
  local c
  fresh nodate; c=$(printf 'tree %s\nauthor t <t@t> 1 +0000\ncommitter t <t@t>\n\nx\n' "$(g rev-parse 'main^{tree}')" | g hash-object -t commit -w --literally --stdin) || return 1
  g update-ref refs/heads/claude/nodate "$c" || return 1
  mine tests/a.sh; gives 1 'UNREADABLE: a branch (commit date)'
}
check "a branch with no commit date is unreadable" no_date

crowded_top() { fresh top; item FEAT-b item/FEAT-b src/pay.rs; crowd refs/heads/item/FEAT-b '' 20001; mine tests/a.sh; gives 1 'UNREADABLE: FEAT-b (top folder)'; }
check "a top folder that cannot be listed is unreadable" crowded_top
items_first() {
  fresh first; on claude/1; plan_of FEAT-b src/pay.rs; marker FEAT-b claude/1 h; archived_plan FEAT-b tests/a.sh; marker FEAT-c claude/1 h archive; back
  mine src/pay.rs tests/a.sh; gives 1 '  same file: src/pay.rs (planned here by T1, planned there by T1)' 'OVERLAP CHECK: 1 item overlaps' && hasnt 'file: tests/a.sh'
}
check "items/ is read before archive/" items_first
own_archived() {
  fresh ownarch; archived_plan FEAT-a src/ui/; save
  g update-ref refs/remotes/origin/main HEAD; item FEAT-b item/FEAT-b 'src/pay.rs, src/ui/'; on item/FEAT-a; put src/pay.rs; back
  mkdir -p "$R/docs/plan/items"; run FEAT-a; gives 1 '  same file: src/pay.rs (changed here, planned there by T1)' '  possible: src/ui/ (planned here by T1), src/ui/ (planned there by T1)'
}
check "this item's archived plan and branches still count once it is archived on origin/main" own_archived
long_listing() {
  fresh listing; g branch claude/l main; crowd refs/heads/claude/l docs/plan/items/ 10001 /plan.md
  mine tests/a.sh; gives 1 'UNREADABLE: a branch (item folders)'
}
check "an item folder listing over the line cap is unreadable" long_listing
equal_dates() {
  fresh equal; on claude/one; plan_of FEAT-b src/pay.rs; marker FEAT-b claude/one "$(g hash-object --no-filters -- docs/plan/items/FEAT-b/plan.md)"; back
  on item/FEAT-b; plan_of FEAT-b 'src/pay.rs, x.y'; back; after item/FEAT-b "$(g rev-parse claude/one)"
  mine src/pay.rs; has 'OVERLAP: FEAT-b (not approved, last commit 24/12/2026)'
}
check "of two tips with equal dates, one not approved gives the label" equal_dates

many_on_main() {
  fresh mainmany; crowd refs/remotes/origin/main docs/plan/items/ 201 /APPROVED; mkdir -p "$R/docs/plan/items"
  mine tests/a.sh; gives 1 'UNREADABLE: origin/main (too many markers)'
}
check "over 200 open items on origin/main is unreadable" many_on_main
odd_on_main() { fresh mainodd; on item/FEAT-b; folder_link; back; landed; mkdir -p "$R/docs/plan/items"; mine tests/a.sh; gives 1 'UNREADABLE: FEAT-b (item folders)'; }
check "a linked item folder on origin/main is unreadable" odd_on_main

head_name() {
  fresh headname; item FEAT-b item/FEAT-b 'src/a, foo'; put foo; save; mine foo
  gives 1 '  same file: foo (planned here by T1, planned there by T1)'
}
check "a top-level name that only HEAD has still matches" head_name
signed_main() {
  local c; on_main signed; g branch -qD item/FEAT-b
  c=$(g cat-file commit refs/remotes/origin/main | awk '!body && !length { print "gpgsig -----BEGIN PGP SIGNATURE-----\n \n x\n -----END PGP SIGNATURE-----"; body = 1 } 1' | g hash-object -t commit -w --stdin) && g update-ref refs/remotes/origin/main "$c" || return 1
  printf '#!/bin/sh\necho "gpg: stand-in" >&2\n' > "$W/gpg" && chmod +x "$W/gpg" && g config gpg.program "$W/gpg" && g config log.showSignature true && listed
}
check "showing signatures does not put gpg text into the date of origin/main" signed_main
dot_ids() {
  local b n items='' tree
  fresh dots; b=$(printf 'd\nh\ni\nclaude/dots\n' | g hash-object -w --stdin)
  for n in . ..; do tree=$(printf '100644 blob %s\tAPPROVED\n' "$b" | g mktree) && items+="040000 tree $tree"$'\t'"$n"$'\n' || return 1; done
  tree=$(printf %s "$items" | g mktree)
  for n in items plan; do tree=$(printf '040000 tree %s\t%s\n' "$tree" "$n" | g mktree) || return 1; done
  tree=$({ g ls-tree main; printf '040000 tree %s\tdocs\n' "$tree"; } | g mktree)
  g update-ref refs/heads/claude/dots "$(g commit-tree -p main -m x "$tree")"
  mine tests/a.sh; gives 1 'UNREADABLE: . (marker)' 'UNREADABLE: .. (marker)'
}
check "an item folder named . or .. is never used in a path" dot_ids
main_listing() {
  fresh mainlist; crowd refs/remotes/origin/main docs/plan/items/ 10001 /plan.md; mkdir -p "$R/docs/plan/items"
  mine tests/a.sh; gives 1 'UNREADABLE: origin/main (item folders)'
}
check "items on origin/main that cannot be listed are unreadable" main_listing

many_branches() {
  local start
  fresh many; seed_items 200 src/f@; seed_refs 200; g branch -qD seed
  plan_of FEAT-a src/f7; start=$SECONDS; run FEAT-a; echo "200 branches: $((SECONDS - start))s"
  gives 1 'OVERLAP: F7 (not approved, last commit 24/12/2026)' 'OVERLAP CHECK: 1 item overlaps'
}
check "200 item branches are all read" many_branches

record_lines() {
  local pa="$OV_DIR/skills/plan-approval/SKILL.md" d=docs/plan/items/FEAT-a a=docs/plan/archive/FEAT-a form nr head go wait norun rows out hook
  form=$(skill_cmd "$pa" 'overlap <other id> go ahead') && nr=$(skill_cmd "$pa" 'overlap check not run') && head=$(skill_cmd "$pa" '| Task | Status |') || { echo "no record form in the skill"; return 1; }
  go=${form//'<other id>'/FEAT-b}; go=${go//'<dd/mm/yyyy>'/26/12/2026}; go=${go//"<owner's words>"/both are small, go on}; wait=${go/ go ahead,/ wait,}
  norun=${nr//'<dd/mm/yyyy>'/26/12/2026}; norun=${norun//"<owner's words>"/go on}; norun+=$'\n'${norun/ go ahead,/ stop,}
  for rows in "| T1 | done | 1 | base: $(printf 'a%.0s' {1..40}), code: PASS, sec: PASS |" ''; do
    fresh records; g checkout -q -b item/FEAT-a; plan_of FEAT-a src/pay.rs
    { printf '%s\n|---|---|---|---|\n' "$head"; [ -z "$rows" ] || echo "$rows"; printf '\n%s\n%s\n%s\n' "$go" "$wait" "$norun"; [ -n "$rows" ] || echo 'T1 removed by owner: "not needed"'; } > "$R/$d/progress.md"
    printf '| id | task | finding | reviewer | status |\n|----|------|---------|----------|--------|\n' > "$R/$d/deferred.md"
    for hook in progress-check review-check; do
      out=$(printf '{}' | CLAUDE_PROJECT_DIR="$R" bash "$OV_DIR/hooks/$hook.sh") && [ -z "$out" ] || { echo "$hook: $out"; return 1; }
    done
    out=$(cd "$R" && bash "$OV_DIR/skills/build-slice/check-deferred.sh" "$d/deferred.md" "$d/progress.md") && [ "$out" = 'DEFERRED: ok' ] || { echo "check-deferred: $out"; return 1; }
    mkdir -p "$R/docs/plan/archive" && mv "$R/$d" "$R/$a" && put docs/plan/intent.md && put docs/plan/architecture.md && put docs/plan/security.md || return 1
    put "$a/APPROVED" $'01/01/2026\n'"$(g hash-object --no-filters -- "$a/plan.md")"$'\nFEAT-a'
    put docs/plan/APPROVED $'01/01/2026\n'"$(g hash-object --no-filters -- docs/plan/{intent,architecture,security}.md | g hash-object --stdin)"
    out=$(CLAUDE_PROJECT_DIR="$R" bash "$OV_DIR/skills/close-feature/close-check.sh" FEAT-a) && grep -qx 'CLOSE CHECK: ok' <<<"$out" || { echo "close-check: $out"; return 1; }
    echo "$wait | x" >> "$R/$a/progress.md"
    ! CLAUDE_PROJECT_DIR="$R" bash "$OV_DIR/skills/close-feature/close-check.sh" FEAT-a >/dev/null || { echo "close-check does not read the lines below the table"; return 1; }
  done
}
check "the record checks accept go ahead and wait lines, with and without task rows" record_lines

echo "passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
