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

rep() { awk -v s="$1" -v n="$2" 'BEGIN { for (i = 0; i < n; i++) printf "%s", s }'; }
in_time() { timeout 20 bash -c '. "$1"; plan_files' _ "$PS_SH" < "$W/any"; }
big_is_quick() {
  local unit
  for unit in ' ' ')' '{' '{a,' '{a}' '`' './' 'a ' '\|' '|'; do
    { printf '%s\n' "$HEAD3"
      printf '| T1 | n | '; rep "$unit" $((450000 / ${#unit})); printf ' |\n'
      rep "$unit" $((450000 / ${#unit}))
    } > "$W/any"
    in_time | grep -q '^BAD' || { echo "one long row of '$unit'"; return 1; }
    { printf '%s\n' "$HEAD3"; rep "| T1 | n | $(rep "$unit" $((7900 / ${#unit})))x |"$'\n' 120; } > "$W/any"
    in_time | grep -q . || { echo "many rows of '$unit'"; return 1; }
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

echo "passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
