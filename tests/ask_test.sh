#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ASK="$ROOT/capabilities/_lib/ask.sh"
PTY="$ROOT/tests/pty_run.py"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
. "$ASK" || exit 1
mkdir "$W/d" "$W/-d" "$W/a b"; cd "$W" || exit 1

says() { local in="$1"; shift; "$@" >"$W/out" 2>&1 < <(printf '%s' "$in"); }
answers() { local want="$1"; shift; says "$@" && [ "$ASK_ANSWER" = "$want" ]; }
refuses() { says "$@"; [ "$?" = 1 ] && [ -z "$ASK_ANSWER" ]; }
shows() { grep -qF -- "$1" "$W/out"; }
lacks() { ! grep -qF -- "$1" "$W/out"; }

check "confirm takes y" says $'y\n' ask_confirm "Go?"
check "  ...showing that no is the default" shows "Go? [y/N] "
check "confirm takes YES" says $'YES\n' ask_confirm "Go?"
check "confirm: an empty line is no" test "$(says $'\n' ask_confirm "Go?"; echo $?)" = 1
check "a pick keeps menu order and drops repeats" answers "1 3" $'3 1 3\n' ask_pick 3 "Which? "
check "a pick off the menu asks again" answers "2" $'4\n2\n' ask_pick 3 "Which? "
check "  ...saying what is allowed" shows "from 1 to 3"
check "q quits a pick without asking again" refuses $'q\n1\n' ask_pick 3 "Which? "
check "a huge number is off the menu" refuses $'18446744073709551617\n' ask_pick 3 "Which? "
check "an amount is taken" answers 12.50 $'12.50\n' ask_value usd "Cap"
check "a bad amount asks again" answers 3 $'-1\n3\n' ask_value usd "Cap"
check "an empty line takes the default, which is shown" answers 5 $'\n' ask_value usd "Cap" 5
check "  ...in brackets" shows "Cap [5]: "
check "a default that does not suit the type is neither shown nor used" refuses $'\n' ask_value usd "Cap" abc
check "  ...and is absent from the prompt" lacks abc
check "y is stored as yes" answers yes $'y\n' ask_value yesno "Start now"
check "No is stored as no" answers no $'No\n' ask_value yesno "Start now"
check "a folder with a space is taken" answers "a b" $'a b\n' ask_value dir "Source"
check "a folder that does not exist is refused" refuses $'nope\n' ask_value dir "Source"
check "a typed folder starting with a dash is refused" refuses $'-d\n' ask_value dir "Source"
check "a default folder starting with a dash is refused" refuses $'\n' ask_value dir "Source" -d
check "an unknown type is refused" refuses $'x\n' ask_value int "N"
check "a secret is taken" answers sk-abc $'sk-abc\n' ask_value secret "Key"
check "  ...and not printed" lacks sk-abc
check "a secret has no default" refuses $'\n' ask_value secret "Key" sk-old
check "  ...nor is it shown" lacks sk-old

pick() { local a=("$@"); PICK="${a[RANDOM % ${#a[@]}]}"; }
ALPHABET=(0 1 2 9 . - y e s n o Y / d a ' ' $'\t' $'\e' '*' '$')
gen_text() { local n=$((RANDOM % 6)) i; TEXT=""; for ((i = 0; i < n; i++)); do pick "${ALPHABET[@]}"; TEXT="$TEXT$PICK"; done; }
meets() {
  case "$1" in
    usd) case "$2" in ""|*[!0-9.]*|.*|*.|*.*.*) return 1 ;; esac ;;
    yesno) [ "$2" = yes ] || [ "$2" = no ] ;;
    dir) [ -d "$2" ] && [ "${2:0:1}" != - ] ;;
    secret) [ -n "$2" ] && [ "$2" = "$(printf '%s' "$2" | tr -d '[:cntrl:]')" ] ;;
  esac
}

seed_rng 20261222
CASES=200
held=0; taken=0
for ((c = 0; c < CASES; c++)); do
  n=$((RANDOM % 12 + 1)); line=""; valid=1; count=$((RANDOM % 5))
  for ((i = 0; i < count; i++)); do
    if [ $((RANDOM % 4)) = 0 ]; then pick 0 $((n + 1)) 01 -1 x 1.5 '*' 1, 99999999999999999999; else PICK=$((RANDOM % n + 1)); fi
    line="$line $PICK"
  done
  want=""; rest=" $line "
  for ((i = 1; i <= n; i++)); do case "$rest" in *" $i "*) want="$want${want:+ }$i" ;; esac; done
  set -f; for t in $line; do case " $want " in *" $t "*) ;; *) valid=0 ;; esac; done; set +f
  [ -n "$want" ] || valid=0
  if says "$line"$'\n' ask_pick "$n" "? "; then
    taken=$((taken+1)); [ "$valid" = 1 ] && [ "$ASK_ANSWER" = "$want" ] && held=$((held+1)) || echo "  accepted [$line] of $n as [$ASK_ANSWER]"
  else
    [ "$valid" = 0 ] && held=$((held+1)) || echo "  refused [$line] of $n"
  fi
done
check "property: a pick is accepted only if every number is on the menu ($held of $CASES, $taken accepted)" test "$held" = "$CASES" -a "$taken" -gt 20

held=0; taken=0
for ((c = 0; c < CASES; c++)); do
  pick usd dir yesno secret; type="$PICK"; gen_text
  [ $((RANDOM % 2)) = 0 ] || pick 0 12.50 7 . d -d "a b" yes no y N sk-1 "$TEXT"
  [ $((RANDOM % 2)) = 0 ] || TEXT="$PICK"
  def=""; [ $((RANDOM % 3)) != 0 ] || def="$TEXT"
  typed="$TEXT"; [ -z "$def" ] || typed=""
  if says "$typed"$'\n' ask_value "$type" "Q" "$def"; then
    taken=$((taken+1)); meets "$type" "$ASK_ANSWER" && held=$((held+1)) || echo "  $type accepted [$ASK_ANSWER]"
  else
    [ -z "$ASK_ANSWER" ] && held=$((held+1)) || echo "  $type refused but kept [$ASK_ANSWER]"
  fi
done
check "property: a typed value or default is refused or meets its type ($held of $CASES, $taken accepted)" test "$held" = "$CASES" -a "$taken" -gt 20

held=0
for ((c = 0; c < CASES; c++)); do
  secret="sk-$RANDOM$RANDOM$RANDOM"
  pick "" $'\n' "$secret"$'\t'x$'\n'; before="$PICK"
  pick $'\n' ""; end="$PICK"
  says "$before$secret$end" ask_value secret "Key"
  lacks "$secret" && held=$((held+1)) || echo "  printed on [$before]"
done
check "property: a secret never appears in output ($held of $CASES)" test "$held" = "$CASES"

held=0
for ((c = 0; c < CASES; c++)); do
  gen_text; pick y yes 1 /tmp 5 q "$TEXT"; partial="$PICK"
  if refuses "$partial" ask_confirm "Go?" && refuses "$partial" ask_pick 3 "? " && refuses "$partial" ask_value usd Q 5 &&
     refuses "$partial" ask_value yesno Q yes && refuses "$partial" ask_value dir Q d && refuses "$partial" ask_value secret Q; then held=$((held+1))
  else echo "  not a no: [$partial]"; fi
done
check "property: end of input always means no ($held of $CASES)" test "$held" = "$CASES"

on_tty() { python3 "$PTY" "$@" >"$W/out" 2>&1; }
ECHO_STATE='stty -a | tr " " "\n" | grep -x -- "-\?echo"'
READ_KEY='. "$1"; ask_secret "Key: " && echo "length=${#ASK_ANSWER}"'
check "at a terminal a secret is read" on_tty "Key: " $'sk-typed-123\n' -- bash -c "$READ_KEY; $ECHO_STATE" _ "$ASK"
check "  ...whole" shows "length=12"
check "  ...without being echoed" lacks sk-typed
check "  ...and echo is back on" grep -qx $'echo\r' "$W/out"
check "after Ctrl-C the shell is still there" on_tty "Key: " $'sk-half\x03' -- bash -c "trap : INT; bash -c '$READ_KEY' _ \"\$1\"; echo \"status=\$?\"; $ECHO_STATE" _ "$ASK"
check "  ...the reader died of the interrupt" shows "status=130"
check "  ...and echo is back on" grep -qx $'echo\r' "$W/out"
check "  ...with nothing echoed" lacks sk-half
check "a caller's trap survives a hidden read" on_tty "Key: " $'k\n' -- bash -c 'trap "echo mine" TERM; '"$READ_KEY"'; trap -p TERM INT' _ "$ASK"
check "  ...as it was" shows "trap -- 'echo mine' SIGTERM"
check "  ...and no other is left behind" lacks SIGINT

CAUGHT='. "$1"; trap "echo caught" '
TRAPPED='; ask_secret "Key: "; echo "rc=$? length=${#ASK_ANSWER}"; '
for sig in INT TERM HUP; do
  if [ "$sig" = INT ]; then hit=$'\x03'; else hit=""; fi
  send="$CAUGHT$sig$TRAPPED$ECHO_STATE"
  [ -n "$hit" ] || send="(sleep 0.3; kill -$sig \$\$) & $send"
  check "a caller that catches $sig and carries on: the read is over" on_tty "Key: " "sk-half$hit" caught $'rest-of-key\n' -- bash -c "$send" _ "$ASK"
  check "  ...refused, with nothing kept" shows "rc=1 length=0"
  check "  ...the trap ran once" test "$(grep -c caught "$W/out")" = 1
  check "  ...and echo is back on" grep -qx $'echo\r' "$W/out"
done

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
