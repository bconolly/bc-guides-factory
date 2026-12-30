#!/usr/bin/env bash
# Tests for the CI helper scripts in template/.github/scripts. Run: bash tests/ci_test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
S="$ROOT/template/.github/scripts/check-commit-size.sh"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1

R=$(mktemp -d); Y="$R.y"; mkdir -p "$Y"; trap 'rm -rf "$R" "$Y"' EXIT
cd "$R" && git init -q && git config user.email t@example.com && git config user.name t && git config commit.gpgsign false
echo base > base.txt && git add -A && git commit -qm base
BASE=$(git rev-parse HEAD)
printf 'alpha\nbeta\n' > "$Y/abs.txt"; : > "$Y/abs.empty"
check "absent: true when the search runs and finds nothing" absent -F gamma "$Y/abs.txt"
check "absent: false when the text is there" eval '! absent -F beta "$Y/abs.txt"'
check "absent: false for a missing file" eval '! absent -F gamma "$Y/abs.none" 2>/dev/null'
check "absent: false for an unreadable file (a directory)" eval '! absent -F gamma "$Y" 2>/dev/null'
check "absent: false for a pattern grep cannot compile" eval '! absent -E "[" "$Y/abs.txt" 2>/dev/null'
check "absent: false when one of two files is missing" eval '! absent -F gamma "$Y/abs.txt" "$Y/abs.none" 2>/dev/null'
check "absent: an empty file holds no match, so it needs a positive check beside it" absent -F gamma "$Y/abs.empty"
check "absent: false with no file and nothing on standard input" eval '! absent -F gamma </dev/null'
check "absent: false with only -e patterns, no file and nothing on standard input" eval '! absent -F -e gamma -e delta </dev/null'
check "absent: false for an empty text" eval '! absent -F gamma <<<""'
check "absent: false for an option that would hide whether a file is named" eval '! absent -m 1 -F gamma </dev/null'
check "absent: true for a text without the pattern" absent -F -e gamma <<<beta
check "absent: false for a text that holds it" eval '! absent -F beta <<<beta'
check "absent: a file after -- is read, though the pattern starts with a dash" absent -F -- -gamma "$Y/abs.txt" </dev/null
check "absent: false for a text whose last lines are empty, searched for an empty line" eval '! printf "x\n\n" | absent "^\$"'
check "absent: false for a text holding a NUL byte" eval '! printf "x\0y\n" | absent -aP "\x00"'
check "absent: false for a NUL byte after half a character" eval '! printf "a\303\0b\n" | LC_ALL=C.UTF-8 absent -F zz'
mkdir "$Y/bare"
for v in '--regexp a --regexp b' '--max-count 1 zz' "--file $Y/abs.txt --regexp yy" '--regexp=gamma' 'zz -' '-r zz' '-R zz' '-egamma'; do
  check "absent: false for $v" eval '! (cd "$Y/bare" && absent $v <<<beta) 2>/dev/null && ! (cd "$Y/bare" && absent $v </dev/null) 2>/dev/null'
done
prop_absent() {
  local c n i kind pat f want got hits=0 misses=0
  seed_rng 20261224
  for c in $(seq 90); do
    f="$Y/abs.gen"; : > "$f"; n=$((RANDOM % 4)); want=0
    gen_text; pat=$TEXT
    for ((i = 0; i < n; i++)); do gen_text; [ $((RANDOM % 4)) -ne 0 ] || TEXT="$TEXT$pat"; printf '%s\n' "$TEXT" >> "$f"; [[ $TEXT != *"$pat"* ]] || want=1; done
    kind=$((RANDOM % 6)); case $kind in 0) f="$Y/abs.none"; want=1 ;; 1) f="$Y"; want=1 ;; esac
    got=0; absent -F -e "$pat" "$f" 2>/dev/null || got=1
    [ "$got" = "$want" ] || { echo "case=$c kind=$kind pattern=$pat want=$want got=$got"; return 1; }
    if [ "$got" = 0 ]; then hits=$((hits+1)); else misses=$((misses+1)); fi
  done
  [ "$hits" -gt 0 ] && [ "$misses" -gt 0 ]
}
check "property: over 90 generated files, patterns and missing or unreadable paths, absent is true only when the search runs and finds nothing" prop_absent
H=$(printf 'a%.0s' {1..40})
printf 'steps:\n  - uses: a/b@%s\n    uses: c/d@%s\n' "$H" "$H" > "$Y/pin.yml"
check "actions_pinned: true when every uses: line ends in a 40-character commit" actions_pinned "$Y/pin.yml"
for v in "a missing file=$Y/pin.none" "an unreadable file (a directory)=$Y" "a file with no uses: line=$Y/abs.txt" "an empty file=$Y/abs.empty"; do
  f=${v#*=}
  check "actions_pinned: false for ${v%%=*}" eval '! actions_pinned "$f" 2>/dev/null'
done
for v in "a tag=a/b@v4" "39 characters=a/b@${H:1}" "41 characters=a/b@a$H" "no @ at all=./local" "a comment, by default=a/b@$H "$'\043'" v4"; do
  printf '  - uses: a/b@%s\n  - uses: %s\n' "$H" "${v#*=}" > "$Y/pin.bad"
  check "actions_pinned: false for ${v%%=*}" eval '! actions_pinned "$Y/pin.bad"'
done
printf '  - { "uses": a/b@v4 }\n  - uses: a/b@%s\n' "$H" > "$Y/pin.bad"
check "actions_pinned: false for an unpinned quoted key in flow form" eval '! actions_pinned "$Y/pin.bad"'
printf '  - uses: a/b@%s \043 v4\n' "$H" > "$Y/pin.note"
check "actions_pinned: a caller may allow text after the commit" actions_pinned "$Y/pin.note" comment
for v in 'a commit only in a comment=  - uses: a/b@v4 \043 @@H@' 'a ? key=  ? uses\n  : a/b@main' 'an escaped key=  - "\\x75ses": a/b@main' \
  'a key folded by a backslash=  - { "us\\\n  es": a/b@main }' 'an escaped name used by alias=  x: &k "\\u0075ses"\n  - *k : a/b@main' \
  'a binary tag as the key=  - !!binary dXNlcw==: a/b@main' 'a flow mapping=  - {uses: a/b@main}' 'a ? key in a flow mapping=  - {? x: y}' \
  'a lone CR=    run: x\r  - "u": a/b@main' 'a NUL byte=    run: x\000' 'a line separator inside a comment=  - uses: a/b@@H@ \043\xe2\x80\xa8 - x: y' \
  'a value that goes on to the next line=  - uses: a/b@@H@\n      -more' 'a value that goes on after a blank line=  - uses: a/b@@H@\n\n     more' \
  'a space before the colon=  - uses : a/b@@H@' 'a tab for the space=  - uses:\ta/b@@H@' 'the word in another line=    run: echo uses' 'a capital letter in the key=  - Uses: a/b@main' 'an escape in a quoted key=  - "a\\tb": c' 'a local folder as owner=  - uses: ./x@@H@' 'a parent folder as owner=  - uses: ../x@@H@' \
  'a parent folder as repository=  - uses: a/..@@H@' 'a dot in the path=  - uses: a/b/./c@@H@' 'an empty path part=  - uses: a//b@@H@' 'an encoded tag=    x: !!b%69nary dXNlcw==' 'a named tag=    x: !y z' \
  'a TAG directive=%TAG !y! tag:yaml.org,2002:' 'a YAML directive=%YAML 1.1' 'a document marker=--- x' 'a list left open=    x: [a,' 'a mapping left open=    env: {A: b,\n  c: d}' \
  'a nested flow=    x: {a: [b]}' 'a quoted value left open=    name: "x\n y"' 'a list left open after an anchor=    x: &k [a,\n b]' 'an open list at the start of a line=    x:\n      [a,\n b]' 'a bracket closed only in a comment=    x: [a, \043]' 'a byte order mark=\xef\xbb\xbf{a: b,'; do
  line=${v#*=}
  printf '  - uses: a/b@%s\n%b\n' "$H" "${line//@H@/$H}" > "$Y/pin.bad"
  check "actions_pinned: false for ${v%%=*}" eval '! actions_pinned "$Y/pin.bad" comment 2>/dev/null'
done
printf '  - uses: a/b@%s\n\n        \043 a note\n    with:\n      x: y\n  - uses: a/b/c.yml@%s \043 v4\n' "$H" "$H" > "$Y/pin.note"
check "actions_pinned: true with sibling keys, blank lines and a path after the repository" actions_pinned "$Y/pin.note" comment
pick_comment() {
  local i n=$((RANDOM % 5 + 1)) out=' #'
  for ((i = 0; i < n; i++)); do pick ' "' " '" ': ' ' [' ' {' ' !t' ', ' '? ' ']' ' image: node' ' ${{ x }}:' ' - ' ' x'; out+=$PICK; done
  PICK=$out
}
prop_pinned() {
  local c i n at kind mode want got bad yes=0 no=0 f line rows col ind
  local spoil=("@I@uses: a/b@v4" "@I@uses: a/b@${H:1}" "@I@uses: a/b@a$H" "@I@uses: a/b@v4 \\043 $H" "@I@uses: a/b@$H  " "@I@uses: a/b@$H x" "@I@uses: ./local" "@I@uses: ./x@$H" "@I@uses: ../x@$H" "@I@uses: a/../b@$H" "@I@uses: a/.@$H" "@I@x: [a," "@I@x: \"y" "@I@x: !y z"
    "@I@? uses\\n: a/b@main" "@I@\"uses\": a/b@main" "@I@\"\\\\x75ses\": a/b@main" "@I@'uses': a/b@$H" "@I@{uses: a/b@main}" "@I@- {uses: a/b@$H}" "@I@Uses : &k uses")
  seed_rng 20261225
  for c in $(seq 120); do
    f="$Y/pin.gen"; rows=('jobs:'); n=$((RANDOM % 4)); want=1; [ "$n" -gt 0 ] || want=0
    pick '' comment; mode=$PICK
    pick '  - ' '      - ' '        '; ind=$PICK
    for ((i = 0; i < n; i++)); do
      line="${ind}uses: a/b@$H"; pick '' '' note '  \043 uses: x@main'; [ "$PICK" != note ] || pick_comment
      [ -z "$PICK" ] || [ -n "$mode" ] || want=0
      rows+=("$line$PICK")
      pick '' '    run: x' '\043 note' ''; line=$PICK; pick_comment; rows+=("$line$PICK")
    done
    bad=$((RANDOM % 6)); at=$((RANDOM % ${#rows[@]})); line=${rows[at]}
    case $bad in
      0) pick "${spoil[@]}"; rows[at]="$line\\n${PICK//@I@/  }"; want=0 ;;
      1) line=${line//\\043/$'\043'}; col=$((RANDOM % (${#line} + 1))); pick '\r' '\000' '\xc2\x85' '\xe2\x80\xa9'; rows[at]="${line:0:col}$PICK${line:col}"; want=0 ;;
      2) [[ $line != *uses:* ]] || { rows[at]="$line\\n          more"; want=0; } ;;
    esac
    printf '%b\n' "${rows[@]}" > "$f"
    kind=$((RANDOM % 8)); case $kind in 0) f="$Y/pin.none"; want=0 ;; 1) f="$Y"; want=0 ;; esac
    got=0; actions_pinned "$f" "$mode" 2>/dev/null && got=1
    [ "$got" = "$want" ] || { echo "case=$c kind=$kind bad=$bad mode=$mode want=$want got=$got"; cat -v "$f"; return 1; }
    if [ "$got" = 1 ]; then yes=$((yes+1)); else no=$((no+1)); fi
  done
  [ "$yes" -gt 0 ] && [ "$no" -gt 0 ]
}
check "property: over 120 generated workflows and missing or unreadable paths, actions_pinned is true only when the file has a uses: line and every one is pinned" prop_pinned
word_case() { printf '  - uses: a/b@%s\n%b\n' "$H" "$1" > "$Y/word.yml"; }
for v in '    \043 reuses the "cargo" cache' '\043 pauses at night' '    \043 it causes [USESx]' '    reuses: x' '    x: excuses' '    runs-on: x \043 the warehouses'; do
  word_case "$v"
  check "uses as part of a longer word is accepted: $v" actions_pinned "$Y/word.yml" comment
done
for v in '\043 uses' '\043 "uses" cache' '\043 it USES.' '\043 \xc3\xa9uses' '\043 uses\xc3\xa9' '\043 uses_x' '\043 uses2' '\043 pre-uses' '    x: uses' '    - { Uses: a/b@v4 }' '    x: {a: b,uses: c}' '\tuses: a/b@v4' \
  '    - "uses: a/b@v4"' "    - 'uses : x'" '    uses:\xc2\xa0a/b' '    \xc2\xa0uses: a/b@v4' '    _uses: x' '    uses.: x' '    - uses: a/b@v4'; do
  word_case "$v"
  check "uses as a word is still refused: $v" eval '[[ $(actions_pinned "$Y/word.yml" comment 2>&1) == *"word.yml:2: a line holding uses"* ]]'
done
printf 'steps:\n  \043 reuses the cache\n  x: excuses\n' > "$Y/word.yml"
check "actions_pinned: longer words are not a uses: line" eval '[[ $(actions_pinned "$Y/word.yml" comment 2>&1) == *"no uses: line"* ]]'
uses_word() { [[ " $(LC_ALL=C tr 'A-Z' 'a-z' <<<"$1" | LC_ALL=C tr -c 'a-z\n' ' ') " == *' uses '* ]]; }
prop_uses_word() {
  local c i line kind mode word got want yes=0 no=0 inside=0 mark=$'\043'
  seed_rng 20261227
  for c in $(seq 100); do
    word=''
    for ((i = RANDOM % 2 + 1; i > 0; i--)); do
      pick '' '' re pa ca x Z 1 _ - . / $'\xc3\xa9' ' ' $'\t'; word+=$PICK
      pick uses uses USES uSes use ses; word+=$PICK
      pick '' '' d x 2 _ - . ' ' $'\t'; word+=$PICK
    done
    pick '' comment; mode=$PICK
    pick comment comment value key pinned unpinned; kind=$PICK
    case $kind in
      comment) pick '"' "'" '[' '{' ':' '!' '&' ' '; line="    $mark $PICK$word$PICK" ;;
      value) line="    x: $word" ;;
      key) line="    ${word//[[:space:]]/}: y" ;;
      pinned) line="    - uses: a/b@$H $mark $word" ;;
      unpinned) line="    - uses: a/b@$word" ;;
    esac
    printf '  - uses: a/b@%s\n%s\n' "$H" "$line" > "$Y/word.gen"
    want=1; if [ "$kind" = pinned ]; then [ -n "$mode" ] || want=0; elif uses_word "$line"; then want=0; fi
    got=0; actions_pinned "$Y/word.gen" $mode 2>/dev/null && got=1
    [ "$got" = "$want" ] || { printf 'case=%s kind=%s mode=%s want=%s got=%s line=%q\n' "$c" "$kind" "$mode" "$want" "$got" "$line"; return 1; }
    if [ "$got" = 0 ]; then no=$((no+1)); else yes=$((yes+1)); [[ ${line,,} != *uses* || $kind = pinned ]] || inside=$((inside+1)); fi
  done
  [ "$yes" -gt 0 ] && [ "$no" -gt 0 ] && [ "$inside" -gt 0 ]
}
lines() { seq 1 "$1" | sed 's/^/line /'; }

lines 400 > small.txt; git add -A; git commit -qm "400 lines"
check "passes a commit of exactly 400 lines" bash "$S" "$BASE" HEAD
lines 401 > big.txt; git add -A; git commit -qm "401 lines"
check "fails a commit of 401 lines" bash -c "! bash '$S' '$BASE' HEAD"
git reset -q --hard "$BASE"

lines 5000 > Cargo.lock; lines 5000 > package-lock.json; lines 5000 > yarn.lock; lines 5000 > pnpm-lock.yaml; lines 10 > a.txt
git add -A; git commit -qm "locks and 10 lines"
check "ignores lock files" bash "$S" "$BASE" HEAD
git reset -q --hard "$BASE"

lines 300 > p.txt; git add -A; git commit -qm one
lines 300 > q.txt; git add -A; git commit -qm two
check "counts each commit on its own, not the total" bash "$S" "$BASE" HEAD
git reset -q --hard "$BASE"

lines 300 > m.txt; git add -A; git commit -qm one
lines 100 >> m.txt; lines 301 > n.txt; git add -A; git commit -qm "401 changed lines over two files"
check "adds up all files in one commit" bash -c "! bash '$S' '$BASE' HEAD"
git reset -q --hard "$BASE"

head -c 3000 /dev/urandom > blob.bin; git add -A; git commit -qm binary
check "does not fail on a binary file" bash "$S" "$BASE" HEAD
check "fails on an unknown base sha" bash -c "! bash '$S' deadbeefdeadbeefdeadbeefdeadbeefdeadbeef HEAD"
mkdir -p web && lines 5000 > web/package-lock.json && lines 5 > web/a.txt; git add -A; git commit -qm "nested lock"
check "ignores a lock file in a subfolder" bash "$S" "$BASE" HEAD
git reset -q --hard "$BASE"
git checkout -q -b side; lines 300 > side1.txt; git add -A; git commit -qm "side 300"; lines 300 > side2.txt; git add -A; git commit -qm "side 300 more"; git checkout -q -; MAINB=$(git rev-parse --abbrev-ref HEAD)
git checkout -q "$MAINB" 2>/dev/null; lines 5 > t.txt; git add -A; git commit -qm "main small"
BASE2=$(git rev-parse HEAD)
git merge -q --no-ff side -m "merge side" 2>/dev/null
check "skips merge commits (600 lines in the merge, 300 per commit)" bash "$S" "$BASE2" HEAD
check "fails without arguments" bash -c "! bash '$S'"

SD=$(mktemp -d); cp "$S" "$SD/"; printf '%s\n' '# only this one' 'custom.lock' > "$SD/lock-files.txt"
lines 5000 > custom.lock; lines 5000 > Cargo.lock; git add -A; git commit -qm "custom lock and Cargo.lock"
check "a name added to lock-files.txt is excluded, and one removed from it counts" bash -c "! bash '$SD/check-commit-size.sh' '$BASE' HEAD"
printf '%s\n' 'custom.lock' 'Cargo.lock' > "$SD/lock-files.txt"
check "every name in lock-files.txt is excluded" bash "$SD/check-commit-size.sh" "$BASE" HEAD
rm "$SD/lock-files.txt"
bash "$SD/check-commit-size.sh" "$BASE" HEAD >/dev/null 2>&1; rc=$?
check "a missing lock-files.txt exits 2" test "$rc" -eq 2
rm -rf "$SD"; git reset -q --hard "$BASE"
check "install.sh keeps no inline lock file list" absent 'npm-shrinkwrap' "$ROOT/install.sh"
mkdir -p "$Y/pd/src/.github/scripts"; PL="$Y/pd/src/.github/scripts"; cp "$S" "$ROOT/template/.github/scripts/check-duplicates.py" "$PL/"
printf '\043 head\n\n  padded.lock  \n   \043 indented comment\nplain.lock\n\t\nlast.lock' > "$PL/lock-files.txt"
WANT=$'last.lock\npadded.lock\nplain.lock'
size_names() { local n; for n in last.lock padded.lock plain.lock other.lock; do lines 401 > "$n"; git add -A; git commit -qm "401 in $n"; bash "$PL/check-commit-size.sh" "$BASE" HEAD >/dev/null 2>&1 && echo "$n"; git reset -q --hard "$BASE"; done; }
inst_names() { local n; for n in last.lock padded.lock plain.lock other.lock; do ( SRC="$Y/pd/src"; prefix=x; eval "$(sed -n '/^weight() {/,/^}/p' "$ROOT/install.sh")"; [ "$(weight "$n" 2>/dev/null)" = 0 ] ) && echo "$n"; done; return 0; }
dup_names() { python3 -I -c 'import importlib.util, sys; s = importlib.util.spec_from_file_location("cd", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m); print("\n".join(sorted(m.load_lock_names())))' "$PL/check-duplicates.py"; }
check "lock readers: check-commit-size.sh skips blank, padded-blank and comment lines, trims names and reads a last line with no newline" test "$(size_names)" = "$WANT"
check "lock readers: install.sh reads the same names" test "$(inst_names)" = "$WANT"
check "lock readers: check-duplicates.py reads the same names" test "$(dup_names)" = "$WANT"
ps1_names() { sed -n "s/^\\\$lockRe = '(^|\\/)(\\(.*\\))\\\$'\$/\\1/p" "$ROOT/install.ps1" | tr '|' '\n' | sed 's/\\\././g' | sort; }
check "lock readers: install.ps1's lockRe names the same files as lock-files.txt" test "$(ps1_names)" = "$(grep -vE '^[[:space:]]*(#|$)' "$ROOT/template/.github/scripts/lock-files.txt" | sort)"

# Vendored security-audit skill is excluded; the same size elsewhere still fails.
git reset -q --hard "$BASE"
mkdir -p .claude/skills/security-audit && lines 900 > .claude/skills/security-audit/validate.cjs; git add -A; git commit -qm "vendored 900 lines"
check "ignores the vendored security-audit skill" bash "$S" "$BASE" HEAD
lines 401 > other.txt; git add -A; git commit -qm "401 elsewhere"
check "still fails 401 lines outside the vendored skill" bash -c "! bash '$S' '$BASE' HEAD"
git reset -q --hard "$BASE"
mkdir -p .claude/skills && lines 401 > .claude/skills/other.md; git add -A; git commit -qm "401 in another skill"
check "only the security-audit folder is excluded" bash -c "! bash '$S' '$BASE' HEAD"

# Running from a subfolder must still count files at the repo root.
git reset -q --hard "$BASE"
mkdir -p sub; lines 500 > root-big.txt; git add -A; git commit -qm "500 at root"
check "counts the whole repo when run from a subfolder" bash -c "cd sub && ! bash '$S' '$BASE' HEAD"

# The manual split advice the installer prints when it does not commit. It says to pack by line count, not by a fixed number
# of parts: add one folder at a time in a set order, count with git diff --cached --numstat, commit before a folder would go over 400,
# and split a folder by file if it alone is over. This follows that advice step by step on a copy of template/, so growing the
# template adds a commit instead of breaking the check. (A copy of template/ only: a real install adds a few files.)
git reset -q --hard "$BASE"
cp -R "$ROOT/template/." . && rm -rf .claude/skills/security-audit && cp -R "$ROOT/template/.claude/skills/security-audit" .claude/skills/
staged_lines() { git diff --cached --numstat | grep -vE '(^|/)(Cargo\.lock|package-lock\.json|yarn\.lock|pnpm-lock\.yaml)$|\.claude/skills/security-audit/' | awk '$1!="-"{n+=$1+$2} END{print n+0}'; }
commits=0
commit_staged() { git diff --cached --quiet || { git commit -qm "part $((commits+1))"; commits=$((commits+1)); }; }
add_unit() {  # the advice: add, count, and commit first if this would go over 400
  local u="$1" f
  git add -- "$u" 2>/dev/null
  if [ "$(staged_lines)" -gt 400 ]; then
    git reset -q -- "$u"; commit_staged; git add -- "$u"
    if [ "$(staged_lines)" -gt 400 ]; then   # one folder alone is over: go file by file
      git reset -q -- "$u"
      while IFS= read -r f; do
        git add -- "$f"
        if [ "$(staged_lines)" -gt 400 ]; then git reset -q -- "$f"; commit_staged; git add -- "$f"; fi
      done < <(git ls-files -o --exclude-standard -- "$u")
    fi
  fi
}
add_unit .claude/agents; add_unit .github
for d in .claude/skills/*/; do add_unit "${d%/}"; done
add_unit .claude/hooks; add_unit .claude/settings.json
while IFS= read -r u; do add_unit "$u"; done < <(git ls-files -o --exclude-standard | cut -d/ -f1 | sort -u)
commit_staged; git add -A; commit_staged
check "the manual packing advice passes the size check on template/ alone ($commits commits)" bash "$S" "$BASE" HEAD
check "the packing advice makes more than one commit and leaves nothing uncommitted" bash -c "[ $commits -gt 1 ] && [ -z \"\$(git status --porcelain)\" ]"
for f in install.sh install.ps1; do
  check "$f manual advice packs by line count (numstat, 400, one folder at a time, split a folder by file)" bash -c "l=\$(grep -F 'CI checks each commit' '$ROOT/$f'); for w in 'git diff --cached --numstat' '400' 'one folder at a time' 'each remaining top-level folder or file' 'by file' 'nothing private is staged'; do printf '%s' \"\$l\" | grep -qF \"\$w\" || exit 1; done; absent -F 'two halves' <<<\"\$l\""
done

# The workflow itself: mutation and coverage never gate, and the hardening stays.
W="$ROOT/template/.github/workflows/ci.yml"
check "ci.yml keeps persist-credentials false on every checkout" bash -c "n=\$(grep -c 'actions/checkout@' '$W') && [ \"\$n\" -eq \"\$(grep -c 'persist-credentials: false' '$W')\" ]"
check "ci.yml has at least four continue-on-error steps" bash -c "[ \$(grep -cF 'continue-on-error: true' '$W') -ge 4 ]"
check "ci.yml has no mutation or coverage threshold" no_gate "$W"
for e in 'thresholds:' '  break: 50' '  "break": 50' '--fail-under-lines 80' '--fail-uncovered-lines 0'; do
  printf '%s\n' "$e" > "$Y/gate.yml"; check "no_gate: false for [$e]" eval '! no_gate "$Y/gate.yml"'
done
check "no_gate: false for a missing file" eval '! no_gate "$Y/abs.none" 2>/dev/null'
check "ci.yml timeouts: rust 55, web 35, and every report step has its own 15, 10 or 10" bash -c "grep -A3 -E '^  rust:' '$W' | grep -qF 'timeout-minutes: 55' && grep -A3 -E '^  web:' '$W' | grep -qF 'timeout-minutes: 35' && [ \$(grep -cE 'timeout-minutes: (15|10)\$' '$W') -ge 4 ]"
check "ci.yml report steps come after the SBOM uploads" report_after_sbom "$W"
for e in 'name: sbom-rust' 'name: sbom-web' 'Coverage summary, web'; do
  { grep -vF "$e" "$W"; printf '%s\n' "$e"; } > "$Y/order.yml"
  check "report_after_sbom: false with [$e] moved to the end" eval '! report_after_sbom "$Y/order.yml"'
  grep -vF "$e" "$W" > "$Y/order.yml"
  check "report_after_sbom: false with [$e] gone" eval '! report_after_sbom "$Y/order.yml"'
done
check "ci.yml Stryker is never downloaded by npx" bash -c "grep -qF 'npx --no -- stryker run' '$W' && absent -E 'npx +stryker' '$W'"

PIN=11d5960a326750d5838078e36cf38b85af677262; export PIN
P="$ROOT/.github/workflows/installer-windows-pr.yml"
check "installer-windows-pr.yml triggers on pull_request for install.ps1 and its tests, never pull_request_target" bash -c "[ -f '$P' ] && grep -qE '^  pull_request:' '$P' && absent 'pull_request_target' '$P' && grep -qE '^\\s+paths: \\[install\\.ps1, tests/install\\.tests\\.ps1\\]' '$P'"
check "installer-windows-pr.yml pins checkout, drops credentials and is read-only" bash -c "grep -qF 'actions/checkout@$PIN' '$P' && grep -qF 'persist-credentials: false' '$P' && read_only '$P'"
check "installer-windows-pr.yml runs the tests under pwsh and powershell" bash -c "grep -qF 'pwsh -File tests/install.tests.ps1' '$P' && grep -qF 'powershell -File tests/install.tests.ps1' '$P'"

T="$ROOT/.github/workflows/test.yml"
checkouts_pinned() { [ "$(grep -c 'actions/checkout@' "$1")" -ge 1 ] && [ "$(grep -c 'actions/checkout@' "$1")" -eq "$(grep -c "actions/checkout@$PIN" "$1")" ] && [ "$(grep -c 'actions/checkout@' "$1")" -eq "$(grep -c 'persist-credentials: false' "$1")" ]; }
check "test.yml triggers on pull_request, never pull_request_target" bash -c "grep -qE '^  pull_request:' '$T' && absent 'pull_request_target' '$T'"
check "test.yml pins every checkout, drops credentials on each and is read-only" bash -c "$(declare -f checkouts_pinned) && checkouts_pinned '$T' && read_only '$T'"
srt_labels() { awk '/^  [a-z0-9-]+:/ { if (sub(/^  /, "")) job = $1 } /^    runs-on:/ { label[job] = $2 } /setup-ci\.sh sandbox/ { srt[job] = 1 } END { for (j in srt) print label[j] }' "$1" | sort -u; }
check "every test.yml job that runs srt uses the same pinned runner label" bash -c "$(declare -f srt_labels) && l=\$(srt_labels '$T') && [ \$(printf '%s\n' \"\$l\" | grep -c .) -eq 1 ] && [ \"\$l\" != ubuntu-latest ]"

yk() { printf '%s["'"'"']?(%s)["'"'"']?[ ]*:' "${2:-^ +(-[ ]+)?}" "$1"; }
no_top_defaults() { absent -E "$(yk defaults '^')" "$1"; }
guard_step_ok() {
  local ik='if|continue-on-error'
  RE="$3" JK="$(yk "$ik" '^    ')" SK="$(yk "$ik")" RK="$(yk run '^(      -[ ]+|        )')" awk -v job="$2" -v strict="${4:-}" '
    function fin() { if (injob && stepguard) { n++; if (stepbad) bad = 1 } stepguard = stepbad = 0 }
    /^[^ #]/ { fin(); injob = 0 }
    /^  [A-Za-z0-9_-]+:/ { fin(); injob = ($1 == job ":"); next }
    !injob { next }
    $0 ~ ENVIRON["JK"] { bad = 1 }
    /^      -[ ]/ { fin() }
    $0 ~ ENVIRON["RK"] " " ENVIRON["RE"] "[ ]*$" { stepguard = 1 }
    $0 ~ ENVIRON["SK"] { stepbad = 1; if (strict) bad = 1 }
    END { fin(); exit !(n >= 1 && !bad) }' "$1"
}
on_guard_step() { "$1" "$2" bash 'bash tests\/harness_guard_test\.sh'; }
harness_guard_ok() { on_guard_step guard_step_ok "$1"; }
yml() { printf 'jobs:\n  %s:\n%s\n' "$1" "$2"; }
GS='    steps:\n      - run: bash tests/harness_guard_test.sh'
GH_FNS="$(declare -f yk guard_step_ok on_guard_step harness_guard_ok)"
gs_case() { yml "$3" "$(printf "$4")" > "$Y/gs.yml"; check "guard step: $2" verdict "$1" "$GH_FNS" harness_guard_ok "$Y/gs.yml"; }
check "test.yml runs the harness guard directly" harness_guard_ok "$T"
gs_case 0 "accepted as a plain step of the bash job" bash "$GS"
gs_case 1 "refused when only another job runs it" other "$GS"
gs_case 1 "refused when the bash job only mentions it in a comment" bash "    steps:\n      \043 - run: bash tests/harness_guard_test.sh\n      - run: true"
for extra in '        if: false' '        continue-on-error: true'; do
  gs_case 1 "refused with [${extra#        }] on the step" bash "$GS\n$extra"
  gs_case 1 "refused with [${extra#        }] on the step before the run line" bash "    steps:\n      - ${extra#        }\n        run: bash tests/harness_guard_test.sh"
  gs_case 1 "refused with [${extra#        }] on the job" bash "    ${extra#        }\n$GS"
done
gs_case 1 "refused when the line is only an input under with:" bash "    steps:\n      - uses: a/b@v1\n        with:\n          run: bash tests/harness_guard_test.sh"
gs_case 0 "an if: on a different step does not matter" bash "$GS\n      - if: always()\n        run: true"

job_span() { local n; n=$(grep -n "^  $2:\$" "$1" | cut -d: -f1); echo "$n $(( ${n:-1} + $(job_block "$1" "$2" | wc -l) - 1 ))"; }
job_block() { awk -v j="$2" '/^[^ #]/ { on = 0 } /^  [A-Za-z0-9_-]+:/ { on = ($1 == j ":") } on' "$1"; }
job_has() { job_block "$1" "$2" | grep -qE -- "$3"; }
job_lacks() { local file=$1 job=$2 ere=$3 block; shift 3; block=$(job_block "$file" "$job") && [ -n "$block" ] && absent "$@" -E -- "$ere" <<<"$block"; }
export -f job_block job_lacks
job_label() { job_block "$1" "$2" | awk '/^    runs-on:/ { print $2 }'; }
printf 'jobs:\n  a:\n    runs-on: x\n  b:\n    needs: a\n' > "$Y/jl.yml"
check "job_lacks: true when the job is there without the text" job_lacks "$Y/jl.yml" a 'needs:'
check "job_lacks: false when the job holds the text" eval '! job_lacks "$Y/jl.yml" b "needs:"'
check "job_lacks: passes grep flags on, here -i" eval '! job_lacks "$Y/jl.yml" b "NEEDS:" -i'
for v in "a missing job=$Y/jl.yml=c" "a missing file=$Y/jl.none=a" "an empty file=$Y/abs.empty=a" "an unreadable file (a directory)=$Y=a"; do
  IFS='=' read -r what f j <<<"$v"
  check "job_lacks: false for $what" eval '! job_lacks "$f" "$j" "needs:" 2>/dev/null'
done
unskippable() { guard_step_ok "$1" "$2" "$3" strict && job_lacks "$1" "$2" "$(yk 'needs|shell|defaults|working-directory')"; }
guard_unskippable() { on_guard_step unskippable "$1"; }
guard_job_ok() {
  absent -E '^[^#]*ARMATURE_SKIP_GUARD' "$1" || guard_unskippable "$1" || return 1
}
GJ_FNS="$(declare -f yk guard_step_ok job_block job_has unskippable on_guard_step guard_unskippable guard_job_ok)"
check "test.yml: the suites job skips the guard only while the bash job runs it unconditionally" bash -c "$GJ_FNS; guard_job_ok '$T'"
printf 'keep\nflag\n' > "$Y/er.txt"
ER_FNS='has_flag() { grep -qx flag "$1"; }; broken() { no-such-command; }'
check "edit_refused: true when the edit changes the file and the check returns 1" edit_refused "$ER_FNS" has_flag "$Y/er.txt" '/flag/d'
check "edit_refused: false when the check still accepts the edited file" eval '! edit_refused "$ER_FNS" has_flag "$Y/er.txt" "/keep/d"'
check "edit_refused: false when the edit changes nothing" eval '! edit_refused "$ER_FNS" has_flag "$Y/abs.txt" "s/nothing/x/"'
check "edit_refused: false when the check cannot run (status other than 1)" eval '! edit_refused "$ER_FNS" broken "$Y/er.txt" "/flag/d" 2>/dev/null'
check "edit_refused: false when the check is not defined" eval '! edit_refused "" has_flag "$Y/er.txt" "/flag/d" 2>/dev/null'
check "edit_refused: false when sed rejects the edit" eval '! edit_refused "$ER_FNS" has_flag "$Y/er.txt" "s/" 2>/dev/null'
check "edit_refused: hands sed options through" edit_refused "$ER_FNS" has_flag "$Y/er.txt" -E 's/(fl)ag/\1og/'
for v in "missing=$Y/er.none" "empty=$Y/abs.empty" "unreadable (a directory)=$Y"; do
  f=${v#*=}
  check "edit_refused: false when the file is ${v%%=*}" eval '! edit_refused "$ER_FNS" has_flag "$f" "/flag/d" 2>/dev/null'
done
check "edit_accepted: true when the edit changes the file and the check passes" edit_accepted "$ER_FNS" has_flag "$Y/er.txt" '/keep/d'
check "edit_accepted: false when the check refuses the edited file" eval '! edit_accepted "$ER_FNS" has_flag "$Y/er.txt" "/flag/d"'
check "edit_accepted: false when the edit changes nothing" eval '! edit_accepted "$ER_FNS" has_flag "$Y/er.txt" "s/nothing/x/"'
for v in no_yaml_breaks no_top_defaults guard_job_ok; do
  check "$v: fails when the file cannot be searched (a directory)" eval 'status_is 1 "$v" "$Y" 2>/dev/null'
  check "$v: fails when the file is missing" eval 'status_is 1 "$v" "$Y/abs.none" 2>/dev/null'
done
guard_refused() { check "guard job: refused with $1" edit_refused "$GJ_FNS" guard_job_ok "$T" "$2"; }
guard_refused "the job gone" '/^  bash:/,/^  suites:/{/^  suites:/!d}'
guard_refused "the job renamed away" 's/^  bash:$/  bashx:/'
guard_refused "the suite step gone" '/run: bash tests\/harness_guard_test\.sh/d'
guard_refused "if: on the job" 's/^  bash:$/&\n    if: false/'
guard_refused "if: on the step" 's/^      - run: bash tests\/harness_guard_test\.sh$/&\n        if: false/'
guard_refused "continue-on-error on the job" 's/^  bash:$/&\n    continue-on-error: true/'
guard_refused "needs: on the job" 's/^  bash:$/&\n    needs: commit-size/'
guard_refused "defaults: on the job" 's/^  bash:$/&\n    defaults: {run: {shell: "true {0}"}}/'
guard_refused "a shell: on the suite step" 's/^      - run: bash tests\/harness_guard_test\.sh$/&\n        shell: true/'
guard_refused "a working-directory: on the suite step" 's/^      - run: bash tests\/harness_guard_test\.sh$/&\n        working-directory: sub/'
check "guard job: accepted with a comment line added while the suite is skipped" edit_accepted "$GJ_FNS" guard_job_ok "$T" 's/^  bash:$/&\n    \o043 why/'
check "guard job: not needed once no job skips the guard" edit_accepted "$GJ_FNS" guard_job_ok "$T" '/ARMATURE_SKIP_GUARD/d; /^  bash:/,/^  suites:/{/^  suites:/!d}'
PW="pwsh"
pr_plain() { FK="$(yk 'paths|paths-ignore|branches|branches-ignore|tags|types' '^ *')" awk '/^[^ \043]/ { inon = /^on:[ ]*(\043.*)?$/ } inon && /^  pull_request:[ ]*$/ { dup = seen; f = seen = 1; next } f && /^[ ]*(#.*)?$/ { next } f { bad = bad || /^ {3,}/ || $0 ~ ENVIRON["FK"]; f = 0 } END { exit !(seen && !bad && !dup) }' "$1"; }
pwsh_listed() {
  job_block "$1" pwsh | CO="uses: actions/checkout@$PIN( \\043 v4)?" RK="$(yk run '^      -[ ]+') pwsh -NoProfile -File tests/install\\.tests\\.ps1[ ]*$" awk '
    /^[ ]*(\043.*)?$/ || /^  pwsh:[ ]*$/ { next }
    /^    (runs-on: [a-z0-9.-]+|timeout-minutes: [0-9]+|env:|steps:)$/ { prev = ""; sec = ($0 ~ /env:$/) ? "env" : ($0 ~ /steps:$/) ? "steps" : ""; key[$1]++; next }
    sec == "env" && /^      [A-Za-z_][A-Za-z0-9_]*: / { next }
    sec == "steps" && $0 ~ "^      - " ENVIRON["CO"] "$" { uses++; prev = "uses"; next }
    sec == "steps" && prev == "uses" && /^        with:$/ { with++; prev = "with"; next }
    sec == "steps" && prev == "with" && /^          persist-credentials: false$/ { cred++; prev = ""; next }
    sec == "steps" && $0 ~ ENVIRON["RK"] { run++; prev = ""; next }
    { bad = 1 }
    END { for (k in key) if (key[k] > 1) bad = 1; exit !(!bad && key["runs-on:"] == 1 && key["steps:"] == 1 && uses == 1 && run == 1 && with <= 1 && cred <= 1) }'
}
pwsh_allowed() { pwsh_listed "$1" && job_lacks "$1" pwsh 'curl|wget|apt-get|invoke-webrequest|iwr|\birm\b|invoke-restmethod|pip |npm |Install-Module|dotnet tool|brew |choco' -i; }
pwsh_ok() { no_yaml_breaks "$1" && no_top_defaults "$1" && pr_plain "$1" && guard_step_ok "$1" pwsh 'pwsh -NoProfile -File tests\/install\.tests\.ps1' strict && pwsh_allowed "$1"; }
pw_yml() { printf 'on:\n  pull_request:\n%sjobs:\n  pwsh:\n    runs-on: ubuntu-24.04\n%s    steps:\n      - uses: actions/checkout@%s\n%s      - %srun: pwsh -NoProfile -File tests/install.tests.ps1\n%s' "$1" "$2" "$PIN" "${5:-}" "$3" "${6:-}" > "$4"; }
PW_FNS="$(declare -f yk no_yaml_breaks no_top_defaults job_block job_has guard_step_ok pr_plain pwsh_listed pwsh_allowed pwsh_ok)"
pw_refused() { pw_yml "$2" "$3" "$4" "$Y/pw.yml" "${5:-}" "${6:-}"; check "pwsh job: refused with $1" verdict 1 "$PW_FNS" pwsh_ok "$Y/pw.yml"; }
pw_accepted() { pw_yml "$2" "$3" "$4" "$Y/pw.yml" "${5:-}" "${6:-}"; check "pwsh job: accepted with $1" bash -c "$PW_FNS; pwsh_ok '$Y/pw.yml'"; }
pw_yml '' '' '' "$Y/pw0.yml"
check "pwsh job: accepted when it is a plain job under a plain pull_request" bash -c "$PW_FNS; pwsh_ok '$Y/pw0.yml'"
pw_refused "a paths filter under pull_request" '    paths: [install.ps1]
' '' ''
pw_refused "a branches filter under pull_request" '    branches: [main]
' '' ''
pw_refused "a paths-ignore filter under pull_request" '    paths-ignore: [docs/**]
' '' ''
pw_refused "if: false on the run step" '' '' 'if: false
        '
pw_refused "continue-on-error on the job" '' '    continue-on-error: true
' ''
pw_refused "a blank line before a paths filter" '
    paths: [install.ps1]
' '' ''
pw_refused "a comment line before a paths filter" $'    \043 why\n    paths: [install.ps1]\n' '' ''
pw_refused "a shallow comment line before a paths filter" $'  \043 why\n    paths: [install.ps1]\n' '' ''
pw_accepted "a four-space comment and no filter" $'    \043 note\n' '' ''
pw_refused "a job-level needs: on another job" '' '    needs: windows
' ''
pw_refused "a second run step" '' '' '' '' '      - run: echo hi
'
pw_refused "a second uses: step" '' '' '' '' '      - uses: actions/setup-dotnet@v4
'
pw_refused "a curl download on the job" '' '    env:
      FETCH: curl -sSL https://example.com
' ''
pw_refused "an if: on the checkout step (strict)" '' '' '' '        if: always()
' ''
for n in 1 2 3 4 5 6 7 8; do
  ind=$(printf '%*s' "$n" '')
  for k in paths '"paths"' "'branches'" 'paths-ignore' 'types'; do
    pw_refused "a $k filter indented $n under pull_request" "$ind$k: [x]
" '' ''
  done
done
pw_refused "if: false after a two-space step dash" '' '' ' if: false
        '
pw_refused "a second run step after a two-space dash" '' '' '' '' '      -  run: echo hi
'
pw_refused "a second uses step after a three-space dash" '' '' '' '' '      -   uses: actions/setup-dotnet@v4
'
pw_refused "an if: under a checkout step written with a two-space dash, by strict mode" '' '' '' '       if: always()
' ''
gs_case 1 "an if: on a two-space dash line belongs to its step" bash "    steps:\n      -  if: false\n        run: bash tests/harness_guard_test.sh"
for v in 's/- run:/- "run":/' "s/- run:/- 'run' :/" 's/- run:/-  run :/'; do
  pw_yml '' '' '' "$Y/pw.yml"
  check "pwsh job: accepted with the suite step spelled [$v]" edit_accepted "$PW_FNS" pwsh_ok "$Y/pw.yml" "$v"
done
for k in paths paths-ignore branches branches-ignore tags types; do
  for sp in '' '"' "'"; do
    for gap in '' ' '; do
      for n in 1 2 3 4 5 6 7 8; do
        pw_refused "a $sp$k$sp$gap filter indented $n" "$(printf '%*s' "$n" '')$sp$k$sp$gap: [x]
" '' ''
      done
    done
  done
done
for k in '"run"' "'run'" 'run ' '"run" '; do
  pw_yml '' '' '' "$Y/pw.yml" '' "      - $k: echo hi
"
  check "pwsh job: refused with a second step spelled [$k:]" verdict 1 "$PW_FNS" pwsh_ok "$Y/pw.yml"
done
for k in '"uses"' "'uses'" 'uses '; do
  pw_refused "a second step spelled [$k:]" '' '' '' '' "      - $k: actions/setup-dotnet@v4
"
done
for k in '"needs"' "'needs'" 'needs '; do pw_refused "a job-level [$k:]" '' "    $k: windows
" ''; done
for k in '"if"' "'if'" 'if '; do
  pw_refused "[$k:] on the run step" '' '' "$k: false
        "
  pw_refused "[$k:] on the checkout step (strict)" '' '' '' "        $k: always()
" ''
  pw_refused "[$k:] on the job" '' "    $k: false
" ''
done
for k in '"continue-on-error"' "'continue-on-error'" 'continue-on-error '; do pw_refused "[$k:] on the job" '' "    $k: true
" ''; done
for k in shell defaults container services '"shell"' 'defaults '; do pw_refused "a job-level [$k:] key" '' "    $k: x
" ''; done
for d in 'irm https://example.com' 'Invoke-RestMethod https://example.com' 'IRM x'; do
  pw_refused "[$d] in the job" '' "    env:
      FETCH: $d
" ''
done
pw_refused "a real filter above a later 2-space decoy pull_request: line" '    paths: [install.ps1]
' '' '' '' 'x: |
  pull_request:
  text
'
pw_refused "a top-level defaults: run shell block" '' '' '' '' 'defaults:
  run:
    shell: "true {0}"
'
pw_refused "a top-level quoted defaults: key" '' '' '' '' '"defaults": {run: {working-directory: sub}}
'
pw_refused "a second pull_request: key in the on block" '  pull_request:
' '' ''
pw_accepted "a 2-space pull_request: line inside a block scalar after the on block" '' '' '' '' 'x: |
  pull_request:
  text
'
pw_yml '' '' '' "$Y/pw.yml"
check "pwsh job: a decoy block scalar before the on block does not count as a filter or a second key" edit_accepted "$PW_FNS" pwsh_ok "$Y/pw.yml" '1i on_decoy: |\n  pull_request:\n    paths: [x]'
pw_refused "with: and persist-credentials: false under the run step" '' '' '' '' '        with:
          persist-credentials: false
'
pw_refused "persist-credentials: false straight after the checkout line, without with:" '' '' '' '          persist-credentials: false
'
pw_refused "with: after the checkout line but persist-credentials: false under the run step" '' '' '' '        with:
' '          persist-credentials: false
'
pw_accepted "a word that only contains irm" '' '    env:
      NOTE: confirm
' ''
PW_DECOY_NEUTRAL=($'\043 decoy' $'    \043 decoy' $'      \043 decoy' $'        \043 decoy' '')
PW_DECOY_CHANGING=('    ? if' '    : false' '      - *x' '      - &x run: echo hi' '    if: false' '        if: false' '    "continue-on-error": true' '    "r\u0075n": echo hi' '      - "r\u0075n": echo hi' '    strategy:' '    permissions:' '    outputs:' '    "shell": bash' '  ? x' '  !!str bash:' '    <<: *y' '      - uses: ./local' '      - name: x' '      - !!str run: echo hi' '      - ? run' '        : echo hi' '        shell: bash' '        working-directory: sub' '    - x')
pw_yml '' '    timeout-minutes: 15
    env:
      POWERSHELL_TELEMETRY_OPTOUT: "1"
' '' "$Y/pw_base.yml" '        with:
          persist-credentials: false
'; PW_LINES=$(wc -l < "$Y/pw_base.yml"); PW_FIRST=$(grep -n "^  pwsh:" "$Y/pw_base.yml" | cut -d: -f1)
decoy_ok() { local fns=$1 fn=$2 base=$3 i=$4 d=$5 out="$Y/d.$BASHPID.yml"; { head -n "$i" "$base"; printf '%s\n' "$d"; tail -n +"$((i+1))" "$base"; } > "$out"; bash -c "$fns; $fn '$out'" 2>/dev/null; }
decoy_sweep() {
  local i d want bad='' nums
  [ -f "$3" ] && nums=$(seq "$4" "$5" 2>/dev/null) && [ -n "$nums" ] || { printf 'cannot sweep %s, lines [%s] to [%s]' "$3" "$4" "$5"; return 1; }
  for i in $nums; do
    want=0; [[ " ${6:-} " != *" $i "* ]] || want=1
    for d in "${PW_DECOY_NEUTRAL[@]}"; do status_is "$want" decoy_ok "$1" "$2" "$3" "$i" "$d" || bad="$bad [status $want after line $i: $d]"; done
    for d in "${PW_DECOY_CHANGING[@]}"; do status_is 1 decoy_ok "$1" "$2" "$3" "$i" "$d" || bad="$bad [refuse after line $i: $d]"; done
  done
  printf '%s' "$bad"
}
printf 'a\nb\n' > "$Y/sw.txt"
sw_broken=$(decoy_sweep 'v() { no-such-command; }' v "$Y/sw.txt" 1 1 2>/dev/null)
check "decoy_sweep: a check that cannot run is not a refusal" grep -qF '[refuse after line 1:' <<<"$sw_broken"
for v in "a missing file=$Y/sw.none= 1 1" "no line range=$Y/sw.txt=  " "an empty line range=$Y/sw.txt= 2 1"; do
  IFS='=' read -r what f range <<<"$v"; read -r first last <<<"$range"
  check "decoy_sweep: $what is reported, never a clean sweep" eval '! o=$(decoy_sweep "v() { :; }" v "$f" "$first" "$last" 2>/dev/null) && [ -n "$o" ]'
done
decoy_bad=$(decoy_sweep "$PW_FNS" pwsh_ok "$Y/pw_base.yml" "$PW_FIRST" "$PW_LINES")
check "pwsh job: every seeded decoy or spelling at every line of the job is refused exactly when it changes what the job runs (exhaustive pool, $(seq "$PW_FIRST" "$PW_LINES" | wc -l) positions x $((${#PW_DECOY_NEUTRAL[@]} + ${#PW_DECOY_CHANGING[@]})) lines)" test -z "$decoy_bad"
check "pwsh job: pull_request has no filters, and the job has no if: or continue-on-error, on the job or any step" bash -c "$PW_FNS; job_has '$T' $PW '^  $PW:' && pwsh_ok '$T'"
check "pwsh job: uses the same pinned runner label as the srt jobs" bash -c "$(declare -f srt_labels job_block job_label) && [ -n \"\$(job_label '$T' $PW)\" ] && [ \"\$(job_label '$T' $PW)\" = \"\$(srt_labels '$T')\" ]"
check "pwsh job: pins checkout and drops credentials" bash -c "$(declare -f job_block job_has) && job_has '$T' $PW 'actions/checkout@$PIN' && job_has '$T' $PW 'persist-credentials: false'"
check "pwsh job: sets no permissions of its own, so the read-only token applies" bash -c "$(declare -f job_block job_has) && read_only '$T' && job_has '$T' $PW '^    runs-on:' && job_lacks '$T' $PW 'permissions:'"
check "pwsh job: only the pinned checkout and the suite step, nothing downloaded or installed" bash -c "$(declare -f yk job_block pwsh_listed pwsh_allowed); pwsh_allowed '$T'"
for j in pwsh windows; do
  check "$j job (test.yml): sets the PowerShell telemetry opt-out and a timeout" bash -c "$(declare -f job_block job_has) && job_has '$T' $j 'POWERSHELL_TELEMETRY_OPTOUT: \"?1\"?\$' && job_has '$T' $j '^    timeout-minutes: [0-9]+\$'"
done
check "installer-windows-pr.yml: sets the PowerShell telemetry opt-out and a timeout" bash -c "$(declare -f job_block job_has) && job_has '$P' windows 'POWERSHELL_TELEMETRY_OPTOUT: \"?1\"?\$' && job_has '$P' windows '^    timeout-minutes: [0-9]+\$'"
timeout_is() { check "$(basename "$1"): $2 job timeout is $3 minutes" bash -c "$(declare -f job_block job_has) && job_has '$1' $2 '^    timeout-minutes: $3\$'"; }
timeout_is "$T" $PW 15
timeout_is "$T" bash 30
timeout_is "$T" windows 40
timeout_is "$P" windows 40
check "both Windows jobs use the same pinned label, not windows-latest" bash -c "$(declare -f job_block job_label) && a=\$(job_label '$T' windows) && b=\$(job_label '$P' windows) && [ -n \"\$a\" ] && [ \"\$a\" = \"\$b\" ] && [ \"\$a\" != windows-latest ]"
code_lines() {
  awk 'BEGIN { key = -1 }
    { n = match($0, /[^ ]/) - 1 }
    key >= 0 && n < 0 { blanks = blanks "\n"; next }
    key >= 0 && /^ *\043/ && (n <= key || (body && n < body)) { held = held blanks $0 "\n"; blanks = ""; next }
    key >= 0 && n > key && (!body || n >= body) { body = body ? body : n; printf "%s%s", held, blanks; held = blanks = ""; print; next }
    { key = -1; held = blanks = "" }
    /^[ ]*(\043.*)?$/ { next }
    /(:|-)[ ]+[|>][0-9+-]*([ ]+\043.*)?[ ]*$/ { key = match($0, /^[ ]*(-[ ]+)*[^ |>-]/) ? RLENGTH - 1 : n; body = 0 }
    { print }'
}
lines_are() {
  local got; got=$(code_lines) || return 1
  [ -n "$1" ] && [ "$got" = "$1" ] && return 0
  WANT=$1 GOT=$got awk 'BEGIN { n = split(ENVIRON["WANT"], w, "\n"); m = split(ENVIRON["GOT"], g, "\n")
    for (i = 1; i <= n || i <= m; i++) if (i > n || i > m || w[i] != g[i]) {
      printf "first differing line %d: expected [%s], got [%s]\n", i, (i > n ? "<no line>" : w[i]), (i > m ? "<no line>" : g[i]); exit } }' >&2
  return 1
}
job_text_is() { job_block "$1" "$2" | lines_are "$3"; }
co_lines() { printf '%s\n' "      - uses: actions/checkout@$PIN"$' \043 v4' '        with:' "$@"; }
top_expected() { printf '%s\n' 'name: Installer tests' 'on:' '  pull_request:' '  push:' '    branches: [main]' '  workflow_dispatch:' 'permissions:' '  contents: read' 'concurrency:' "  group: \${{ github.workflow }}-\${{ github.event_name == 'pull_request' && github.ref || github.run_id }}" "  cancel-in-progress: \${{ github.event_name == 'pull_request' }}"; }
top_ok() {
  no_yaml_breaks "$1" && code_lines < "$1" | TE="$(top_expected)" awk '
    BEGIN { n = split(ENVIRON["TE"], e, "\n") }
    !inj { if ($0 == "jobs:") { inj = 1; want = 1; if (i != n) bad = 1; next } i++; if ($0 != e[i]) bad = 1; next }
    want { want = 0; if ($0 !~ /^  [a-z0-9-]+:$/) bad = 1 }
    /^[^ ]/ || /^ [^ ]/ { bad = 1; next }
    /^  [^ ]/ { if ($0 !~ /^  [a-z0-9-]+:$/ || seen[$0]++) bad = 1 }
    END { exit !(inj && !bad) }'
}
cs_expected() {
  printf '%s\n' '  commit-size:' "    if: github.event_name == 'pull_request'" '    runs-on: ubuntu-24.04' '    timeout-minutes: 5' '    steps:'
  co_lines '          fetch-depth: 0' '          persist-credentials: false'
  printf '%s\n' \
    '      - name: No commit over 400 changed lines, lock files excluded' '        env:' '          BASE_SHA: ${{ github.event.pull_request.base.sha }}' \
    '          HEAD_SHA: ${{ github.event.pull_request.head.sha }}' '        run: bash .github/scripts/check-commit-size.sh "$BASE_SHA" "$HEAD_SHA"'
}
commit_size_ok() { no_top_defaults "$1" && top_ok "$1" && job_text_is "$1" commit-size "$(cs_expected)"; }
CS_FNS="$(declare -f yk no_yaml_breaks no_top_defaults job_block code_lines lines_are job_text_is co_lines top_expected top_ok cs_expected commit_size_ok); PIN=$PIN"
check "test.yml has a commit-size job that runs the root check on pull requests, read-only, pinned and not skippable" bash -c "$CS_FNS; commit_size_ok '$T'"
check "commit-size job: uses the same pinned runner label as the srt jobs" bash -c "$(declare -f srt_labels job_block job_label) && [ -n \"\$(job_label '$T' commit-size)\" ] && [ \"\$(job_label '$T' commit-size)\" = \"\$(srt_labels '$T')\" ]"
check "commit-size job: has a timeout" bash -c "$(declare -f job_block job_has) && job_has '$T' commit-size '^    timeout-minutes: [0-9]+\$'"
cs_refused() { check "commit-size job: refused with $1" edit_refused "$CS_FNS" commit_size_ok "$T" "$2"; }
cs_refused "the run line gone" '/check-commit-size\.sh "\$BASE_SHA"/d'
cs_refused "a shallow checkout" '/^  commit-size:/,/^  [a-z]/{/fetch-depth: 0/d}'
cs_refused "the pull_request condition gone" "/if: github.event_name == 'pull_request'/d"
cs_refused "credentials kept" '/^  commit-size:/,/^  [a-z]/{/persist-credentials: false/d}'
cs_refused "an unpinned checkout" '/^  commit-size:/,/^  [a-z]/s/checkout@[0-9a-f]*/checkout@v4/'
cs_refused "continue-on-error" '/^  commit-size:/,/^  [a-z]/s/^    timeout-minutes: 5$/    timeout-minutes: 5\n    continue-on-error: true/'
cs_refused "the job renamed away" 's/^  commit-size:/  commit-sizes:/'
cs_refused "a step-level if: after the run line" '/^  commit-size:/,/^  [a-z]/s/^\(        run: bash .github.*\)$/\1\n        if: false/'
cs_refused "a quoted step-level if: after the run line" '/^  commit-size:/,/^  [a-z]/s/^\(        run: bash .github.*\)$/\1\n        "if": false/'
cs_refused "an if: before the run line, in a dash step" '/^  commit-size:/,/^  [a-z]/s/^\(        run: bash .github.*\)$/\1\n      - if: false\n        run: true/'
cs_refused "a shell: override on the check step" '/^  commit-size:/,/^  [a-z]/s/^\(        run: bash .github.*\)$/\1\n        shell: true/'
cs_refused "a working-directory: on the check step" '/^  commit-size:/,/^  [a-z]/s/^\(        run: bash .github.*\)$/\1\n        working-directory: sub/'
cs_refused "a job-level flow-form defaults:" '/^  commit-size:/,/^  [a-z]/s/^    timeout-minutes: 5$/    timeout-minutes: 5\n    defaults: {run: {shell: "true {0}"}}/'
cs_refused "a quoted job-level defaults:" '/^  commit-size:/,/^  [a-z]/s/^    timeout-minutes: 5$/    timeout-minutes: 5\n    "defaults":\n      run:\n        shell: "true {0}"/'
cs_refused "a top-level defaults: run working-directory block" 's/^jobs:/defaults:\n  run:\n    working-directory: sub\njobs:/'
CS_R='/^  commit-size:/,/^  [a-z]/'
cs_refused "a complex key in the job" "$CS_R"'s/^    timeout-minutes: 5$/    ? timeout-minutes\n    : 5/'
cs_refused "a tag on a job key" "$CS_R"'s/^    runs-on: /    !!str runs-on: /'
cs_refused "an anchor on a job key" "$CS_R"'s/^    timeout-minutes: 5$/    \&k timeout-minutes: 5/'
cs_refused "an escaped job key name" "$CS_R"'s/^    runs-on: /    "r\\u0075ns-on": /'
cs_refused "a tab before the colon of a job key" "$CS_R"'s/^    runs-on: /    runs-on\t: /'
cs_refused "a tag on the run step key" "$CS_R"'s/^        run: /        !!str run: /'
cs_refused "a job key added to the job" "$CS_R"'s/^    timeout-minutes: 5$/    timeout-minutes: 5\n    strategy:/'
cs_refused "a top-level complex job key" 's/^  rag-python:/  ? rag-python\n  :/'
cs_refused "a top-level tag on a job key" 's/^  rag-python:/  !!str rag-python:/'
cs_refused "a top-level anchor on a job key" 's/^  rag-python:/  \&a rag-python:/'
cs_refused "a top-level escaped job key name" 's/^  rag-python:/  "rag-p\\u0079thon":/'
cs_refused "a top-level tab before the colon of a job key" 's/^  rag-python:/  rag-python\t:/'
cs_refused "a duplicate job key" 's/^  pwsh:/  rag-python:\n    runs-on: x\n  pwsh:/'
cs_refused "a top-level key after jobs:" '$a "defaults": {run: {shell: bash}}'
cs_refused "a top-level anchor on a key" 's/^on:/\&a on:/'
cs_refused "a tab before the colon of a top-level key" 's/^permissions:/permissions\t:/'
cs_refused "an extra top-level env: key" 's/^on:/env: {A: b}\non:/'
cs_refused "pull_request_target" 's/^  pull_request:$/  pull_request_target:/'
cs_refused "write permission" 's/^  contents: read$/  contents: write/'
cs_refused "a different concurrency group" 's/^  group: .*/  group: ${{ github.workflow }}-${{ github.ref }}/'
cs_refused "every run cancelled by a newer one, main included" 's/^  cancel-in-progress: .*/  cancel-in-progress: true/'
cs_refused "no run cancelled, a pull request's included" 's/^  cancel-in-progress: .*/  cancel-in-progress: false/'
cs_refused "the concurrency block gone" '/^concurrency:/,/^  cancel-in-progress/d'
cs_refused "a top-level env: key after jobs:" '$a env: {A: b}'
cs_refused "a job indented four spaces straight after jobs:" 's/^jobs:$/jobs:\n    x: y/'
for brk in '\r' '\xc2\x85' '\xe2\x80\xa8' '\xe2\x80\xa9'; do
  { printf '%s' "$(cat "$T")"; printf "${brk}defaults:${brk}  run:${brk}    shell: \"true {0}\"\n"; } > "$Y/brk.yml"
  check "commit-size job: refused with a hidden top-level defaults: after a YAML line break [$brk]" verdict 1 "$CS_FNS" commit_size_ok "$Y/brk.yml"
  check "pwsh job: refused with a hidden top-level defaults: after a YAML line break [$brk]" verdict 1 "$PW_FNS" pwsh_ok "$Y/brk.yml"
done
read -r CS_FIRST CS_LAST <<<"$(job_span "$T" commit-size)"
check "commit-size sweep range covers the whole job" test "$CS_LAST" -gt "$CS_FIRST"
check "commit-size job: every seeded decoy or spelling at every line of the job is refused exactly when it changes what the job runs (exhaustive pool)" test -z "$(decoy_sweep "$CS_FNS" commit_size_ok "$T" "$CS_FIRST" "$CS_LAST")"
JOBS_LINE=$(grep -n '^jobs:$' "$T" | cut -d: -f1)
top_bad=$(decoy_sweep "$CS_FNS" commit_size_ok "$T" 0 "$JOBS_LINE")
check "top level of test.yml: every seeded decoy or spelling at every line before the jobs is refused exactly when it changes what runs" test -z "$top_bad"
check "test.yml has no top-level defaults: key, which would reach every job" no_top_defaults "$T"
suites_expected() {
  local n=${1:-8}
  printf '%s\n' '  suites:' '    runs-on: ubuntu-24.04' '    timeout-minutes: 20' '    strategy:' '      fail-fast: false' '      matrix:' \
    "        shard: [$(seq -s ', ' 1 "$n")]" '    steps:'
  co_lines '          persist-credentials: false' '          fetch-depth: 0'
  printf '%s\n' "      - name: Sandbox, with the project's own setup script" \
    '        run: bash capabilities/active-security/project/.github/active-security/setup-ci.sh sandbox' '      - run: bash tests/run-all.sh' \
    '        env:' "          ARMATURE_SHARD: \${{ matrix.shard }}/$n" '          ARMATURE_SKIP_GUARD: "1"'
}
suites_ok() {
  local n; n=$(job_block "$1" suites | sed -n 's|^          ARMATURE_SHARD: ${{ matrix\.shard }}/\([1-9][0-9]\{0,1\}\)$|\1|p')
  [[ $n =~ ^[1-9][0-9]?$ ]] && no_top_defaults "$1" && top_ok "$1" &&
  [ "$(code_lines < "$1" | grep -c 'run-all\.sh')" -eq 1 ] &&
  job_text_is "$1" suites "$(suites_expected "$n")"
}
SU_FNS="$(declare -f yk no_yaml_breaks no_top_defaults job_block code_lines lines_are job_text_is co_lines top_expected top_ok suites_expected suites_ok); PIN=$PIN"
check "test.yml suites job: shards 1 to n of one n, no fail-fast, the whole suite list unskippable, full history, the guard skip on every shard" bash -c "$SU_FNS; suites_ok '$T'"
check "suites job: uses the same pinned runner label as the srt jobs" bash -c "$(declare -f srt_labels job_block job_label) && [ -n \"\$(job_label '$T' suites)\" ] && [ \"\$(job_label '$T' suites)\" = \"\$(srt_labels '$T')\" ]"
check "suites job: accepted with another n used in both places" edit_accepted "$SU_FNS" suites_ok "$T" \
  -e 's/^        shard: \[1, 2, 3, 4, 5, 6, 7, 8\]$/        shard: [1, 2]/' -e 's|^\(          ARMATURE_SHARD: .*\)/8$|\1/2|'
SU_R='/^  suites:/,/^  commit-size:/'
su_refused() { check "suites job: refused with $1" edit_refused "$SU_FNS" suites_ok "$T" "$2"; }
su_shards() { su_refused "$1" "$SU_R"'s/^        shard: .*/        shard: '"$2"'/'; }
su_shards "a shard missing from the middle" '[1, 2, 4, 5, 6, 7, 8]'
su_shards "the last shard missing" '[1, 2, 3, 4, 5, 6, 7]'
su_shards "a shard past n" '[1, 2, 3, 4, 5, 6, 7, 8, 9]'
su_shards "a shard twice" '[1, 2, 2, 4, 5, 6, 7, 8]'
su_shards "shards counted from 0" '[0, 1, 2, 3, 4, 5, 6, 7]'
su_refused "a second n" "$SU_R"'s|/8$|/4|'
su_refused "no shard set" "$SU_R"'{/ARMATURE_SHARD:/d}'
su_refused "a matrix exclude" "$SU_R"'s/^        shard: .*/&\n        exclude: [{shard: 2}]/'
su_refused "fail-fast left at its default" "$SU_R"'{/fail-fast:/d}'
su_refused "fail-fast true" "$SU_R"'s/fail-fast: false/fail-fast: true/'
su_refused "an if: on the job" "$SU_R"'s/^    strategy:$/    if: false\n&/'
su_refused "an if: on the run step" "$SU_R"'s|^      - run: bash tests/run-all.sh$|&\n        if: false|'
su_refused "continue-on-error on the job" "$SU_R"'s/^    strategy:$/    continue-on-error: true\n&/'
su_refused "continue-on-error on the run step" "$SU_R"'s|^      - run: bash tests/run-all.sh$|&\n        continue-on-error: true|'
su_refused "needs:" "$SU_R"'s/^    strategy:$/    needs: commit-size\n&/'
su_refused "a shallow checkout" "$SU_R"'{/fetch-depth: 0/d}'
su_refused "the guard not skipped" "$SU_R"'{/ARMATURE_SKIP_GUARD:/d}'
su_refused "a skip taken from the matrix, so shards can differ" "$SU_R"'s/ARMATURE_SKIP_GUARD: "1"/ARMATURE_SKIP_GUARD: ${{ matrix.skip }}/'
su_refused "a second job running run-all.sh" 's|^      - run: bash tests/harness_guard_test.sh$|&\n      - run: bash tests/run-all.sh|'
su_refused "the job renamed away" 's/^  suites:$/  suite:/'
prop_su_shards() {
  local c n i k list
  seed_rng 20261222
  for c in $(seq 60); do
    n=$((RANDOM % 8 + 1)); list=(); for ((i = 1; i <= n; i++)); do list+=("$i"); done
    k=$((RANDOM % n))
    case $((RANDOM % 5)) in
      1) unset "list[$k]" ;;
      2) list+=($((RANDOM % 10))) ;;
      3) list[k]=$((RANDOM % 10)) ;;
      4) i=${list[0]}; list[0]=${list[k]}; list[k]=$i ;;
    esac
    i="${list[*]}"
    sed -e "s/^        shard: \[1, 2, 3, 4, 5, 6, 7, 8\]\$/        shard: [${i// /, }]/" -e "s|^\(          ARMATURE_SHARD: .*\)/8\$|\1/$n|" "$T" > "$Y/su.yml"
    if [ "$i" = "$(seq -s ' ' 1 "$n")" ]; then suites_ok "$Y/su.yml"; else status_is 1 suites_ok "$Y/su.yml" 2>/dev/null; fi || { echo "case=$c n=$n list=$i"; return 1; }
  done
}
check "property: over 60 generated shard lists the suites job is accepted only when they are exactly 1 to n" prop_su_shards
read -r SU_FIRST SU_LAST <<<"$(job_span "$T" suites)"
check "suites job: every seeded decoy or spelling at every line of the job is refused exactly when it changes what the job runs" eval '[ -n "$SU_FIRST" ] && [ "$SU_LAST" -gt "$SU_FIRST" ] && [ -z "$(decoy_sweep "$SU_FNS" suites_ok "$T" "$SU_FIRST" "$SU_LAST")" ]'

check "test.yml: what the shards skip still runs, the guard in the bash job, not skippable" bash -c "$GJ_FNS; guard_unskippable '$T'"
win_job_expected() {
  printf '%s\n' '  windows:' ${1:+"$1"} '    runs-on: windows-2025' '    timeout-minutes: 40' '    strategy:' '      fail-fast: false' '      matrix:' \
    '        ps: [pwsh, powershell]' '    env:' '      POWERSHELL_TELEMETRY_OPTOUT: "1"' '    steps:'
  co_lines '          persist-credentials: false'
  printf '%s\n' '      - name: PowerShell 7' "        if: matrix.ps == 'pwsh'" '        shell: pwsh' '        run: pwsh -File tests/install.tests.ps1' \
    '      - name: Windows PowerShell 5.1' "        if: matrix.ps == 'powershell'" '        shell: powershell' '        run: powershell -File tests/install.tests.ps1'
}
after_merge_if() { echo "    if: github.event_name != 'pull_request'"; }
windows_expected() { win_job_expected "$(after_merge_if)"; }
win_main_ok() { no_yaml_breaks "$1" && no_top_defaults "$1" && top_ok "$1" && job_text_is "$1" windows "$(windows_expected)"; }
win_pr_expected() {
  printf '%s\n' 'name: Installer Windows PR' 'on:' '  pull_request:' '    paths: [install.ps1, tests/install.tests.ps1]' 'permissions:' '  contents: read' \
    'concurrency:' '  group: ${{ github.workflow }}-${{ github.ref }}' '  cancel-in-progress: true' 'jobs:'
  win_job_expected ''
}
win_pr_ok() { no_yaml_breaks "$1" && lines_are "$(win_pr_expected)" < "$1"; }
WIN_FNS="$(declare -f yk no_yaml_breaks no_top_defaults job_block code_lines lines_are job_text_is co_lines top_expected top_ok win_job_expected after_merge_if windows_expected win_main_ok win_pr_expected win_pr_ok); PIN=$PIN"
check "test.yml windows job: PowerShell 7 and 5.1 each run under their own shell, side by side, neither skippable" bash -c "$WIN_FNS; win_main_ok '$T'"
check "installer-windows-pr.yml: PowerShell 7 and 5.1 each run under their own shell, side by side, neither skippable" bash -c "$WIN_FNS; win_pr_ok '$P'"
win_refused() { check "${1##*/} windows job: refused with $3" edit_refused "$WIN_FNS" "$2" "$1" "$4"; }
WIN_R='/^  windows:/,$'
for pair in "$T win_main_ok" "$P win_pr_ok"; do
  read -r f ok <<<"$pair"
  for edit in 'the 7 entry missing=s/ps: .*/ps: [powershell]/' 'the 5.1 entry missing=s/ps: .*/ps: [pwsh]/' \
    'an entry twice=s/ps: .*/ps: [pwsh, pwsh]/' 'a third entry=s/ps: .*/ps: [pwsh, powershell, pwsh]/' \
    'a matrix exclude=s/^        ps: .*/&\n        exclude: [{ps: powershell}]/' \
    'fail-fast left at its default=/fail-fast:/d' 'fail-fast true=s/fail-fast: false/fail-fast: true/' \
    "the 5.1 step skipped=s/if: matrix.ps == 'powershell'/if: false/" "both steps on one entry=s/== 'powershell'/== 'pwsh'/" \
    "the 7 step run for every entry=/if: matrix.ps == 'pwsh'/d" 'the 5.1 step gone=/name: Windows PowerShell 5.1/,$d' \
    '5.1 under the pwsh shell=s/shell: powershell$/shell: pwsh/' '5.1 started from pwsh=s/run: powershell -File/run: pwsh -c powershell -File/' \
    'continue-on-error on the job=s/^    strategy:$/    continue-on-error: true\n&/' 'needs:=s/^    strategy:$/    needs: bash\n&/'; do
    win_refused "$f" "$ok" "${edit%%=*}" "$WIN_R{${edit#*=}
}"
  done
done
win_refused "$T" win_main_ok "the job condition changed to never" "$WIN_R"'s/^    if: .*/    if: false/'
win_refused "$P" win_pr_ok "a job condition" 's/^  windows:$/&\n    if: false/'
win_refused "$P" win_pr_ok "a top-level defaults:" 's/^jobs:$/defaults: {run: {shell: bash}}\n&/'

bash_expected() {
  printf '%s\n' '  bash:' '    runs-on: ubuntu-24.04' '    timeout-minutes: 30' '    steps:'
  co_lines '          persist-credentials: false' '          fetch-depth: 0'
  echo '      - run: bash tests/harness_guard_test.sh'
  echo '      - run: bash template/.github/scripts/check-hidden-unicode.sh'
}
pwsh_expected() {
  printf '%s\n' '  pwsh:' '    runs-on: ubuntu-24.04' '    timeout-minutes: 15' '    env:' '      POWERSHELL_TELEMETRY_OPTOUT: "1"' '    steps:'
  co_lines '          persist-credentials: false'
  echo '      - run: pwsh -NoProfile -File tests/install.tests.ps1'
}
e2e_expected() {
  printf '%s\n' '  active-security-e2e:' '    runs-on: ubuntu-24.04' '    timeout-minutes: 20' '    steps:' "      - uses: actions/checkout@$PIN" '        with:' \
    '          persist-credentials: false' '      - name: Sandbox and scanners, with the project'"'"'s own setup script' \
    '        run: bash capabilities/active-security/project/.github/active-security/setup-ci.sh sandbox scanners' \
    '      - run: bash tests/active_security_e2e_test.sh' '        env:' '          ARMATURE_E2E_REQUIRED: "1"' \
    '      - name: Pentest VM egress rules, in network namespaces' '        run: |' '          sudo apt-get install -y -qq nftables' \
    '          sudo env ARMATURE_E2E_REQUIRED=1 bash tests/active_security_egress_test.sh'
}
macos_expected() {
  echo '  macos:'; after_merge_if
  printf '%s\n' '    runs-on: macos-15' '    timeout-minutes: 15' '    steps:'
  co_lines '          persist-credentials: false'
  printf '%s\n' '      - name: Unattended runner tests, under the bash and tools macOS ships' '        run: |' \
    '          export PATH="/bin:$PATH"' '          for t in autonomous autonomous_settings autonomous_check; do' \
    '            /bin/bash "tests/${t}_test.sh"' '          done'
}
rag_expected() {
  printf '%s\n' '  rag-python:' '    runs-on: ubuntu-latest' '    timeout-minutes: 10' '    steps:'
  co_lines '          persist-credentials: false'
  printf '%s\n' '      - run: pip install uv' '      - run: uv run --locked python -m unittest discover -s tests' '        working-directory: capabilities/rag'
}
jobs_expected() { echo 'jobs:'; }
test_parts() { echo top jobs bash suites cs e2e macos rag pwsh windows; }
parts_are() {
  local file=$1 why line part text want='' owner=()
  shift
  no_yaml_breaks "$file" || return 1
  while IFS= read -r text; do
    case $text in @*) part=${text#@} ;; *) want+=$text$'\n'; owner+=("$part") ;; esac
  done <<<"$(for part in "$@"; do echo "@$part"; "${part}_expected"; done)"
  why=$(lines_are "${want%$'\n'}" < "$file" 2>&1) && return 0
  echo "$why" >&2
  [[ $why =~ ^'first differing line '([0-9]+): ]] || return 1
  line=${BASH_REMATCH[1]}
  part=$(hint_part "$file" "$line" "$(sed -n "${line}p" <<<"$want")" "${owner[line - 1]:-$part}" "${owner[line > 1 ? line - 2 : 0]:-}")
  echo "a wanted change goes in ${part}_expected in tests/ci_test.sh" >&2
  echo "comment and blank lines outside run blocks are not counted in that line number" >&2
  return 1
}
hint_part() {
  local file=$1 line=$2 wanted=$3 here=$4 before=$5
  if [ -n "$before" ] && [ "$before" != "$here" ] && code_lines < "$file" | sed -n "$((line + 1)),\$p" | grep -qxF -- "$wanted"; then echo "$before"; else echo "$here"; fi
}
test_yml_ok() { parts_are "$1" $(test_parts); }
TY_FNS="$(declare -f no_yaml_breaks job_block code_lines lines_are job_text_is co_lines top_expected jobs_expected bash_expected suites_expected cs_expected e2e_expected macos_expected rag_expected pwsh_expected win_job_expected after_merge_if windows_expected test_parts parts_are hint_part test_yml_ok); PIN=$PIN"
for j in bash pwsh macos; do check "test.yml $j job: exactly its expected lines" bash -c "$TY_FNS; job_text_is '$T' $j \"\$(${j}_expected)\""; done
job_refused() { local job=$1 what=$2; shift 2; check "$job job: refused with $what" edit_refused "$TY_FNS" test_yml_ok "$T" "$@"; }
job_accepted() { local job=$1 what=$2; shift 2; check "$job job: accepted with $what" edit_accepted "$TY_FNS" test_yml_ok "$T" "$@"; }
for spec in 'bash suites 30 harness_guard_test' 'pwsh windows 15 install\.tests'; do
  read -r j next mins suite <<<"$spec"
  R="/^  $j:\$/,/^  $next:\$/"; run="^      - run: .*$suite\.[a-z0-9]*\$"
  for e in "a step added after the suite step=s/$run/&\n      - run: true/" \
    "a step before the suite step that overwrites the suite=s/$run/      - run: echo exit 0 > tests\/x.sh\n&/" \
    "the timeout line removed=/timeout-minutes:/d" "the persist-credentials line removed=/persist-credentials:/d" \
    "two lines in another order=/^    runs-on:/{N;s/\(.*\)\n\(.*\)/\2\n\1/}" \
    "another timeout=s/timeout-minutes: $mins/timeout-minutes: 1/" 'a quoted value=s/runs-on: \(.*\)$/runs-on: "\1"/' \
    'a quoted key=s/^    runs-on:/    "runs-on":/' 'a space before a colon=s/^    runs-on:/    runs-on :/' \
    'a tab before a colon=s/^    runs-on:/    runs-on\t:/' 'a tab after the step dash=s/^      - run:/      -\trun:/' \
    'two spaces after the step dash=s/^      - run:/      -  run:/' 'a trailing comment=s/^    runs-on: .*/& \o043 x/' \
    'the steps indented less=s/^      - /    - /;s/^        /      /' 'an input moved out of with:=s/^          persist-credentials:/        persist-credentials:/' \
    'the suite line folded into a block scalar=s/^\(      - run:\) \(.*\)$/\1 |\n          \2/' \
    'an escaped if: key on the suite step=s/'"$run"'/&\n        "i\\u0066": false/' \
    'a job-level env:=s/^    steps:$/    env:\n      BASH_ENV: x.sh\n&/' \
    'an env value holding an expression=s/^    steps:$/    env:\n      X: ${{ secrets.X }}\n&/' \
    'a step-level env:=s/'"$run"'/&\n        env:\n          BASH_ENV: x.sh/' \
    'a comment sign inside a quoted value over two lines=s/^    steps:$/    env:\n      X: "a\n      \o043 b"\n&/'; do
    job_refused "$j" "${e%%=*}" "$R{${e#*=}
}"
  done
  job_refused "$j" "the job twice" '$a\  '"$j"':\n    runs-on: x'
  job_refused "$j" "the job renamed away" "s/^  $j:\$/  ${j}x:/"
  job_refused "$j" "a top-level env:" 's/^jobs:$/env:\n  BASH_ENV: x.sh\n&/'
  job_accepted "$j" "comment and blank lines in the job" "$R"'{s/^    steps:$/\n  \o043 a\n    \o043 b\n&\n      \o043 c\n\n/}'
  for f in "a missing file=$Y/job.none" "an empty file=$Y/abs.empty" "an unreadable file (a directory)=$Y"; do
    check "$j job: refused with ${f%%=*}" eval 'status_is 1 test_yml_ok "${f#*=}" 2>/dev/null'
  done
done
MAC_R='/^  macos:$/,/^  rag-python:$/'
job_refused macos "the job condition removed" -e "$MAC_R"'{/^    if: /d}'
job_refused macos "the job condition changed to never" -e "$MAC_R"'s/^    if: .*/    if: false/'
job_refused macos "a moving label" -e 's/^    runs-on: macos-15$/    runs-on: macos-latest/'
job_refused macos "a suite dropped" -e 's/for t in autonomous autonomous_settings autonomous_check;/for t in autonomous autonomous_check;/'
job_refused macos "a loop that hides failures" -e 's|^            /bin/bash "tests/${t}_test.sh"$|\& \|\| true|'
ty_refused() { local what=$1; shift; check "test.yml: refused with $what" edit_refused "$TY_FNS" test_yml_ok "$T" "$@"; }
check "test.yml: the whole file is exactly its expected lines" bash -c "$TY_FNS; test_yml_ok '$T'"
for pair in 'bash suites' 'pwsh windows'; do
  read -r j next <<<"$pair"
  open="s/^  $j:\$/  lint:\\n    runs-on: x\\n    steps:\\n      - run: 'true\\n&/"
  ty_refused "the $j job inside a quoted value that a later job closes" -e "$open" -e "s/^  $next:\$/  docs:\\n    '\\n&/"
  ty_refused "the $j job inside a quoted value that a comment line closes" -e "$open" -e "s/^  $next:\$/  \\o043 '\\n&/"
done
ty_refused "an added job" 's/^  pwsh:$/  lint:\n    runs-on: x\n    steps:\n      - run: true\n&/'
for pair in 'active-security-e2e rag-python' 'rag-python pwsh'; do
  read -r j next <<<"$pair"
  ty_refused "the $j job removed" "/^  $j:\$/,/^  $next:\$/{/^  $next:\$/!d}"
  ty_refused "if: false on the $j job" "s/^  $j:\$/&\\n    if: false/"
done
ty_refused "two jobs in another order" '/^  rag-python:$/,/^  pwsh:$/{/^  pwsh:$/!{H;d}}; /^  windows:$/{x;s/^\n//;G;}'
ty_refused "a job-level permissions: on an unpinned job" 's/^  rag-python:$/&\n    "permissions": {contents: "write", checks: "write"}/'
ty_refused "a quoted pull_request key with a filter" 's/^  push:$/  "pull_request":\n    paths: [x]\n&/'
ty_refused "a pull_request key with a space before the colon" 's/^  push:$/  pull_request :\n    paths: [x]\n&/'
ty_refused "a pull_request filter hidden behind a quoted value over several lines" 's/^  pull_request:$/  workflow_call: {inputs: {a: {type: string, default: "\n  pull_request:\n  "}}}\n  "pull_request": {paths: [x]}/'
ty_why() { sed "$3" "$2" > "$Y/why.yml"; why=$("$1" "$Y/why.yml" 2>&1); [ $? -eq 1 ] && grep -q '^first differing line [0-9]*: ' <<<"$why" && grep -qx "a wanted change goes in $4 in tests/ci_test.sh" <<<"$why"; }
hint_only() { echo 'a wanted change goes in x in tests/ci_test.sh'; return 1; }
hint_passes() { printf 'first differing line 1: y\na wanted change goes in x in tests/ci_test.sh\n'; }
for f in hint_only hint_passes; do
  check "ty_why: refuses a validator such as $f" eval '! ty_why "$f" "$T" s/a/a/ x'
done
for e in 's/^name: .*/name: x/=top_expected' 's/^  contents: read$/  contents: write/=top_expected' 's/^jobs:$/jobs: {}/=jobs_expected' \
  's/timeout-minutes: 30/timeout-minutes: 1/=bash_expected' 's/fail-fast: false/fail-fast: true/=suites_expected' \
  's/No commit over/x/=cs_expected' 's/nftables/x/=e2e_expected' 's/pip install uv/true/=rag_expected' 's/-NoProfile/-x/=pwsh_expected' \
  '/^  windows:$/,$s/timeout-minutes: 40/timeout-minutes: 1/=windows_expected' '$a\    x: y=windows_expected' \
  's/^      - run: bash tests\/harness_guard_test\.sh$/&\n      - run: true/=bash_expected' 's/^  commit-size:$/    x: y\n&/=suites_expected' \
  's/^jobs:$/env: {A: b}\n&/=top_expected' 's/^  pwsh:$/  pwshx:/=pwsh_expected' '/^  pwsh:$/d=pwsh_expected'; do
  check "test.yml: a change for ${e##*=} names the first differing line and that function [${e%=*}]" ty_why test_yml_ok "$T" "${e%=*}" "${e##*=}"
done

sed "s/^name: .*/name: x/" "$T" > "$Y/why.yml"; why=$(test_yml_ok "$Y/why.yml" 2>&1)
check "test.yml: the hint says what the line number leaves out" grep -qx 'comment and blank lines outside run blocks are not counted in that line number' <<<"$why"

printf 'permissions:\n  contents: read\njobs:\n  a:\n    runs-on: x\n' > "$Y/ro.yml"
RO_FNS=:
check "read_only: accepts a top-level read-only block" read_only "$Y/ro.yml"
for e in 'a double-quoted permissions key=$a\    "permissions": {contents: "write", checks: "write"}' \
  "a single-quoted permissions key=\$a\\    'permissions': {contents: read}" 'an escaped permissions key=$a\    "per\\u006dissions": {contents: read}' \
  'a space before the colon of a permissions key=$a\    permissions : {contents: read}' 'a tab before the colon of a permissions key=$a\    permissions\t: {contents: read}' \
  'a double-quoted write=$a\      contents: "write"' "a single-quoted write=\$a\\      contents: 'write'" 'a quoted write-all=$a\    x: "write-all"'; do
  check "read_only: refuses ${e%%=*}" edit_refused "$RO_FNS" read_only "$Y/ro.yml" "${e#*=}"
done
for e in 'a second permissions key on a job=$a\    permissions:\n      contents: read' 'a second permissions key in flow form=$a\    x: {permissions: {}}' \
  'a ? permissions key=$a\    ? permissions\n    : {}' 'an escaped key with another name=$a\    "a\\x62": c' 'write access on the next line=s/^  contents: read$/&\n  issues:\n    write/' \
  'another scope beside contents=s/^  contents: read$/&\n  issues: read/' 'a scope in place of contents=s/^  contents: read$/  issues: read/' 'write-all=s/^permissions:$/permissions: write-all/' 'no permissions block=/^permissions:$/,/contents/d' 'a CR=s/runs-on: x/runs-on: x\r/' 'a second key with a capital=$a\    Permissions: {}'; do
  check "read_only: refuses ${e%%=*}" edit_refused "$RO_FNS" read_only "$Y/ro.yml" "${e#*=}"
done

BS='  - run: |\n          cargo x --base "$BASE" \\\n            --y\n          [[ "$A" =~ ^[0-9]$ ]] && { echo "{"; }\n\n          z: ["\n'
printf 'permissions:\n  contents: read\njobs:\n  a:\n    steps:\n    %b      - uses: a/b@%s\n' "$BS" "$H" > "$Y/run.yml"
check "read_only: accepts shell in a run block" read_only "$Y/run.yml"
check "actions_pinned: accepts shell in a run block" actions_pinned "$Y/run.yml"
for e in 'a value left open after the run block ends=$a\    x: [a,' 'a value left open below a line that ended the run block=$a\    x:\n          y: [a,' \
  'a run block inside an open quoted value=s/^    steps:$/    name: "a\n&/' \
  'a run block inside an open list=s/^    steps:$/    x: [\n&/' 'shell that is not in a block=s/- run: |$/- run: "a \\/'; do
  check "plain_yaml: refuses ${e%%=*}" edit_refused : plain_yaml "$Y/run.yml" "${e#*=}"
done
for e in 'a quote before the permissions block=1i\name: "x' 'a permissions block inside a quoted value=1i\name: "x\ny: z' \
  'an open quote before a comment mark=1i\name: "x \x23 y' 'a document start=1i---' 'a document end=$a...'; do
  check "read_only: refuses ${e%%=*}" edit_refused "$RO_FNS" read_only "$Y/ro.yml" "${e#*=}"
done
for e in 'name: ci \043 don'"'"'t' 'branches: ["main"] \043 it'"'"'s'; do
  { printf '%b\n' "$e"; cat "$Y/ro.yml"; } > "$Y/trail.yml"
  check "read_only: accepts an odd quote in a trailing comment after ${e%%:*}" read_only "$Y/trail.yml"
done
says() { local why; printf '%b' "$4" > "$Y/says.yml"; why=$("$1" "$Y/says.yml" 2>&1) && return 1; [[ $why == *"says.yml:$2$3"*"; accepted: "*"$5"* && $why != *$'\e'* ]] || { printf 'got: %q\n' "$why"; return 1; }; }
D=$(printf 'b%.0s' {1..64})
OKP="permissions:\n  contents: read\n"
for v in "plain_yaml|2: |a line break|LF line endings|a\nb\r\n" \
  "plain_yaml|1: |a NUL byte|plain UTF-8 text|\000\n" \
  "plain_yaml|2: |a ? key|key: value on one line|a: b\n? c\n" \
  "plain_yaml|1: |an escape|the character itself|a: \\\\x41\n" \
  "plain_yaml|1: |an escaped key|a bare key|\"a\\\\\\\\tb\": c\n" \
  "plain_yaml|1: |a document marker|one document without them|--- \n" \
  "plain_yaml|2: |a tag|the value without one|a: b\nc: !d \033\n" \
  "plain_yaml|1: |a quoted value|closed on one line|a: [\033\n" \
  "actions_pinned|1: |a line holding uses|owner/repo@<40 hex> on its own line|uses: a/b@v4 \033\n" \
  "actions_pinned| |no uses:|at least one uses:|a: b\n" \
  "actions_pinned|2: |a uses: value|the whole value on one line|  - uses: a/b@$H\n      more\n" \
  "actions_pinned|3: |a container: value|the whole value on one line|  - uses: a/b@$H\n    container: n@sha256:$D\n      more\n" \
  "actions_pinned|3: |an image: value|the whole value on one line|  - uses: a/b@$H\n    image: n@sha256:$D\n      more\n" \
  "actions_pinned|2: |an alias as a key|the key written out|  - uses: a/b@$H\n*k : x\n" \
  "actions_pinned|3: |a container or service that is not|key: value lines below|  - uses: a/b@$H\n    container:\n      node\n" \
  "actions_pinned|3: |a service that is not|the name and a colon alone|  - uses: a/b@$H\n    services:\n      db: x\n" \
  "actions_pinned|2: |a services: value|services: alone|  - uses: a/b@$H\n    services: x\n" \
  "actions_pinned|2: |an image not pinned|name@sha256:<64 hex> unquoted|  - uses: a/b@$H\n    image: node\n" \
  "actions_pinned|2: |a merge or expression key|the keys written out|  - uses: a/b@$H\n    <<: x\n" \
  "read_only|1: |a quote|closed on its line|a: b'c\n$OKP" \
  "read_only|3: |a second mention|one mention|${OKP}x: permissions\n" \
  "read_only|3: |the permissions block holds|nothing else in the block|${OKP}  issues: read\n" \
  "read_only|2: |the permissions block is not|two spaces and contents: read|permissions:\n  issues: read\n" \
  "read_only|3: |write access|read access only|${OKP}x: write\n" \
  "read_only| |no top-level permissions|a top-level permissions: block|a: b\n" \
  "plain_yaml|4: |a quoted value|closed on one line|- run: |\n    echo\n    [\nb: [\n"; do
  IFS='|' read -r rule at words form text <<<"$v"
  check "$rule says where and why: $words" says "$rule" "$at" "$words" "$text" "$form"
done

plain_file() { [ -f "$1" ] && [ ! -L "$1" ]; }
printf 'on:\n  push:\n    branches: ["main"]\n\043 it'"'"'s "odd\npermissions:\n  contents: read\njobs:\n  a:\n    strategy:\n      matrix:\n        node: [ '"'"'18'"'"', "20", 22, "a \043 ] {b" ]\n    \043 x: [ "\n    steps:\n      \043 - name: "open\n      - uses: a/b@%s\n' "$H" > "$Y/plain.yml"
check "read_only: accepts lists of quoted items and comments that hold quotes" read_only "$Y/plain.yml"
check "actions_pinned: accepts lists of quoted items and comments that hold quotes" actions_pinned "$Y/plain.yml"
for e in 'a quoted list left open=    x: ["a",\n' 'a quoted item left open=    x: ["a]\n    y: "]' 'an item with two quotes=    x: ['"'"'a'"'"''"'"'b'"'"']' 'a key in a quoted list=    x: ["a": b]' 'a quoted item then more text=    x: ["a" b]' \
  'a list left open after a comment=    x: [a, \043 "]"' 'a nested quoted list=    x: [["a"]]' 'a quoted list with uses=    x: ["uses"]' 'a quoted key=    "x": a' 'a comment holding uses=  \043 "uses"'; do
  { cat "$Y/plain.yml"; printf '%b\n' "${e#*=}"; } > "$Y/bad.yml"
  check "actions_pinned: still refuses ${e%%=*}" eval '! actions_pinned "$Y/bad.yml" 2>/dev/null'
done
for f in plain_yaml actions_pinned read_only; do
  check "$f: fails when the text outside run blocks cannot be read" eval '! (awk() { return 2; }; "$f" "$Y/plain.yml" 2>/dev/null)'
done
odd="$Y/"$'bad\e.yml'; printf 'permissions:\n  issues: read\n' > "$odd"; why=$(read_only "$odd" 2>&1)
check "read_only: prints the file name escaped" eval '[[ $why == *bad* && $why != *$'"'"'\e'"'"'* ]]'
in_plain() { { cat "$Y/plain.yml"; printf '%b\n' "${1//@D@/$D}"; } | sed "s/@H@/$H/g" > "$Y/$2.yml"; }
for v in '    runs-on: ubuntu-latest \043 note: "fast" runner' '      - uses: a/b@@H@ \043 tag: "v4" pinned' 'branches: ["main"] \043 was: "master" before' \
  '    container: n/x@sha256:@D@ \043 tag: "v" x' "    runs-on: x \043 note: 'fast'" "      - uses: a/b@@H@ \043 tag: 'v4'" "branches: ['main'] \043 was: 'master'" \
  "    container: n/x@sha256:@D@ \043 tag: 'v'" 'x: y \043 a: "' "x: y \043 a: '" 'x: y \043 a: [' 'x: y \043 a: {' 'x: y \043 a: !t' 'x: y \043 see "a\\\\b": c' 'x: y \043 why: "a", ? b' \
  'x: y \043 "\\\\x41"' '    services: \043 a: "b"' '    container: \043 a: [\n      image: n@sha256:@D@' '      - ${{ x }} \043 note: y' '      - ${{ x }}:80 \043 note: y' \
  '      - "Build ${{ x }}: done"' "      - 'Build \${{ x }}: done'" '      - &a "${{ x }}: y" \043 a: "b"' \
  '      - uses: a/b@@H@\t\043 v4' '    - run: | \043 note: "fast" runner\n          [ -n "$x" ] && echo "{"' '    - run: >- \043 it'"'"'s\n          image: node'; do
  in_plain "$v" ok
  check "comments: accepts $v" eval 'actions_pinned "$Y/ok.yml" comment && read_only "$Y/ok.yml"'
done
for v in 'a quote left open before a comment mark=x: "a \043\n    image: node' 'a comment mark in a quoted list item=    x: ["a \043 b", image: node]' \
  'a comment mark with no blank=    x: y\043: !t z' 'a digest with no blank before the mark=    container: n@sha256:@D@\043 x' 'a comment mark in an expression=    x: {a: ${{ '"'"'b \043'"'"' }}, image: node}' \
  'a value that goes on after a comment=    image: n@sha256:@D@ \043 a: "b"\n      more' 'an image beside a commented block header=    - run: | \043 a: "b"\n          x\n      image: node' \
  'an image left of a commented block header=    - run: | \043 a: "b"\n          x\n    image: node' 'a block header with no blank before the mark=    - run: |\043 x\n          [ -n "$x" ] && echo' \
  'a commented block header inside an open quote=    x: "a\n    - run: | \043 b\n          image: node' 'a form feed in an anchor before an open quote=    x: &a\fb "y' \
  'a vertical tab in an anchor before an open quote=    x: &a\vb "y' 'a comment mark after an anchor in a list=    x: [&a,"b \043 c", d]' 'a comment mark after a list used as a key=    x: {[a]:"b \043 c"}' \
  'an image after an apostrophe=    x: it'"'"'s \043 "\n    image: node' 'an action after a comment=    x: y \043 a: "\n      - uses: a/b@v4' 'text after a quoted item=      - "a" ${{ x }}: y' \
  'a quoted key with an expression=      - "${{ x }}": y'; do
  in_plain "${v#*=}" bad
  check "comments: still refuses ${v%%=*}" eval '! actions_pinned "$Y/bad.yml" comment 2>/dev/null'
done
in_plain '      - uses: a/b@@H@\t\043 v4' bad
check "comments: still refuses a tab comment on an action without the comment argument" eval '! actions_pinned "$Y/bad.yml" 2>/dev/null'
in_plain '      - uses: a/b@@H@\t' bad
check "comments: still refuses a tab alone after an action" eval '! actions_pinned "$Y/bad.yml" comment 2>/dev/null'
in_plain '    x: y \043 a: "b"\n    permissions: {}' bad
check "comments: still refuses a second permissions key below one" eval '! read_only "$Y/bad.yml" 2>/dev/null'
cat > "$Y/every.yml" <<'EOF'
name: ci
on:
  push:
    branches: ["main", 'dev']
permissions:
  contents: read
env: {A: b}
jobs:
  a:
    runs-on: ubuntu-latest
    strategy:
      matrix:
        node: [18, "20"]
    container:
      image: n/x@sha256:@D@
    services:
      db:
        image: postgres@sha256:@D@
        ports: [5432]
    steps:
      - uses: a/b@@H@
        with:
          x: ${{ env.A }}
      - "Build ${{ env.A }}: done"
      - name: "Build ${{ env.A }}: done"
        run: |
          [ -n "$x" ] && echo "{ @M@ x"
      - run: echo "done"
  b:
    container: n/x@sha256:@D@
EOF
sed -i "s/@H@/$H/; s/@D@/$D/; s/@M@/\\o043/" "$Y/every.yml"
sweep_bg() { { "${@:2}" > "$Y/sweep.$1"; echo $? > "$Y/sweep.$1.rc"; } & }
sweep_ok() { wait "$2" 2>/dev/null; [ "$(cat "$Y/sweep.$1.rc" 2>/dev/null)" = 0 ] && [ -f "$Y/sweep.$1" ] && [ ! -s "$Y/sweep.$1" ]; }
sweep_bg word prop_uses_word; word_check=$!
ATS=(end above)
position_case() {
  local form=$1 i=$2 at=$3 scratch=$4 copy=("${lines[@]}") line=${lines[$2]} got=0 want=1
  if [ "$at" = end ]; then copy[i]+=$form; else copy=("${lines[@]:0:i}" "${line%%[! ]*}${form#"${form%%[!$' \t']*}"}" "${lines[@]:i}"); fi
  printf '%s\n' "${copy[@]}" > "$scratch"
  [[ $form != *permissions* || ( $at = end && $line == permissions: ) ]] || want=0
  [[ $form != *uses* || ( $at = end && $line == *' uses: '* ) ]] || want=0
  actions_pinned "$scratch" comment 2>/dev/null && read_only "$scratch" 2>/dev/null && got=1
  [ $got = $want ] || printf 'want=%s %s line %s: %q\n' $want "$at" $((i+1)) "$line$form"
}
position_group() {
  local group=$1 form i at n=0 ran=''; shift
  for form; do
    for i in "${!lines[@]}"; do
      for at in "${ATS[@]}"; do
        (( n++ % 4 == group )) || continue
        position_case "$form" "$i" "$at" "$Y/at.$group.yml"; ran+="$((n-1))"$'\n'
      done
    done
  done
  printf %s "$ran" > "$Y/ran.$group"
}
distinct() { printf '%s\0' "$@" | sort -zu | tr -dc '\0' | wc -c; }
positions_ok() {
  local lines g p=() n bad=0 size=$2
  mapfile -t lines < "$1"; shift 2
  n=$(($(distinct "$@") * ${#lines[@]} * $(distinct "${ATS[@]}")))
  [ "$n" = "$size" ] || { echo "the table has $n cases, not the $size expected"; return 1; }
  for g in 0 1 2 3; do
    rm -f "$Y/sweep.at$g" "$Y/sweep.at$g.rc" "$Y/ran.$g"
    sweep_bg "at$g" position_group "$g" "$@"; p[g]=$!
  done
  for g in 0 1 2 3; do
    sweep_ok "at$g" "${p[g]}" || { bad=1; cat "$Y/sweep.at$g"; echo "group $g did not end clean"; }
  done
  [ "$n" -gt 0 ] && cmp -s <(cat "$Y"/ran.[0-3] 2>/dev/null | sort -n) <(seq 0 $((n-1))) || { bad=1; echo "the $n cases did not each run once"; }
  [ $bad = 0 ]
}
M=$'\043'
POS_FORMS=(" $M plain" " $M note: \"fast\" runner" " $M was: 'write'" " $M was: \"write\" before" " $M it's" " $M a: \"" " $M [ ? \\x41" " $M { !t \"a\\\\b\": c" "  $M image: node" " $M run: |" " $M \${{ x }}: y" $'\t'"$M 'x'" " $M permissions" " $M uses: a/b@v4")
every_position() { positions_ok "$Y/every.yml" 840 "${POS_FORMS[@]}"; }
check "comments: every form at every line of a valid workflow is accepted, but for the listed positions" every_position
printf 'permissions:\n  contents: read\njobs:\n  a:\n    steps:\n      - uses: a/b@%s\n' "$H" > "$Y/small.yml"
PF=(' \043 one' ' \043 two'); PF=("${PF[@]//\\043/$'\043'}")
faulty() { ( positions_ok "$Y/small.yml" 24 "${PF[@]}" >/dev/null; eval "real_$(declare -f position_group)"; eval "position_group() { $1; }"; positions_ok "$Y/small.yml" 24 "${PF[@]}" >/dev/null ); }
check "positions_ok: true for a small table with every case as expected" positions_ok "$Y/small.yml" 24 "${PF[@]}"
why=$(positions_ok "$Y/small.yml" 36 "${PF[@]}" ' plain'); rc=$?
check "positions_ok: a wrong case fails and names its form and line" eval '[[ $rc = 1 && $why == *"want=1 end line 1: "*plain* ]]'
check "positions_ok: true through the wrapper when a group is unchanged" faulty 'real_position_group "$@"'
check "positions_ok: false when a group is killed" eval '! faulty "[ \$1 != 2 ] || kill -9 \$BASHPID; real_position_group \"\$@\""'
check "positions_ok: false when a group writes no result" eval '! faulty "[ \$1 = 2 ] || real_position_group \"\$@\""'
check "positions_ok: false when a group leaves cases out" eval '! faulty "[ \$1 != 1 ] || set -- \"\${@:1:\$#-1}\"; real_position_group \"\$@\""'
check "positions_ok: false when a group runs the cases of another group" eval '! faulty "[ \$1 != 1 ] || eval \"\$(declare -f real_position_group | sed \"s/== group/== 0/\")\"; real_position_group \"\$@\""'
check "positions_ok: false for a table with no case" eval '! positions_ok /dev/null 0 "${PF[@]}" >/dev/null'
short_table() { local why; why=$("$@") && return 1; [[ $why == *" cases, not the "* ]] || { echo "$why"; return 1; }; }
check "comment table: a shortened form list fails on its size" eval '( POS_FORMS=("${POS_FORMS[@]:1}"); short_table every_position )'
check "comment table: a shortened position list fails on its size" eval '( ATS=(end); short_table every_position )'
check "comment table: a form that is a copy of another fails on its size" eval '( POS_FORMS[1]=${POS_FORMS[0]}; short_table every_position )'
check "comment table: a position that is a copy of another fails on its size" eval '( ATS=(end end); short_table every_position )'
RP="permissions:\n  contents: read"
for v in "permissions: \043 a \"b\"\n  contents: read \043 c \"d\"" "permissions: \043 'b'\n  contents: read  \043 'd'" "permissions: \043 it's\n  contents: read \043 \"" \
  "permissions: \043 permissions\n  contents: read" "x: y \043 a \"\n$RP" "on:\n  - run: |\n      echo \"a \043 b\" \043 don't\n$RP"; do
  printf '%b\n' "$v" > "$Y/perm.yml"
  check "read_only: accepts ${v//\\n/ / }" read_only "$Y/perm.yml"
done
for v in "permissions: \043 a\n  contents: write \043 b" "permissions: \043 a\n  contents: read \043 b\n  issues: read" "permissions: read-all \043 a\n  contents: read" \
  "permissions: \043 a\n  contents: read \043 permissions" "$RP\nx: {permissions: {}} \043 a" "permissions:\043 a\n  contents: read" "permissions:\n  contents: read\043 a" "$RP \n" \
  "$RP\nx: write \043 a" "on:\n  - run: |\n      a=it's \043 x\n$RP"; do
  printf '%b\n' "$v" > "$Y/perm.yml"
  check "read_only: still refuses ${v//\\n/ / }" eval '! read_only "$Y/perm.yml" 2>/dev/null'
done
kept() { local got in=${1//@/$'\043'} want=${2-$1}; printf '%s\n' "$in" > "$Y/kept.yml"; got=$(outside_block_text "$Y/kept.yml") && [ "$got" = "${want//@/$'\043'}" ] || { printf 'got: %q\n' "$got"; return 1; }; }
for v in 'a: "x @ y"' "a: 'x @ y'" "a: 'it''s @ y'" 'a: "x\" @ y"' '- "x @ y"' 'a: ["x @ y", '"'"'z @'"'"']' 'a: [b, "x @ y"]' 'a: {b: "x @ y"}' 'a: {"b":"x @ y"}' 'a: &k "x @ y"' 'a: "x @ y' 'a: x@y' '"a @ b": c' 'a: ${{ '"'"'b @ c'"'"' }}'; do
  check "comments: kept whole, $v" kept "$v"
done
for v in 'a: b  @ c: "d"|a: b' 'a: it'"'"'s @ "|a: it'"'"'s' 'a: "x @ y" @ z|a: "x @ y"' '- [a] @ b|- [a]' 'a: b" @ c|a: b"'; do
  check "comments: removed from ${v%|*}" kept "${v%|*}" "${v##*|}"
done
image_case() { printf 'jobs:\n  a:\n    steps:\n      - uses: a/b@%s\n%b\n' "$H" "${1//@D@/$D}" > "$Y/image.yml"; }
for v in 'short container=    container: ghcr.io:443/o/i:1.2@sha256:@D@' 'long container=    container:\n      \043 note\n      image: node@sha256:@D@ \043 v1\n      env:\n        A: b' \
  'a service=    services:\n      db:\n        image: postgres@sha256:@D@\n        ports: [5432]\n    x: y' 'an empty container=    container:\n    x: y' 'image in run text=    x:\n      - run: |\n          image: nginx\n          container: x' 'blanks after a bare container:=    container:  \n      image: node@sha256:@D@' 'blanks after bare services:=    services: \n      db:  \n        image: node@sha256:@D@' \
  'block text that looks like images=    with:\n      script: |\n        image: nginx\n        x: [\n      list:\n        - k: >-\n            container: y' 'a port mapping with an expression=    x:\n      - ${{ env.P }}:80' 'a tag list with an expression=    with:\n      tags: a/b:1, ${{ env.I }}:latest' 'an expression before a colon in a value=    run: echo ${{ x }}: y\n    name: ${{ x }}: y' \
  'an alias-like word after a comma in a value=    with:\n      tags: a, *x:latest, <<:y' 'other keys=    name: build the image\n    docker-image: x\n    imagex: y'; do
  image_case "${v#*=}"; check "images: accepts ${v%%=*}" actions_pinned "$Y/image.yml" comment
done
for v in 'a tag alone=    container: node:20' 'no digest in the long form=    container:\n      image: node' 'a service tag=    services:\n      db:\n        image: postgres:16' \
  'a short digest=    container: node@sha256:abc' 'a long digest=    container: node@sha256:@D@0' 'text after the digest=    container: node@sha256:@D@ x' 'two digests=    container: a@sha256:@D@@sha256:@D@' \
  'an expression=    container: ${{ matrix.image }}' 'an expression with a digest=    container: ${{ x }}@sha256:@D@' 'a quoted value=    container: "node" \043 @sha256:@D@' 'an alias=    container: *img' 'an alias as the key=    k: &k image\n    *k : nginx' \
  'a flow container=    container: {image: node@sha256:@D@}' 'a flow key after a comma=    x: {a: b, image: node}' 'a flow container tag=    container: { image: node }' 'a flow service=    services: {db: {image: x}}' 'a flow service map=    services:\n      db: {image: x}' \
  'services from an expression=    services: ${{ fromJSON(x) }}' 'a service from an expression=    services:\n      db: ${{ fromJSON(x) }}' 'a service from an alias=    services:\n      db: *svc' 'a service on the next line=    services:\n      db:\n        ${{ x }}' \
  'services on the next line=    services:\n      ${{ x }}' 'a container on the next line=    container:\n      node' 'an image on the next line=      image:\n        node' 'an image as a block=      image: >-\n        node' \
  'a later service after a services: env name=    services:\n      cache:\n        image: redis@sha256:@D@\n        env:\n          services:\n      db: nginx:latest' \
  'a later service after services: in block text=    services:\n      cache:\n        image: redis@sha256:@D@\n        env:\n          X: |\n            services:\n      db: ${{ fromJSON(x) }}' \
  'a service under a job named services=  services:\n    services:\n      db: nginx:latest' 'a merge key under a container=    container:\n      image: node@sha256:@D@\n      <<: ${{ x }}' \
  'an expression key under a service=    services:\n      db:\n        image: node@sha256:@D@\n        ${{ insert }}: ${{ x }}' 'a flow expression key=    x: {${{ insert }}: y}' \
  'a part expression key first in a container=    container:\n      ima${{ '"'"'ge'"'"' }}: node:20' 'a part expression key later in a container=    container:\n      image: node@sha256:@D@\n      ${{ '"'"'im'"'"' }}age: node:20' \
  'a part expression key first in a service=    services:\n      db:\n        ima${{ '"'"'ge'"'"' }}: node:20' 'a part expression key later in a service=    services:\n      db:\n        image: node@sha256:@D@\n        ${{ '"'"'im'"'"' }}age: node:20' \
  'two expressions in a key=    x:\n      ${{ '"'"'im'"'"' }}${{ "age" }}: y' 'text round an expression with blanks=    x:\n      a ${{ format('"'"'x y'"'"') }} b : y' 'a colon inside a key expression=    x:\n      ${{ '"'"'a: '"'"' }}ge: y' \
  'an expression key in a list item=    x:\n      - ${{ y }}:\n          z: 1' 'a part expression key in a flow map=    x: {ima${{ y }}: z}' 'a part expression key in a flow list=    x: [a, b${{ y }}: z]' 'a merge key in a flow map=    x: {a: b, <<: c}' 'an alias key in a flow map=    x: {a: b, *k : c}' \
  'an image that goes on=      image: node@sha256:@D@\n        more' 'a short container that goes on=    container: node@sha256:@D@\n      more' 'a capital key=    Container: node' 'a space before the colon=      image : node@sha256:@D@' 'a docker action=      - uses: docker://alpine:3' 'a docker action with a digest=      - uses: docker://alpine@sha256:@D@'; do
  image_case "${v#*=}"; check "images: refuses ${v%%=*}" eval '! actions_pinned "$Y/image.yml" comment 2>/dev/null'
done
image_case '    container: node'
check "images: the refusal names the line and the accepted form" eval '[[ $(actions_pinned "$Y/image.yml" 2>&1) == *"image.yml:5: "*"; accepted: "*"@sha256:"* ]]'
hidden_key() { image_case "$1"; plain_yaml "$Y/image.yml" && [[ $(actions_pinned "$Y/image.yml" comment 2>&1) == *"image.yml:5: $2"* ]]; }
for v in '["a]", *k : c]' '["[", *k : c]' "['}', *k : c]" '["{x}", "b", *k : c]' '["a]b", &n *k : c]'; do
  check "images: an alias key after a quoted bracket is refused: $v" hidden_key "    x: $v" 'an alias as a key'
done
for v in '["a]", <<: c]' "['{', <<: c]"; do
  check "images: a merge key after a quoted bracket is refused: $v" hidden_key "    x: $v" 'a merge or expression key'
done
image_case '    x: ["a]", "*b : c", "<<: d", e]'
check "images: quoted items holding brackets and key-like text stay accepted" actions_pinned "$Y/image.yml" comment
image_case '    x: ["a]", "c, *k : d"]'
check "images: alias text inside a quoted item after a quoted bracket is accepted" actions_pinned "$Y/image.yml" comment
check "images: an apostrophe before alias text in a list is still refused" hidden_key "    run: echo [it's, *k : c]" 'an alias as a key'
quoted=$(printf '"b%d", ' {1..20}; printf "'c%d', " {1..20})
for v in "[$quoted d]" "[$quoted*k : c]"; do
  image_case "    x: $v"
  timeout 20 bash -c 'actions_pinned "$1" comment' _ "$Y/image.yml" 2>/dev/null; rc=$?
  want=0; [[ $v != *'*k'* ]] || want=1
  check "images: a list of 40 quoted items is decided in time, verdict $want" test "$rc" = "$want"
done
prop_images() {
  local c i n want got yes=0 no=0 key ref rows where
  seed_rng 20261226
  for c in $(seq 80); do
    rows=('jobs:'); want=1; n=$((RANDOM % 3 + 1))
    for ((i = 0; i < n; i++)); do
      pick "@sha256:$D" "@sha256:$D" "@sha256:$D" "@sha256:$D" "@sha256:$D" "@sha256:${D:1}" "@sha256:${D}b" "@sha1:$H" ':1.2' '' "@sha256:$D-x"; ref=$PICK
      [ "$ref" = "@sha256:$D" ] || want=0
      pick node ghcr.io/o/i registry:5000/i:2 node node '${{ x }}' '*a' '"node"'; key=$PICK
      case $key in '$'*|'*'*|'"'*) want=0 ;; esac
      ref="$key$ref"
      pick short long service; where=$PICK
      case $where in
        short) rows+=("  j$i:" "    container: $ref") ;;
        long) rows+=("  j$i:" "    container:" "      image: $ref") ;;
        service)
          pick '' $'        env:\n          services:' $'        env:\n          X: |\n            services:' '        ports: [1]'
          rows+=("  j$i:" "    services:" "      db:" "        image: node@sha256:$D" "$PICK")
          pick "      db2:"$'\n'"        image: $ref" "      db2:"$'\n'"        image: $ref" "      db2: nginx:latest"; [[ $PICK != *latest ]] || want=0
          rows+=("$PICK") ;;
      esac
      pick '' "      - uses: a/b@$H" '# image: x'; rows+=("    steps:" "      - uses: a/b@$H" "$PICK")
    done
    for i in "${!rows[@]}"; do
      [[ ${rows[i]} == *'|' || ${rows[i]} == *uses:* ]] || { pick_comment; rows[i]+=$PICK; }
    done
    printf '%s\n' "${rows[@]}" > "$Y/image.gen"
    got=0; actions_pinned "$Y/image.gen" 2>/dev/null && got=1
    [ "$got" = "$want" ] || { echo "case=$c want=$want got=$got"; cat "$Y/image.gen"; return 1; }
    if [ "$got" = 1 ]; then yes=$((yes+1)); else no=$((no+1)); fi
  done
  [ "$yes" -gt 0 ] && [ "$no" -gt 0 ]
}
check "property: over 80 generated workflows with container images, actions_pinned is true only when every image ends in a full digest" prop_images

OWN_WORKFLOWS=(test.yml installer-windows-pr.yml secrets.yml)
own_workflows_listed() {
  local dir=$1 templates=${2:-$ROOT/template/.github/workflows} f name
  [ ! -L "$dir" ] || { refused "$dir" 'the folder is a link; accepted: a real folder'; return 1; }
  for name in "${OWN_WORKFLOWS[@]}"; do
    plain_file "$dir/$name" || { refused "$dir/$name" 'a listed workflow is missing or is not a regular file; accepted: the file itself'; return 1; }
  done
  find "$dir" -mindepth 1 -maxdepth 1 -print0 > "$Y/found" || { refused "$dir" 'the folder cannot be listed; accepted: a readable folder'; return 1; }
  while IFS= read -r -d '' f; do
    name=${f##*/}
    [[ " ${OWN_WORKFLOWS[*]} " != *" $name "* ]] || continue
    plain_file "$f" && plain_file "$templates/$name" && cmp -s "$f" "$templates/$name" ||
      { refused "$f" 'not listed and not an exact copy of a template workflow; accepted: a listed name or that exact copy'; return 1; }
  done < "$Y/found"
}
template_workflows_listed() {
  [ "$(LC_ALL=C ls -A "$1")" = $'check.yml\nci.yml' ] && plain_file "$1/check.yml" && plain_file "$1/ci.yml" ||
    { refused "$1" 'other workflows than listed; accepted: the regular files check.yml and ci.yml'; return 1; }
}
check_grants_expected() { printf '%s\n' 'permissions:' '  contents: read' '    permissions:' '      actions: read'; }
check_grants() { code_lines < "$1" | awk '{ n = match($0, /[^ ]/) - 1 } on && n > at { print; next } { on = 0 } tolower($0) ~ /permissions/ { on = 1; at = n; print }'; }
check_grants_ok() { plain_yaml "$1" && [ "$(check_grants "$1")" = "$(check_grants_expected)" ] && absent -E ':[ \t]*["\047]?write' "$1"; }
installed_read_only() { if [ "$1" = "$ROOT/template/.github/workflows/check.yml" ]; then check_grants_ok "$1"; else read_only "$1"; fi; }
each_workflow() {
  local verdict=$1 root f n link; shift
  for root; do
    link=$(find "$root" -type l -print -quit) && [ -z "$link" ] || { printf 'link or unreadable root, accepted: plain files and folders: %q %q\n' "$root" "$link"; return 1; }
    find "$root" -path '*/.github/workflows/*' ! -type d -print0 > "$Y/found" || return 1
    n=0
    while IFS= read -r -d '' f; do "$verdict" "$f" || { printf 'refused: %q\n' "$f"; return 1; }; n=$((n+1)); done < "$Y/found"
    [ "$n" -gt 0 ] || { printf 'no workflow, accepted: at least one under .github/workflows/: %q\n' "$root"; return 1; }
  done
}
pinned_with_comment() { actions_pinned "$1" comment; }
IW=("$ROOT/template" "$ROOT/capabilities")
check ".github/workflows/ holds the three listed workflows, and any other entry is an exact template copy" own_workflows_listed "$ROOT/.github/workflows"
for e in extra.yml .hidden.yml other.yaml notes; do
  rm -rf "$Y/own"; cp -R "$ROOT/.github/workflows" "$Y/own"; : > "$Y/own/$e"
  check "workflow names: refused with $e added" eval '! own_workflows_listed "$Y/own"'
done
rm -rf "$Y/own"; cp -R "$ROOT/.github/workflows" "$Y/own"; rm "$Y/own/test.yml"
check "workflow names: refused with a listed workflow gone" eval '! own_workflows_listed "$Y/own"'
TW="$ROOT/template/.github/workflows"
own_copy() { rm -rf "$Y/own"; cp -R "$ROOT/.github/workflows" "$Y/own"; rm -f "$Y/own/check.yml" "$Y/own/ci.yml"; }
for e in check.yml ci.yml; do
  own_copy; cp "$TW/$e" "$Y/own/$e"
  check "workflow names: an exact copy of the template's $e is allowed" own_workflows_listed "$Y/own"
  printf 'x' | dd of="$Y/own/$e" bs=1 seek=0 conv=notrunc status=none
  check "workflow names: refused with one byte of $e changed" eval '! own_workflows_listed "$Y/own" 2>/dev/null'
  own_copy; cp "$TW/$e" "$Y/own/other.yml"
  check "workflow names: refused with a copy of $e under another name" eval '! own_workflows_listed "$Y/own" 2>/dev/null'
  own_copy; ln -s "$TW/$e" "$Y/own/$e"
  check "workflow names: refused with a link to the template's $e" eval '! own_workflows_listed "$Y/own" 2>/dev/null'
  own_copy; mkdir "$Y/own/$e"
  check "workflow names: refused with a folder named $e" eval '! own_workflows_listed "$Y/own" 2>/dev/null'
done
own_copy; cp "$TW/check.yml" "$TW/ci.yml" "$Y/own/"
check "workflow names: both template copies together are allowed" own_workflows_listed "$Y/own"
own_copy; cp "$TW/check.yml" "$Y/own/"; mkdir -p "$Y/tw"; cp "$TW/ci.yml" "$Y/tw/"
check "workflow names: refused with a file the template has no workflow for" eval '! own_workflows_listed "$Y/own" "$Y/tw" 2>/dev/null'
ln -s "$TW/check.yml" "$Y/tw/check.yml"
check "workflow names: refused when the template's copy is a link" eval '! own_workflows_listed "$Y/own" "$Y/tw" 2>/dev/null'
own_copy; rm "$Y/own/installer-windows-pr.yml"
check "workflow names: refused with installer-windows-pr.yml gone" eval '! own_workflows_listed "$Y/own" 2>/dev/null'
own_copy; mkfifo "$Y/own/extra.yml"
check "workflow names: refused with a named pipe added" eval '! own_workflows_listed "$Y/own" 2>/dev/null'
own_copy; mkfifo "$Y/own/check.yml"
check "workflow names: refused with a named pipe under a template name" eval '! own_workflows_listed "$Y/own" 2>/dev/null'
own_copy; why=$(find() { return 1; }; own_workflows_listed "$Y/own" 2>&1); found=$?
check "workflow names: a failed find is refused with a message" eval '[ "$found" = 1 ] && [[ $why == *"cannot be listed"* ]]'
check "template/.github/workflows/ holds exactly check.yml and ci.yml" template_workflows_listed "$TW"
for e in added gone linked; do
  rm -rf "$Y/tpl"; cp -R "$TW" "$Y/tpl"
  case $e in added) : > "$Y/tpl/new.yml" ;; gone) rm "$Y/tpl/ci.yml" ;; linked) rm "$Y/tpl/ci.yml"; ln -s "$TW/ci.yml" "$Y/tpl/ci.yml" ;; esac
  check "template workflow names: refused with a workflow $e" eval '! template_workflows_listed "$Y/tpl" 2>/dev/null'
done
own_copy; mv "$Y/own/test.yml" "$Y/listed.yml"; ln -s "$Y/listed.yml" "$Y/own/test.yml"
check "workflow names: refused with a listed workflow that is a link" eval '! own_workflows_listed "$Y/own" 2>/dev/null'
own_copy; ln -s "$Y/own" "$Y/own.link"
check "workflow names: refused when the folder is a link" eval '! own_workflows_listed "$Y/own.link" 2>/dev/null'
own_copy; : > "$Y/own/"$'bad\e.yml'
why=$(own_workflows_listed "$Y/own" 2>&1)
check "workflow names: the refusal names the file, escaped, and says why" eval '[[ $why == *bad*"not an exact copy of a template workflow"* && $why != *$'"'"'\e'"'"'* ]]'
check "every installed workflow is read-only" each_workflow installed_read_only "${IW[@]}"
check "every installed workflow and every one of this repository pins each action" each_workflow pinned_with_comment "${IW[@]}" "$ROOT/.github"
check "installed workflows: refused when none is found" eval '! each_workflow read_only "$Y/own/none" 2>/dev/null'
rm -rf "$Y/inst" "$Y/empty"; mkdir -p "$Y/inst/.github/workflows" "$Y/empty"; cp "$Y/ro.yml" "$Y/inst/.github/workflows/ok.yml"
check "installed workflows: one good root passes" each_workflow read_only "$Y/inst"
for e in empty none; do
  check "installed workflows: refused for a good root beside an $e one" eval '! each_workflow read_only "$Y/inst" "$Y/$e" >/dev/null 2>&1'
done
for e in .github .github/workflows deep/.github; do
  rm -rf "$Y/linked"; mkdir -p "$Y/linked/.github/workflows" "$Y/linked/deep"; cp "$Y/ro.yml" "$Y/linked/.github/workflows/ok.yml"
  rm -rf "$Y/linked/$e"; ln -s "$Y/inst/.github${e#*.github}" "$Y/linked/$e"; [ "$e" != .github/workflows ] || cp "$Y/ro.yml" "$Y/linked/.github/ok.yml"
  check "installed workflows: refused with a link at $e" eval '! each_workflow read_only "$Y/inst" "$Y/linked" >/dev/null 2>&1'
done
for e in ci.yml .late.yaml late.txt; do
  rm -rf "$Y/inst"; mkdir -p "$Y/inst/.github/workflows"; cp "$Y/ro.yml" "$Y/inst/.github/workflows/ok.yml"
  sed '$a\    permissions: write-all' "$Y/ro.yml" > "$Y/inst/.github/workflows/$e"
  check "installed workflows: refused for write access in $e" eval '! each_workflow read_only "$Y/inst" >/dev/null'
done
CAR="$Y/car"; W1=.github/workflows/w.yml
car_git() { git -C "$CAR" -c user.email=t@example.com -c user.name=t -c commit.gpgsign=false "$@"; }
car_repo() {
  local path=${1:-$W1} ref=${2:-$H} note=${3:-'$Id$'}
  CAR="$Y/car"
  rm -rf "$CAR"; mkdir -p "$CAR/${path%/*}"; car_git init -q
  printf 'permissions:\n  contents: read\n\043 %b\njobs:\n  - uses: a/b@%s\n' "$note" "$ref" > "$CAR/$path"
  car_git add -A && car_git commit -qm base
}
car_smudged() {
  local path=$1
  printf '*.yml %s\n' "$2" > "$CAR/.gitattributes"; car_git add .gitattributes && rm "$CAR/$path" && car_git checkout -q -- "$path" &&
    car_git diff --quiet HEAD -- "$path" && ! cmp -s <(car_git cat-file blob "HEAD:$path") "$CAR/$path"
}
car_refused() { local why; why=$(committed_as_read "$CAR" 2>&1); [ $? -eq 1 ] && [[ $why == *"$1"* ]]; }
for v in 'eol=crlf' 'ident' 'working-tree-encoding=UTF-16LE-BOM'; do
  for p in "$W1" "template/$W1"; do
    check "committed bytes: $v on $p leaves a file git calls unchanged but with other bytes" eval 'car_repo "$p" && car_smudged "$p" "$v"'
    check "committed bytes: refused for $v on $p" car_refused "$p: git would commit or check out other bytes"
  done
done
car_filtered() {
  car_repo "$W1" v4 && car_git config filter.pin.smudge "sed s/@v4/@$H/" && car_git config filter.pin.clean "sed s/@$H/@v4/" && car_smudged "$W1" filter=pin
}
check "committed bytes: a filter makes an unpinned commit read as pinned" eval 'car_filtered && actions_pinned "$CAR/$W1" comment && car_git cat-file blob "HEAD:$W1" | grep -q "@v4\$"'
check "committed bytes: refused for that filter" car_refused "$W1: git would commit or check out other bytes"
car_blob() { car_git cat-file blob "HEAD:$1"; }
car_unseen() {
  ! cmp -s <(car_blob "$1") "$CAR/$1" && [ "$(car_git hash-object --no-filters -- "$1")" = "$(car_git hash-object --path="$1" -- "$1" 2>/dev/null)" ]
}
car_cloned() {
  car_git add .gitattributes 2>/dev/null && car_git commit -qm attributes && rm -rf "$Y/car.clone" &&
    git clone -q "$CAR" "$Y/car.clone" 2>/dev/null && CAR="$Y/car.clone" && car_unseen "$W1"
}
for sep in '\xe2\x80\xa8' '\xc2\x85'; do
  car_repo "$W1" "$H" "note$sep    container: node:20"
  printf '*.yml working-tree-encoding=ASCII//TRANSLIT\n' > "$CAR/.gitattributes"
  check "committed bytes: a clone reads a line break $sep as a comment the checks accept" eval \
    'car_cloned && grep -qa "note?    container" "$CAR/$W1" && actions_pinned "$CAR/$W1" comment && car_blob "$W1" > "$Y/blob.yml" && ! actions_pinned "$Y/blob.yml" comment 2>/dev/null'
  check "committed bytes: refused for that transliteration of $sep" car_refused "$W1: git would commit or check out other bytes"
done
car_repo "$W1" "$H" 'note\xc2\x85 x'
printf '%s\n' '.gitattributes working-tree-encoding=UTF-16LE-BOM' '*.yml working-tree-encoding=ASCII//TRANSLIT' > "$Y/rules"
{ printf '\xff\xfe'; iconv -f UTF-8 -t UTF-16LE "$Y/rules"; } > "$CAR/.gitattributes"; cp "$Y/rules" "$CAR/.git/info/attributes"
check "committed bytes: a clone's own .gitattributes can hide the rule that converted a workflow" eval \
  'car_cloned && car_git check-attr working-tree-encoding -- "$W1" | grep -q unspecified'
check "committed bytes: refused for a hidden rule" car_refused "$W1: git would commit or check out other bytes"
car_repo; ln -s '*.yml ident' "$CAR/.gitattributes"
check "committed bytes: a clone follows rules from a .gitattributes that is a link" eval 'car_cloned 2>/dev/null'
check "committed bytes: refused for rules from a link" eval 'car_refused "$W1: git would commit or check out other bytes"'
car_smudge_only() {
  car_repo "$W1" v4 && car_git config filter.pin.smudge "sed s/@v4/@$H/" && printf '*.yml filter=pin\n' > "$CAR/.gitattributes" &&
    car_git add .gitattributes && rm "$CAR/$W1" && car_git checkout -q -- "$W1" && car_unseen "$W1" && actions_pinned "$CAR/$W1" comment
}
check "committed bytes: a filter with no clean step makes an unpinned commit read as pinned" car_smudge_only
check "committed bytes: refused for a filter with no clean step" car_refused "$W1: git would commit or check out other bytes"
for p in '.github/workflows/w\xc3\xa9 "x".yml' $'.github/workflows/two\nlines.yml'; do
  p=$(printf '%b' "$p")
  car_repo "$p"
  check "committed bytes: accepted for the unusual name $(printf %q "$p")" committed_as_read "$CAR"
  printf '* ident\n' > "$CAR/.gitattributes"; printf '\043 $Id: x $\n' > "$CAR/$p"
  check "committed bytes: refused under its real name $(printf %q "$p")" car_refused "$(printf '%q' "$CAR/$p"): git would commit"
done
for v in '*.yml -text' '* text=auto eol=lf' '*.sh text eol=lf' '*.yml eol=lf'; do
  car_repo; printf '%s\n' "$v" > "$CAR/.gitattributes"
  check "committed bytes: accepted with the attribute rule $v" committed_as_read "$CAR"
done
car_repo; printf '\043 an uncommitted edit\n' >> "$CAR/$W1"
check "committed bytes: accepted with an uncommitted edit" eval '! car_git diff --quiet && committed_as_read "$CAR"'
car_repo; printf '*.yaml ident\n' > "$CAR/.gitattributes"; printf '\043 $Id: x $\n' > "$CAR/.github/workflows/new.yaml"
check "committed bytes: an untracked workflow is left out" committed_as_read "$CAR"
check "committed bytes: the same file is refused once tracked" eval 'car_git add -A && car_refused new.yaml'
car_repo; rm "$CAR/$W1"
check "committed bytes: refused when a tracked workflow cannot be read" car_refused "$W1"
car_repo; car_git rm -q --cached "$W1"
check "committed bytes: refused when no workflow is tracked" car_refused 'no tracked workflow'
car_repo
check "committed bytes: refused when git cannot list" eval '(git() { return 128; }; car_refused "git cannot list")'
for op in hash-object ' --stdin ' cat-file ' --verify ' --absolute-git-dir; do
  check "committed bytes: refused when git fails at $op" eval '(git() { [[ " $* " != *"$op"* ]] || return 128; command git "$@"; }; car_refused "$W1")'
done
car_repo; : > "$CAR/$W1"; car_git commit -qam empty
check "committed bytes: a failed checkout read is not taken for an empty workflow" eval 'committed_as_read "$CAR" && (git() { [[ " $* " != *" cat-file "* ]] || return 128; command git "$@"; }; car_refused "$W1")'
check "committed bytes: refused when no empty folder can be made" eval '(mktemp() { return 1; }; car_refused "cannot compare")'
rm -rf "$CAR/.git"; echo 'gitdir: /nonexistent' > "$CAR/.git"
check "committed bytes: refused with a broken .git" car_refused 'git cannot list'
rm "$CAR/.git"
check "committed bytes: a copy with no .git has nothing committed to compare" committed_as_read "$CAR"
check "every tracked workflow file of this repository is committed as read" committed_as_read "$ROOT"
job_sweep() { local first last; read -r first last <<<"$(job_span "$T" "$1")"; [ -n "$first" ] && [ "$last" -gt "$first" ] && decoy_sweep "$TY_FNS" test_yml_ok "$T" "$first" "$last"; }
sweep_bg clean true; p=$!
check "sweep_ok: true for a sweep that ended clean" sweep_ok clean "$p"
check "wait: fails for a process number that is no child, as for a job bash has forgotten" eval 'status_is 127 wait "$$" 2>/dev/null'
check "sweep_ok: still true once bash no longer knows the process number" sweep_ok clean "$$"
sweep_bg found echo '[refuse after line 1: x]'; p=$!
check "sweep_ok: false for a sweep that found something" eval '! sweep_ok found "$p"'
sweep_bg failed false; p=$!
check "sweep_ok: false for a sweep that returned a failure" eval '! sweep_ok failed "$p"'
sweep_bg killed eval 'kill -9 "$BASHPID"'; p=$!
check "sweep_ok: false for a sweep killed before it wrote its status" eval '! sweep_ok killed "$p"'
for f in status:clean.rc output:clean; do
  sweep_bg clean true; p=$!; wait "$p"; rm "$Y/sweep.${f#*:}"
  check "sweep_ok: false when the ${f%:*} file is missing" eval '! sweep_ok clean "$p"'
done
sweep_bg bash job_sweep bash; sweep_bash=$!
yml blk "$(printf '    run: |\n      echo a \\\n      b\n    x: y')" > "$Y/blk.yml"
blk_is() { code_lines < "$1" | cmp -s - "$Y/blk.yml"; }
BLK_FNS="$(declare -f code_lines blk_is); Y=$Y"
for e in 'a comment line between two lines of the block=/echo a/a\      \o043 c' 'a blank line between two lines of the block=/echo a/a\\' 'a comment line first in the block=/run: |/a\      \o043 c' \
  'a shallower comment line between two lines of the block=/echo a/a\    \o043 c' 'a shallower comment line first in the block=/run: |/a\  \o043 c' \
  'a shallower comment line after a blank line inside the block=/echo a/a\\n    \o043 c'; do
  check "code_lines: keeps ${e%%=*}" edit_refused "$BLK_FNS" blk_is "$Y/blk.yml" "${e#*=}"
done
for e in 'a comment line before the block=/run: |/i\    \o043 c' 'a comment line that leaves the block=/^      b$/a\    \o043 c' 'a blank line after the block=/^      b$/a\\'; do
  check "code_lines: drops ${e%%=*}" edit_accepted "$BLK_FNS" blk_is "$Y/blk.yml" "${e#*=}"
done
why=$(printf 'a\nB\n' | lines_are $'a\nb' 2>&1); rc=$?
check "lines_are: fails and names the first differing line" test "$rc/$why" = '1/first differing line 2: expected [b], got [B]'
why=$(printf 'a\n' | lines_are $'a\nb' 2>&1); rc=$?
check "lines_are: names a line that is not there" test "$rc/$why" = '1/first differing line 2: expected [b], got [<no line>]'
check "lines_are: refuses an empty expectation" eval 'status_is 1 lines_are "" </dev/null 2>/dev/null'

for ch in '*' '?' '[' ']' ':' '/'; do
  SD=$(mktemp -d); cp "$S" "$SD/"; printf 'good.lock\na%sb.lock\n' "$ch" > "$SD/lock-files.txt"
  out=$(bash "$SD/check-commit-size.sh" "$BASE" HEAD 2>&1 >/dev/null); rc=$?
  check "check-commit-size.sh refuses a lock-files.txt entry with [$ch] (exit 2, names the entry)" test "$rc" -eq 2 -a -n "$out"
  rm -rf "$SD"
done
SD=$(mktemp -d); cp "$S" "$SD/"; printf 'Good-1.lock\n_x.y\n' > "$SD/lock-files.txt"
check "check-commit-size.sh accepts plain file names, dashes and underscores included" bash "$SD/check-commit-size.sh" "$BASE" HEAD
rm -rf "$SD"
mkdir -p "$Y/bad/src/.github/scripts"; printf 'plain.lock\na*b.lock\n' > "$Y/bad/src/.github/scripts/lock-files.txt"
bad_inst() { local n; for n in plain.lock 'a*b.lock'; do ( SRC="$Y/bad/src"; prefix=x; eval "$(sed -n '/^weight() {/,/^}/p' "$ROOT/install.sh")"; [ "$(weight "$n" 2>/dev/null)" = 0 ] ) && echo "$n"; done; return 0; }
check "install.sh counts a file named by a lock-files.txt entry that is not a plain file name, and skips a plain one" test "$(bad_inst)" = plain.lock
RS="$Y/root"; mkdir -p "$RS/.github/scripts" "$RS/template/.github/scripts"; cp "$ROOT/.github/scripts/check-commit-size.sh" "$RS/.github/scripts/"; cp "$S" "$RS/template/.github/scripts/"
printf '%s\n' custom.lock > "$RS/template/.github/scripts/lock-files.txt"
check "root check-commit-size.sh keeps no inline lock file list" absent 'npm-shrinkwrap' "$ROOT/.github/scripts/check-commit-size.sh"
git reset -q --hard "$BASE"; lines 5000 > custom.lock; git add -A; git commit -qm "custom lock"
check "root check-commit-size.sh excludes a name from template/.github/scripts/lock-files.txt" bash "$RS/.github/scripts/check-commit-size.sh" "$BASE" HEAD
git reset -q --hard "$BASE"; lines 401 > Cargo.lock; git add -A; git commit -qm "Cargo.lock outside the template list"
check "root check-commit-size.sh counts a name the template list does not carry" bash -c "! bash '$RS/.github/scripts/check-commit-size.sh' '$BASE' HEAD"
git reset -q --hard "$BASE"

CY="$ROOT/template/.github/workflows/check.yml"
run_text() { awk '/^[^ #]/ { on = 0 } /^        run: \|$/ { on = 1; next } /^      -[ ]|^        [a-z-]+:/ { on = 0 } /^        run: / { sub(/^        run: /, ""); print; next } on { sub(/^          /, ""); print }' "$1"; }
check_top_expected() {
  cat <<'EOF'
name: PR check
on:
  pull_request_target:
    types: [opened, synchronize, reopened, edited]
permissions:
  contents: read
jobs:
EOF
}
check_tests_expected() {
  printf '%s\n' '  tests-and-links:' '    concurrency:' '      group: check-${{ github.event.pull_request.number }}' '      cancel-in-progress: true' \
    '    runs-on: ubuntu-24.04' '    timeout-minutes: 10' '    outputs:' '      protected: ${{ steps.check.outputs.protected }}' '    steps:'
  co_lines '          fetch-depth: 0' '          persist-credentials: false'
}
check_fetch_expected() {
  cat <<'EOF'
      - name: Fetch the pull request head as git objects only
        env:
          HEAD_SHA: ${{ github.event.pull_request.head.sha }}
          GH_TOKEN: ${{ github.token }}
        run: |
          [[ "$HEAD_SHA" =~ ^[0-9a-f]{40}$ ]]
          AUTH=$(printf 'x-access-token:%s' "$GH_TOKEN" | base64 -w0)
          echo "::add-mask::$AUTH"
          git -c "http.$GITHUB_SERVER_URL/.extraheader=AUTHORIZATION: basic $AUTH" fetch --no-tags --no-write-fetch-head origin "$HEAD_SHA"
EOF
}
check_run_expected() {
  cat <<'EOF'
      - name: Run the base copy of the check
        id: check
        env:
          BASE_SHA: ${{ github.event.pull_request.base.sha }}
          HEAD_SHA: ${{ github.event.pull_request.head.sha }}
        run: |
          [[ "$BASE_SHA" =~ ^[0-9a-f]{40}$ ]]
          [[ "$HEAD_SHA" =~ ^[0-9a-f]{40}$ ]]
          MERGE_BASE=$(git merge-base "$BASE_SHA" "$HEAD_SHA")
          bash .github/scripts/check.sh --base "$MERGE_BASE" --head "$HEAD_SHA" --skip protected-untouched
          rc=0
          out=$(bash .github/scripts/check.sh --base "$MERGE_BASE" --head "$HEAD_SHA") || rc=$?
          printf '%s\n' "$out"
          last=${out##*$'\n'}
          failed=$(grep '^FAIL ' <<<"$out" | cut -d: -f1)
          if [ "$rc" = 0 ] && [ "$last" = 'CHECKS PASS' ] && [ -z "$failed" ]; then
            echo protected=false >> "$GITHUB_OUTPUT"
          elif [ "$rc" = 1 ] && [ "$last" = 'CHECKS FAIL' ] && [ "$failed" = 'FAIL protected-untouched' ]; then
            echo protected=true >> "$GITHUB_OUTPUT"
          else
            echo 'The full check ended as neither a pass nor a protected file change alone'
            exit 1
          fi
EOF
}
check_gate_expected() {
  cat <<'EOF'
  check:
    name: ${{ github.base_ref == github.event.repository.default_branch && 'check' || 'check (not the default branch)' }}
    needs: tests-and-links
    if: always()
    environment: ${{ needs.tests-and-links.outputs.protected == 'true' && 'protected-changes' || '' }}
    runs-on: ubuntu-24.04
    timeout-minutes: 5
    permissions:
      actions: read
    steps:
      - name: Pass only with passing tests and a recorded approval for protected files
        env:
          TESTS: ${{ needs.tests-and-links.result }}
          PROTECTED: ${{ needs.tests-and-links.outputs.protected }}
          GH_TOKEN: ${{ github.token }}
          REPO: ${{ github.repository }}
          RUN_ID: ${{ github.run_id }}
          SAME: ${{ github.base_ref == github.event.repository.default_branch }}
          BASE_REF: ${{ github.base_ref }}
          DEFAULT_BRANCH: ${{ github.event.repository.default_branch }}
        run: |
          stop() { echo "$1"; exit 1; }
          [ "$TESTS" = success ] || stop 'tests-and-links did not pass: read its log, then fix the test, link or submodule'
          [ "$SAME" = false ] || { [ "$SAME" = true ] && [ -n "$BASE_REF" ] && [ "$BASE_REF" = "$DEFAULT_BRANCH" ]; } ||
            stop 'the base branch is not exactly the default branch, though GitHub, which ignores case, calls them equal: rename the branch'
          if [ "$PROTECTED" = false ]; then exit 0; fi
          [ "$PROTECTED" = true ] || stop 'tests-and-links did not say whether protected files changed: run the workflow again'
          records=$(gh api "repos/$REPO/actions/runs/$RUN_ID/approvals") || stop 'The approval record could not be read: run this job again'
          jq -es 'length == 1 and (.[0] | type == "array" and any(.[]; .state == "approved" and (.environments | type == "array" and any(.[]; .name == "protected-changes"))))' <<<"$records" >/dev/null ||
            stop 'GitHub holds no approval for protected-changes, so it has no required reviewer (GitHub creates a missing environment without one): see docs/security-checks.md, Merge gate'
EOF
}
on_events() { awk '/^on:/ { on = 1; next } /^[^ #]/ { on = 0 } on && /^  [a-z_]+:/ { sub(/:.*/, ""); print $1 }' "$1"; }
check_keys_expected() {
  printf '%s\n' 'jobs:' '  tests-and-links:' '    concurrency:' "      - uses: actions/checkout@$PIN"$' \043 v4' '  check:' \
    "    name: \${{ github.base_ref == github.event.repository.default_branch && 'check' || 'check (not the default branch)' }}" \
    '    needs: tests-and-links' '    if: always()' \
    "    environment: \${{ needs.tests-and-links.outputs.protected == 'true' && 'protected-changes' || '' }}"
}
check_keys() {
  code_lines < "$1" | sed -n '/^jobs:$/,$p' |
    grep -E "^jobs:\$|^  [^ ]|^    [\"']?name[\"']?[ ]*:|^ +(- )?[\"']?(concurrency|needs|if|environment|continue-on-error|uses|strategy|container|services|defaults)[\"']?[ ]*:"
}
check_yml_ok() { parts_are "$1" check_top check_tests check_fetch check_run check_gate && check_yml_rules_ok "$1"; }
check_yml_rules_ok() {
  local f="$1" run exprs paths; run=$(run_text "$f")
  [ -f "$f" ] && no_yaml_breaks "$f" && no_top_defaults "$f" &&
  [ "$(on_events "$f")" = pull_request_target ] &&
  check_grants_ok "$f" && [ "$(check_keys "$f")" = "$(check_keys_expected)" ] &&
  [ "$(grep -c 'actions/checkout@' "$f")" -eq 1 ] && grep -qF "actions/checkout@$PIN" "$f" && grep -qF 'persist-credentials: false' "$f" && grep -qF 'fetch-depth: 0' "$f" &&
  absent -E '^[ -]*(ref|repository|path|token|submodules|allow-unsafe-pr-checkout)[ ]*:' "$f" &&
  absent -E 'secrets\.|GITHUB_TOKEN' "$f" &&
  exprs=$(grep -E '\$\{\{' "$f") && absent -vE '^ +[A-Z_]+: \$\{\{ github\.event\.pull_request\.(base|head)\.sha \}\}$|^          GH_TOKEN: \$\{\{ github\.token \}\}$|^      group: check-\$\{\{ github\.event\.pull_request\.number \}\}$|^      protected: \$\{\{ steps\.check\.outputs\.protected \}\}$|^          TESTS: \$\{\{ needs\.tests-and-links\.result \}\}$|^          PROTECTED: \$\{\{ needs\.tests-and-links\.outputs\.protected \}\}$|^    name: \$\{\{ github\.base_ref == github\.event\.repository\.default_branch && '\''check'\'' \|\| '\''check \(not the default branch\)'\'' \}\}$|^    environment: \$\{\{ needs\.tests-and-links\.outputs\.protected == '\''true'\'' && '\''protected-changes'\'' \|\| '\'''\'' \}\}$|^          REPO: \$\{\{ github\.repository \}\}$|^          RUN_ID: \$\{\{ github\.run_id \}\}$|^          SAME: \$\{\{ github\.base_ref == github\.event\.repository\.default_branch \}\}$|^          BASE_REF: \$\{\{ github\.base_ref \}\}$|^          DEFAULT_BRANCH: \$\{\{ github\.event\.repository\.default_branch \}\}$' <<<"$exprs" &&
  absent -E 'CHECK_SKIP|matrix' "$f" && [ "$(grep -c -e '--skip' "$f")" -eq 1 ] &&
  grep -qE '^  pull_request_target:$' "$f" && grep -qxF '    types: [opened, synchronize, reopened, edited]' "$f" &&
  [ "$(grep -c 'concurrency' "$f")" -eq 1 ] && job_has "$f" tests-and-links '^      cancel-in-progress: true$' &&
  job_has "$f" tests-and-links '^      group: check-\$\{\{ github\.event\.pull_request\.number \}\}$' &&
  [ "$(grep -c 'github\.token' "$f")" -eq 2 ] && [ "$(grep -c 'GH_TOKEN' "$f")" -eq 3 ] &&
  [ "$(awk '/^      -[ ]/ { st = $0 } /github\.token/ { print st }' "$f")" = $'      - name: Fetch the pull request head as git objects only\n      - name: Pass only with passing tests and a recorded approval for protected files' ] &&
  [ "$(grep -c 'GH_TOKEN' <<<"$run")" -eq 1 ] && grep -qxF 'AUTH=$(printf '"'"'x-access-token:%s'"'"' "$GH_TOKEN" | base64 -w0)' <<<"$run" &&
  grep -qxF 'echo "::add-mask::$AUTH"' <<<"$run" && absent -E 'set -[a-z]*x|https?://|echo.*GH_TOKEN|@' <<<"$run" &&
  grep -qF 'git -c "http.$GITHUB_SERVER_URL/.extraheader=AUTHORIZATION: basic $AUTH" fetch --no-tags --no-write-fetch-head origin "$HEAD_SHA"' <<<"$run" &&
  [ "$(grep -cF '[[ "$HEAD_SHA" =~ ^[0-9a-f]{40}$ ]]' <<<"$run")" -eq 2 ] && grep -qF '[[ "$BASE_SHA" =~ ^[0-9a-f]{40}$ ]]' <<<"$run" &&
  job_has "$f" tests-and-links '^    timeout-minutes: [0-9]+$' && job_has "$f" check '^    timeout-minutes: [0-9]+$' &&
  grep -qE 'fetch --no-tags .*origin "\$HEAD_SHA"' <<<"$run" &&
  absent -iE 'git (checkout|switch|worktree|merge |pull|cherry-pick|rebase|reset|clone|submodule)|npm|cargo|pip|curl|wget|eval|source |\. ' <<<"$run" &&
  grep -qF 'git merge-base "$BASE_SHA" "$HEAD_SHA"' <<<"$run" &&
  [ "$(grep -F 'check.sh' <<<"$run")" = $'bash .github/scripts/check.sh --base "$MERGE_BASE" --head "$HEAD_SHA" --skip protected-untouched\nout=$(bash .github/scripts/check.sh --base "$MERGE_BASE" --head "$HEAD_SHA") || rc=$?' ] &&
  paths=$(grep -oE '[^ "]*/[^ "]*' <<<"$run") && absent -vxF -e '.github/scripts/check.sh' -e 'http.$GITHUB_SERVER_URL/.extraheader=AUTHORIZATION:' -e 'repos/$REPO/actions/runs/$RUN_ID/approvals' -e '>/dev/null' -e 'docs/security-checks.md,' <<<"$paths"
}
check "check.yml: two jobs, pull_request_target only, read access only, one pinned checkout without credentials or ref, no secrets, the base copy of check.sh" check_yml_ok "$CY"
SC="$ROOT/template/docs/security-checks.md"
merge_gate_ok() {
  local id=check; job_block "$CY" "$id" | grep -qx '    if: always()' && merge_gate_text | grep -qF "required job \`$id\`"
}
merge_gate_text() { sed -n '/^## Merge gate/,/^## [^M]/p' "$SC"; }
check "security-checks.md Merge gate section tells the owner to replace @your-github-handle in .github/CODEOWNERS" bash -c "$(declare -f merge_gate_text); SC='$SC'; t=\$(merge_gate_text); grep -qF '.github/CODEOWNERS' <<<\"\$t\" && grep -qF '@your-github-handle' <<<\"\$t\""
check "security-checks.md Merge gate section says a plain git push is allowed, so the branch rule stops a direct push" bash -c "$(declare -f merge_gate_text); SC='$SC'; merge_gate_text | grep -qF 'a plain \`git push\` is allowed, so the branch rule'"
check "security-checks.md Merge gate section names the required job by the check.yml job id" merge_gate_ok
gate_says() { merge_gate_text | grep -qF -- "$1"; }
check "security-checks.md Merge gate section names the tests-and-links result" gate_says '`tests-and-links`'
check "security-checks.md Merge gate section says check is the only one of the two to require" gate_says '`check` is still the only one of the two to require'
for v in 'shows two results' '`check (not the default branch)`' 'Keep auto-merge off' '`protected-changes`' 'Required reviewers' 'Prevent self-review' 'Allow administrators to bypass' 'Review deployments' 'approve last' 'an older run may still show as waiting' 'ignoring case' \
  'Without this setup `check` stays red' 'only on some paid plans' 'Claude never approves'; do
  check "security-checks.md Merge gate section gives the approval setup: $v" gate_says "$v"
done
check "security-checks.md Merge gate section says a green tests-and-links does not replace reading the protected files" gate_says 'A green `tests-and-links` does not replace reading the protected files'
policy_steps_ok() {
  local doc=$1 tpl=$2 text file event
  text=$(SC="$doc" merge_gate_text)
  file=$(sed -n 's/.*one workflow file, `\([^`]*\)`.*/\1/p' <<<"$text")
  event=$(sed -n 's/.*allow only `\([^`]*\)`.*/\1/p' <<<"$text")
  [ -n "$file" ] && [ -n "$event" ] && [ -f "$tpl/$file" ] && [ "$(on_events "$tpl/$file")" = "$event" ]
}
check "security-checks.md policy steps name the check.yml file and its one event" policy_steps_ok "$SC" "$ROOT/template"
mkdir -p "$Y/pol/.github/workflows"; PY="$Y/pol/.github/workflows/check.yml"
cp "$CY" "$PY"
check "policy steps: accepted for a copy of the shipped workflow" policy_steps_ok "$SC" "$Y/pol"
sed 's/pull_request_target:/pull_request:/' "$CY" > "$PY"
check "policy steps: refused when the workflow's event changes" eval '! policy_steps_ok "$SC" "$Y/pol"'
mv "$PY" "${PY%.yml}-pr.yml"; cp "$CY" "${PY%.yml}-pr.yml"
check "policy steps: refused when the workflow file is renamed" eval '! policy_steps_ok "$SC" "$Y/pol"'
CY_FNS="$(declare -f yk no_yaml_breaks no_top_defaults job_block job_has run_text code_lines lines_are co_lines parts_are hint_part check_top_expected check_tests_expected check_fetch_expected check_run_expected check_gate_expected check_keys_expected check_keys check_grants_expected check_grants check_grants_ok on_events check_yml_rules_ok check_yml_ok); PIN=$PIN"
cy_refused() { check "check.yml: refused with $1" edit_refused "$CY_FNS" check_yml_rules_ok "$CY" -E "$2"; }
cy_refused "pull_request instead of pull_request_target" 's/pull_request_target:/pull_request:/'
cy_refused "a second trigger" 's/^  pull_request_target:/  push:\n  pull_request_target:/'
cy_refused "a ref on the checkout" 's/^(          fetch-depth: 0)/\1\n          ref: ${{ github.event.pull_request.head.sha }}/'
cy_refused "credentials persisted" 's/persist-credentials: false/persist-credentials: true/'
cy_refused "a shallow checkout" 's/fetch-depth: 0/fetch-depth: 1/'
cy_refused "write permission" 's/contents: read/contents: write/'
cy_refused "an unpinned checkout" "s/actions\/checkout@$PIN/actions\/checkout@v4/"
cy_refused "a secret" 's/^(      - name: .*)$/\1\n        env:\n          X: ${{ secrets.X }}/'
cy_refused "a checkout of the head" 's/^(        run: \|)$/\1\n          git checkout "$HEAD_SHA"/'
cy_refused "the script run from a path outside the checkout" 's#^( *)bash \.github/scripts/check\.sh#\1bash ../x/check.sh#'
cy_refused "the base passed straight from the event" 's/--base "\$MERGE_BASE"/--base "$BASE_SHA"/'
cy_refused "the token echoed in a run line" 's/^(          MERGE_BASE=.*)$/\1\n          echo "$GH_TOKEN"/'
cy_refused "the token expression in a run line" 's/^(          MERGE_BASE=.*)$/\1\n          echo ${{ github.token }}/'
cy_refused "the token passed to the check step" 's/^(          BASE_SHA: .*)$/\1\n          GH_TOKEN: ${{ github.token }}/'
cy_refused "the token given to the checkout" 's/^(          fetch-depth: 0)$/\1\n          token: ${{ github.token }}/'
cy_refused "the token written into a URL" 's#origin "\$HEAD_SHA"#https://x:$GH_TOKEN@github.com/o/r "$HEAD_SHA"#'
cy_refused "tracing on" 's/^(          AUTH=.*)$/          set -x\n\1/'
cy_refused "the auth header not masked" '/add-mask/d'
cy_refused "the retarget trigger type edited missing" 's/, edited\]/]/'
cy_refused "no types filter" '/^    types:/d'
cy_refused "no concurrency cancel" 's/cancel-in-progress: true/cancel-in-progress: false/'
TOP='concurrency:\n  group: check-${{ github.event.pull_request.number }}\n  cancel-in-progress: true\n&'
ON_CHECK='&\n    concurrency:\n      group: check-${{ github.event.pull_request.number }}\n      cancel-in-progress: true'
cy_refused "no concurrency group" '/^    concurrency:$/,+2d'
cy_refused "a concurrency group at the top level too" "s/^jobs:\$/$TOP/"
cy_refused "the concurrency group at the top level instead" "/^    concurrency:\$/,+2d;s/^jobs:\$/$TOP/"
cy_refused "a concurrency group on check too" "s/^    needs: tests-and-links\$/$ON_CHECK/"
cy_refused "the concurrency group on check instead" "/^    concurrency:\$/,+2d;s/^    needs: tests-and-links\$/$ON_CHECK/"
cy_refused "the head check missing in the fetch step" '0,/\^\[0-9a-f\]\{40\}\$ \]\]/{/HEAD_SHA" =~/d}'
cy_refused "an expression inside a run line" 's/--head "\$HEAD_SHA"/--head "${{ github.event.pull_request.head.ref }}"/'
cy_refused "always() removed from check" '/^    if: always\(\)$/d'
cy_refused "always() narrowed to not cancelled" 's/if: always\(\)/if: ${{ !cancelled() }}/'
cy_refused "check no longer needing tests-and-links" '/^    needs: tests-and-links$/d'
cy_refused "the approval job back" "s/^  check:\$/  approval:\n    needs: tests-and-links\n    runs-on: ubuntu-24.04\n    environment: protected-changes\n    permissions: {}\n    steps:\n      - run: true\n&/"
cy_refused "the environment missing" '/^    environment:/d'
cy_refused "the environment renamed" "s/'protected-changes'/'protected'/"
cy_refused "the environment named for every run" 's/^    environment: .*/    environment: protected-changes/'
cy_refused "the environment never named" "s/^    environment: .*/    environment: \${{ '' }}/"
cy_refused "the environment condition inverted" "s/outputs\.protected == 'true'/outputs.protected != 'true'/"
cy_refused "the environment for another output" "s/outputs\.protected == 'true'/outputs.protected == 'yes'/"
cy_refused "the check job name removed" '/^    name: \$/d'
cy_refused "check named check on every base branch" 's/^    name: \$.*/    name: check/'
cy_refused "the name condition inverted" 's/github\.base_ref ==/github.base_ref !=/'
cy_refused "the two names swapped" "s/'check' \|\| '(check [^']*)'/'\1' || 'check'/"
cy_refused "a write permission for check" 's/actions: read/actions: write/'
cy_refused "a second permission for check" 's/^      actions: read$/&\n      contents: read/'
cy_refused "check left with the default permissions" '/^    permissions:$/,+1d'
cy_refused "a checkout in check" "/^  check:\$/,\$s#^    steps:\$#&\n      - uses: actions/checkout@$PIN#"
cy_refused "a secret in check" '/^  check:$/,$s/^          RUN_ID: .*/&\n          X: ${{ secrets.X }}/'
cy_refused "the skip widened to the full run" 's/(--head "\$HEAD_SHA")\) \|\| rc=/\1 --skip protected-untouched) || rc=/'
cy_refused "the run with the skip missing" '/--skip protected-untouched$/d'
cy_refused "a matrix back on the first job" 's/^    outputs:$/    strategy:\n      matrix:\n        x: [1, 2]\n&/'
cy_refused "the check job renamed" 's/^    name: \$.*/    name: gate/'
cy_pinned() { check "check.yml: refused with $1" edit_refused "$CY_FNS" check_yml_ok "$CY" -E "${@:2}"; }
cy_pinned "the header written with git config" 's/^(          git -c .*)$/          git config http.extraheader "AUTHORIZATION: basic $AUTH"\n\1/'
cy_pinned "the mask line moved after the fetch" -e '/add-mask/{h;d}' -e '/ fetch --no-tags/G'
cy_pinned "a printf of the header" 's/^(          echo "::add-mask::.*)$/\1\n          printf "%s\\n" "$AUTH"/'
cy_pinned "the approval record not read" 's/records=\$\(gh api .*\) \|\| stop/records="$FAKE" || stop/'
cy_pinned "the approval record check gone" '/^          jq -es/,+1d'
cy_pinned "the comparison with the default branch gone" '/^          \[ "\$SAME" = false \]/,+1d'
cy_pinned "the two names compared without case" 's/^          \[ "\$SAME" = false \].*/          [ "$SAME" != nothing ] ||/'
cy_pinned "the base branch taken from the default" 's/^          BASE_REF: .*/          BASE_REF: ${{ github.event.repository.default_branch }}/'
cy_pinned "an added line" 's/^    runs-on: .*$/&\n    environment: x/'
cy_pinned "a removed line" '/^name: PR check$/d'
cy_pinned "two lines in another order" '/^    runs-on:/{N;s/(.*)\n(.*)/\2\n\1/}'
cy_pinned "a quoted value" 's/runs-on: (.*)$/runs-on: "\1"/'
cy_pinned "a space before a colon" 's/^    runs-on:/    runs-on :/'
cy_pinned "a trailing comment" 's/^    runs-on: .*/& \o043 x/'
cy_pinned "a shallow comment inside a run block" 's/^          AUTH=.*$/      \o043 c\n&/'
cy_pinned "the job hidden inside another job's quoted value" -e "s/^  check:\$/  \"lint\":\n    runs-on: x\n    env:\n      A: 'v\n&/" -e "\$a\\  '"
check "check.yml: accepted with comment and blank lines outside the run blocks" edit_accepted "$CY_FNS" check_yml_ok "$CY" -e 's/^jobs:$/\o043 a\n\n&\n  \o043 b/' -e '$a\      \o043 c'

for e in 's/fetch-depth: 0/fetch-depth: 1/=check_tests' 's/^          GH_TOKEN: .*/&\n          X: y/=check_fetch' '$a\      - run: true=check_gate' \
  "s/'protected-changes'/'x'/=check_gate" 's/^      - name: Run the base copy.*/      - run: true\n&/=check_fetch'; do
  check "check.yml: a change for ${e##*=}_expected names that function [${e%=*}]" ty_why check_yml_ok "$CY" "${e%=*}" "${e##*=}_expected"
done
CY_IN_RUN=$(awk '/^        run: \|$/ { on = 1; last = NR; next } on && /^          / { for (i = last; i < NR; i++) print i; last = NR; next } { on = 0 }' "$CY" | tr '\n' ' ')
cy_sweep() { decoy_sweep "$CY_FNS" check_yml_ok "$CY" 0 "$(wc -l < "$CY")" "$CY_IN_RUN"; }
sweep_bg check_yml cy_sweep; sweep_check=$!

cy_fixture() {
  local O="$Y/origin" C="$Y/clone" f; rm -rf "$O" "$C"; mkdir -p "$O/tests" "$O/docs"; git -C "$O" init -q -b main
  git -C "$O" config user.email t@example.com; git -C "$O" config user.name t
  cp -R "${CY_REPO:-$ROOT/template}/.github" "$O/.github"; rm -rf "$O/.github/workflows"
  [ -z "${CY_REPO-}" ] || { mkdir "$O/template"; cp -R "$CY_REPO/template/.github" "$O/template/.github"; }
  for f in ${CY_BASE-}; do mkdir -p "$O/$(dirname "$f")"; echo approved > "$O/$f"; done
  printf 'it works\nsecond line\n' > "$O/tests/a_test.rs"; echo rules > "$O/CLAUDE.md"; echo hi > "$O/docs/a.md"
  git -C "$O" add -A; git -C "$O" commit -qm base
  git -C "$O" checkout -qb pr; case "$1" in docs) echo more >> "$O/docs/a.md" ;; test) git -C "$O" rm -q tests/a_test.rs ;; short) echo 'it works' > "$O/tests/a_test.rs" ;; link) ln -s /etc/hosts "$O/out" ;; submodule) mkdir "$O/sub"; git -C "$O" update-index --add --cacheinfo "160000,$(git -C "$O" rev-parse HEAD),sub" ;; *) echo 'exit 0' > "$O/$1" ;; esac
  git -C "$O" add -A; git -C "$O" commit -qm pr; HEAD_SHA=$(git -C "$O" rev-parse HEAD)
  git -C "$O" checkout -q main; echo moved >> "$O/CLAUDE.md"; git -C "$O" add -A; git -C "$O" commit -qm "base moves on"; BASE_SHA=$(git -C "$O" rev-parse HEAD)
  git -C "$O" branch -D -q pr 2>/dev/null; git -C "$O" update-ref -d refs/heads/pr 2>/dev/null
  git -c protocol.file.allow=always clone -q --no-tags --single-branch -b main "file://$O" "$C"
  git -C "$C" config protocol.file.allow always
  export BASE_SHA HEAD_SHA GH_TOKEN=dummy-secret-token GITHUB_SERVER_URL=https://github.com GIT_CONFIG_GLOBAL=/dev/null; export -n GIT_CONFIG_SYSTEM
}
job_script() { job_block "$1" "$2" > "$Y/job.yml" && run_text "$Y/job.yml"; }
cy_step() { : > "$Y/cy.gho"; job_script "${1:-$CY}" tests-and-links > "$Y/cy.sh"; ( cd "$Y/clone" && GITHUB_OUTPUT="$Y/cy.gho" bash -e "$Y/cy.sh" ) > "$Y/cy.out" 2>&1; }
cy_run() { cy_fixture "$1"; cy_step "${2-}"; }
cy_gave() { [ "$(cat "$Y/cy.gho")" = "${1:+protected=$1}" ]; }
cy_run docs; rc=$?
check "check.yml run lines: a docs-only pull request passes although the base has moved on (the merge-base is the base)" bash -c "[ $rc = 0 ] && grep -q '^CHECKS PASS' '$Y/cy.out'"
check "check.yml run lines: a docs-only pull request is not protected" cy_gave false
check "check.yml run lines: the token never reaches the output" absent dummy-secret-token "$Y/cy.out"
AUTH64=$(printf 'x-access-token:%s' dummy-secret-token | base64 -w0)
out_clean() { local mask="::add-mask::$AUTH64"; [ "$(grep -cxF -- "$mask" "$1")" = 1 ] && absent -F -e dummy-secret-token -e "$AUTH64" <<<"$(grep -vxF -- "$mask" "$1")"; }
config_clean() { absent -iF -e extraheader -e authorization -e dummy-secret-token -e "$AUTH64" "$1"; }
cy_held() { out_clean "$Y/cy.out" && config_clean "$Y/clone/.git/config"; }
check "check.yml run lines, passing run: the token and its base64 form are only in the one mask line, and the clone holds no auth header" cy_held
check "check.yml run lines: the head is fetched as objects only, the working tree and branch stay on the base" bash -c "cd '$Y/clone' && [ \"\$(git rev-parse HEAD)\" = '$BASE_SHA' ] && [ -z \"\$(git status --porcelain)\" ] && git cat-file -e '$HEAD_SHA^{commit}'"
cy_run test; rc=$?
check "check.yml run lines: a pull request that deletes a test fails" bash -c "[ $rc = 1 ] && grep -q '^FAIL tests-unchanged' '$Y/cy.out'"
check "check.yml run lines: a failed pull request hands on no protected output" cy_gave ''
check "check.yml run lines, failing run: the token and its base64 form are only in the one mask line, and the clone holds no auth header" cy_held
cy_leaks() {
  edited "$CY" -E "$2" && cy_run docs "$Y/edited" || return 1
  status_is 1 "$1" "$Y/$([ "$1" = out_clean ] && echo cy.out || echo clone/.git/config)"
}
for spec in 'out_clean=a printf of the header=s/^( +)git -c .*$/&\n\1printf "%s\\n" "$AUTH"/' \
  'out_clean=the base64 form in the output=s/^( +)git -c .*$/&\n\1echo "sent $AUTH"/' \
  'out_clean=the token in the output=s/^( +)git -c .*$/&\n\1echo "$GH_TOKEN"/' \
  'out_clean=the mask line gone=/add-mask/d' 'out_clean=the mask line twice=/add-mask/p' \
  'config_clean=the header written with git config=s/^( +)git -c .*$/&\n\1git config http.extraheader "AUTHORIZATION: basic $AUTH"/' \
  'config_clean=the token written into the git config=s/^( +)git -c .*$/&\n\1git config x.y "$GH_TOKEN"/'; do
  IFS='=' read -r fn what e <<<"$spec"
  check "check.yml run lines: $fn refuses $what" cy_leaks "$fn" "$e"
done

RCY="$ROOT/.github/workflows/check.yml"
check "this repo's check.yml is the template's, byte for byte" cmp -s "$CY" "$RCY"
mkdir -p "$Y/bin"
printf '#!/bin/sh\n[ "$*" = "api repos/o/r/actions/runs/7/approvals" ] && [ -n "${GH_TOKEN-}" ] || { echo "unexpected: gh $*" >&2; exit 64; }\nprintf %%s "$FAKE_RECORDS"\nexit "$FAKE_RC"\n' > "$Y/bin/gh"
chmod +x "$Y/bin/gh"
gate_run() {
  job_script "${5:-$CY}" check > "$Y/gate.sh" && [ -s "$Y/gate.sh" ] &&
    SAME=${SAME-true} BASE_REF=${BASE_REF-main} DEFAULT_BRANCH=${DEFAULT_BRANCH-main} TESTS=$1 PROTECTED=$2 FAKE_RECORDS=$3 FAKE_RC=${4:-0} REPO=o/r RUN_ID=7 GH_TOKEN=t PATH="$Y/bin:$PATH" bash -e "$Y/gate.sh" > "$Y/gate.out" 2>&1
}
rec() { printf '{"state":"%s","environments":[{"name":"%s"}]}' "$1" "$2"; }
OK_REC="[$(rec approved protected-changes)]"
gate_passes() { gate_run "$@" || { cat "$Y/gate.out"; return 1; }; }
gate_fails() { local say=$1; shift; status_is 1 gate_run "$@" && grep -qF -- "$say" "$Y/gate.out" || { cat "$Y/gate.out"; return 1; }; }
check "check job: an ordinary change passes with no record read" gate_passes success false '' 1
check "check job: a protected change passes with the approval recorded" gate_passes success true "$OK_REC"
check "check job: an approval beside another record and environment passes" gate_passes success true "[$(rec rejected x),{\"state\":\"approved\",\"environments\":[{\"name\":\"x\"},{\"name\":\"protected-changes\"}]}]"
for v in failure cancelled skipped ''; do
  check "check job: fails when tests-and-links ends as [$v], whatever else holds" gate_fails 'tests-and-links did not pass' "$v" false "$OK_REC"
done
check "check job: a cancelled tests-and-links fails although protected files are approved" gate_fails 'tests-and-links did not pass' cancelled true "$OK_REC"
gh_same() { [ "${1,,}" = "${2,,}" ] && echo true || echo false; }
on_base() { local BASE_REF=$1 DEFAULT_BRANCH=$2 SAME; SAME=$(gh_same "$1" "$2"); "${@:3}"; }
for v in Main MAIN mAIN; do
  check "check job: a pull request into $v beside default main is refused" on_base "$v" main gate_fails 'not exactly the default branch' success false '' 1
  check "check job: a pull request into $v beside default main is refused although approved" on_base "$v" main gate_fails 'not exactly the default branch' success true "$OK_REC"
done
check "check job: a pull request into main beside default Main is refused" on_base main Main gate_fails 'not exactly the default branch' success false '' 1
for v in main:main Main:Main other:main; do
  check "check job: a pull request into ${v%:*}, default ${v#*:}, passes as an ordinary change" on_base "${v%:*}" "${v#*:}" gate_passes success false '' 1
  check "check job: a pull request into ${v%:*}, default ${v#*:}, passes with the approval" on_base "${v%:*}" "${v#*:}" gate_passes success true "$OK_REC"
done
for v in '' True yes 'false '; do
  SAME=$v check "check job: fails when the comparison result is [$v]" gate_fails 'not exactly the default branch' success false '' 1
done
SAME=true BASE_REF= DEFAULT_BRANCH= check "check job: fails when both branch names are missing" gate_fails 'not exactly the default branch' success false '' 1
gate_without_names() { edited "$CY" -E '/^          \[ "\$SAME" = false \]/,+1d' && on_base Main main gate_passes success false '' 1 "$Y/edited"; }
check "check job: without its name comparison Main would pass beside main, so these tests see it go" gate_without_names
for v in '' yes True 'false ' 'true false'; do
  check "check job: fails on the protected output [$v]" gate_fails 'did not say whether protected files changed' success "$v" "$OK_REC"
done
for v in "no record=[]" "a rejected record=[$(rec rejected protected-changes)]" "another environment=[$(rec approved protected-changes-old)]" \
  "another case=[$(rec approved Protected-Changes)]" "no environment=[{\"state\":\"approved\",\"environments\":[]}]" "an object, not a list={\"a\":$(rec approved protected-changes)}" \
  "environments as an object=[{\"state\":\"approved\",\"environments\":{\"a\":{\"name\":\"protected-changes\"}}}]" "not JSON=<html>" "nothing=" "two documents=$OK_REC $OK_REC" "a list of words=[\"approved\"]"; do
  check "check job: fails on ${v%%=*}" gate_fails 'holds no approval for protected-changes' success true "${v#*=}"
done
check "check job: fails when the record cannot be read, although the answer looks approved" gate_fails 'could not be read' success true "$OK_REC" 1
gate_without_record() { edited "$CY" -E '/^          jq -es/,+1d' && gate_passes success true '[]' 0 "$Y/edited"; }
check "check job: without its record check it would pass with no record, so these tests see it go" gate_without_record
gate_case() {
  local tests=$1 prot=$2 rc=$3 records=$4 has=$5 base=$6 def=$7 same=${8:-} want=1 got=0
  [ -n "${8+set}" ] || same=$(gh_same "$base" "$def")
  [ "$tests" != success ] || { [ "$same" != false ] && [ "$same/$base" != "true/$def" ]; } || [ "$same/$base" = true/ ] ||
    { [ "$prot" != false ] || want=0; [ "$prot/$rc/$has" != true/0/1 ] || want=0; }
  SAME=$same BASE_REF=$base DEFAULT_BRANCH=$def gate_run "$tests" "$prot" "$records" "$rc" || got=1
  [ "$got" = "$want" ] || { echo "case=$c tests=$tests protected=$prot gh=$rc records=$records base=$base default=$def same=$same want=$want got=$got"; return 1; }
  if [ "$got" = 1 ]; then refused=$((refused+1)); elif [ "$prot" = true ]; then approved=$((approved+1)); else passed=$((passed+1)); fi
}
prop_gate() {
  local c=fixed i tests prot rc records state env has base def same passed=0 approved=0 refused=0
  gate_case success false 0 '[]' 0 main main && gate_case success true 0 "$OK_REC" 1 main main &&
    gate_case success true 0 '[]' 0 main main && gate_case success false 0 '[]' 0 Main main || return 1
  seed_rng "$RANDOM"
  for c in $(seq 200); do
    pick success success success success success failure cancelled skipped ''; tests=$PICK
    pick true true true true false false '' True; prot=$PICK
    pick 0 0 0 0 1; rc=$PICK
    has=0; records=''
    for ((i = RANDOM % 4; i > 0; i--)); do
      pick approved approved approved rejected pending; state=$PICK
      pick protected-changes protected-changes protected-changes protected-changes-old Protected-Changes production; env=$PICK
      records+="${records:+,}$(rec "$state" "$env")"
      [ "$state/$env" != approved/protected-changes ] || has=1
    done
    records="[$records]"
    pick ok ok ok ok ok ok cut object; case $PICK in cut) records=${records%]}; has=0 ;; object) records='{"message":"Not Found"}'; has=0 ;; esac
    pick main main main main Main MAIN other ''; base=$PICK
    pick main main main Main; def=$PICK
    same=$(gh_same "$base" "$def")
    pick ok ok ok ok ok ok ok ok ok odd; [ "$PICK" = ok ] || { pick '' True yes; same=$PICK; }
    gate_case "$tests" "$prot" "$rc" "$records" "$has" "$base" "$def" "$same" || return 1
  done
  [ "$passed" -gt 0 ] && [ "$approved" -gt 0 ] && [ "$refused" -gt 0 ]
}
check "property: over 200 generated job results, outputs and records, check passes exactly when tests passed and nothing protected changed or the approval is recorded, and never into a case twin of the default branch" prop_gate

stub_check() {
  printf 'case " $* " in *" --skip "*) echo "CHECKS PASS" ;; *) printf %%b "$STUB_OUT"; exit "$STUB_RC" ;; esac\n' > "$Y/clone/.github/scripts/check.sh"
}
decides() { STUB_OUT=$1 STUB_RC=$2; export STUB_OUT STUB_RC; if [ -n "$3" ]; then cy_step && cy_gave "$3"; else ! cy_step && cy_gave ''; fi; }
cy_fixture docs; stub_check
P_FAIL='PASS tests-unchanged\nFAIL protected-untouched: changed: a\nPASS no-outside-symlinks\nCHECKS FAIL\n'
check "protected decision: a protected file as the only failure hands on true" decides "$P_FAIL" 1 true
check "protected decision: a full pass hands on false" decides 'CHECKS PASS\n' 0 false
for v in "a usage error=|2" "a crash with no result line=FAIL protected-untouched: changed: a\n|1" "a killed run=$P_FAIL|137" "exit 0 with a failed line=$P_FAIL|0" \
  "a second failed check=FAIL tests-unchanged: x\n$P_FAIL|1" "a failure that is not the protected one=FAIL no-outside-symlinks: x\nCHECKS FAIL\n|1" \
  "a failed result with no failed line=CHECKS FAIL\n|1" "a pass line that exits 1=CHECKS PASS\n|1" "text after the result line=${P_FAIL}boom\n|1" "no output=|0"; do
  o=${v#*=}
  check "protected decision: the job fails on ${v%%=*}" decides "${o%|*}" "${o##*|}" ''
done
decides_case() {
  local out=$1 rc=$2 last=$3 failed=$4 want
  case "$rc/$last/$failed" in '0/CHECKS PASS/') want=false ;; '1/CHECKS FAIL/FAIL protected-untouched;') want=true ;; *) want='' ;; esac
  decides "$out" "$rc" "$want" || { echo "case=$c rc=$rc out=$out want=[$want]"; return 1; }
  case $want in true) yes=$((yes+1)) ;; false) no=$((no+1)) ;; *) fail=$((fail+1)) ;; esac
}
prop_decides() {
  local c=fixed i line out rc last failed yes=0 no=0 fail=0
  decides_case "$P_FAIL" 1 'CHECKS FAIL' 'FAIL protected-untouched;' && decides_case 'CHECKS PASS\n' 0 'CHECKS PASS' '' &&
    decides_case 'CHECKS FAIL\n' 1 'CHECKS FAIL' '' || return 1
  seed_rng "$RANDOM"
  for c in $(seq 200); do
    out=''; failed=''; last=''
    for ((i = RANDOM % 3; i > 0; i--)); do
      pick 'PASS tests-unchanged' 'FAIL protected-untouched: changed: a' 'FAIL protected-untouched: changed: a' 'FAIL tests-unchanged: x' 'warning'; line=$PICK
      out+="$line\n"; [[ $line != FAIL* ]] || failed+="${line%%:*};"; last=$line
    done
    pick 'CHECKS PASS' 'CHECKS PASS' 'CHECKS FAIL' 'CHECKS FAIL' ''; [ -z "$PICK" ] || { out+="$PICK\n"; last=$PICK; }
    pick 0 0 1 1 1 2; rc=$PICK
    decides_case "$out" "$rc" "$last" "$failed" || return 1
  done
  [ "$yes" -gt 0 ] && [ "$no" -gt 0 ] && [ "$fail" -gt 0 ]
}
check "property: over 200 generated outputs and exit codes of the full run, protected is true only when protected-untouched alone failed it" prop_decides
for v in link:no-outside-symlinks submodule:no-outside-symlinks short:tests-unchanged; do
  cy_run "${v%:*}"; rc=$?
  check "check.yml run lines: a pull request with a ${v%:*} change fails ${v#*:} before any approval" bash -c "[ $rc = 1 ] && grep -q '^FAIL ${v#*:}' '$Y/cy.out'"
  check "check.yml run lines: a ${v%:*} change hands on no protected output" cy_gave ''
done

CY_BASE="docs/plan/plan.md docs/plan/APPROVED docs/plan/items/FEAT-a/plan.md docs/plan/items/FEAT-a/APPROVED"
own_pr() { CY_REPO=$ROOT cy_run "$1" "$RCY"; }
own_held() { cy_gave true && grep -qxF "FAIL protected-untouched: changed: $1" "$Y/cy.out" && gate_fails 'holds no approval' success true '[]' 0 "$RCY"; }
for f in $CY_BASE CLAUDE.md .github/scripts/check.sh template/.github/scripts/check.sh; do
  own_pr "$f"; rc=$?
  check "this repo's merge gate: a pull request that changes $f fails" eval '[ "$rc" = 0 ] && own_held "$f"'
done
check "this repo's merge gate: the recorded approval passes a protected change" gate_passes success true "$OK_REC" 0 "$RCY"
own_pr docs; rc=$?
check "this repo's merge gate: a pull request that changes no protected file and weakens no test passes" eval '[ "$rc" = 0 ] && cy_gave false && grep -qx "CHECKS PASS" "$Y/cy.out" && gate_passes success false "" 0 "$RCY"'
for v in test:tests-unchanged link:no-outside-symlinks submodule:no-outside-symlinks; do
  own_pr "${v%:*}"; rc=$?
  check "this repo's merge gate: a pull request with a ${v%:*} change fails" eval '[ "$rc" = 1 ] && cy_gave "" && grep -q "^FAIL ${v#*:}" "$Y/cy.out"'
done
unset CY_BASE

WR="$Y/wr"; mkdir -p "$WR/.github/scripts" "$WR/template/.github/scripts"
for s in check.sh check-hidden-unicode.sh; do
  cp "$ROOT/.github/scripts/$s" "$WR/.github/scripts/"
  printf 'printf "<%%s>\\n" template "$@"; exit 3\n' > "$WR/template/.github/scripts/$s"
  out=$(bash "$WR/.github/scripts/$s" -- a 'b c' 2>&1); rc=$?
  check "root $s runs the template's, with its arguments and exit status" test "$rc:$out" = $'3:<template>\n<-->\n<a>\n<b c>'
done

check "test.yml bash job runs the template's hidden character check, not skippable" unskippable "$T" bash 'bash template\/\.github\/scripts\/check-hidden-unicode\.sh'
HC="$Y/hc"; mkdir -p "$HC/template/.github/scripts"; cp "$ROOT/template/.github/scripts/check-hidden-unicode.sh" "$HC/template/.github/scripts/"
git init -q "$HC" && git -C "$HC" add -A
hc_step() { local run; run=$(job_block "$T" bash | sed -n 's/^      - run: \(.*check-hidden-unicode.*\)$/\1/p'); [ -n "$run" ] && (cd "$HC" && bash -e -c "$run") > "$Y/hc.out" 2>&1; }
check "test.yml hidden character step: passes a clean tree" hc_step
printf 'a \xe2\x80\xae b\n' > "$HC/planted.sh"; git -C "$HC" add -A
check "test.yml hidden character step: fails on a planted character and names it" eval '! hc_step && grep -q "^planted.sh:1:.* U+202E" "$Y/hc.out"'

RA="$Y/ra"; mkdir -p "$RA/tests" "$RA/scripts"; cp "$ROOT/tests/run-all.sh" "$RA/tests/"
export RALOG="$Y/ra.log"
RASTUB='n=${0##*/}; n=${n%_test.sh}; p=${ARMATURE_INSTALL_PART-}; o=${ARMATURE_ROOT_UPGRADE_PART-}
[ "$n" != root_upgrade ] || { p=$o; o=${ARMATURE_INSTALL_PART-}; }; echo "$n:${p:-all}${o:++$o}" >> "$RALOG"; echo stub ran'
echo 'echo ratchet >> "$RALOG"' > "$RA/scripts/comment-ratchet.sh"
for f in "$ROOT"/tests/*_test.sh; do echo "$RASTUB" > "$RA/tests/${f##*/}"; done
ra_run() { : > "$RALOG"; env -u ARMATURE_SKIP_GUARD -u ARMATURE_SHARD -u ARMATURE_INSTALL_PART -u ARMATURE_ROOT_UPGRADE_PART "$@" bash "$RA/tests/run-all.sh" > "$Y/ra.out" 2>&1; }
ra_runs() { local s=$1; shift; ra_run "$@" && grep -q "^ok   $s: stub ran" "$Y/ra.out" && absent '^skip ' "$Y/ra.out"; }
for pair in 'ARMATURE_SKIP_GUARD harness_guard bash'; do
  read -r var suite job <<<"$pair"
  ra_run "$var=1"; rc=$?
  check "run-all.sh: $var=1 skips the $suite suite and says why" bash -c "[ $rc = 0 ] && absent '^ok   $suite:' '$Y/ra.out' && grep -q '^skip $suite: $var=1, .*the $job job in ' '$Y/ra.out'"
  check "run-all.sh: $var=1 still runs the other suites" grep -q '^ok   cloud_check: stub ran' "$Y/ra.out"
  check "run-all.sh: runs $suite when $var is unset" ra_runs "$suite"
  for v in '' 0 true 11 ' 1' '1 '; do
    check "run-all.sh: runs $suite when $var is '$v'" ra_runs "$suite" "$var=$v"
  done
done
check "test.yml and run-all.sh run no state machine engine suite" absent -i fsm "$T" "$ROOT/tests/run-all.sh"
check "root_upgrade and the guard suite it runs again read no skip variable" absent ARMATURE_SKIP "$ROOT/tests/root_upgrade_test.sh" "$ROOT/tests/harness_guard_test.sh"

eval "$(grep '^suite_list() ' "$ROOT/tests/harness_guard_test.sh")"
ra_list() { suite_list "$ROOT/tests/run-all.sh" | sed 's/^tests=(//' | tr -s ' ' '\n' | sed '/^$/d'; }
ra_expect() { local t; for t; do case $t in install) printf '%s:%s\n' "$t" 1 "$t" 2 "$t" 3 ;; root_upgrade) printf '%s:%s\n' "$t" 1 "$t" 2 ;; *) echo "$t:all" ;; esac; done; echo ratchet; }
REAL=($(ra_list))
ra_whole() { ra_run "$@" && [ "$(sort "$RALOG")" = "$( { printf '%s:all\n' "${REAL[@]}"; echo ratchet; } | sort)" ]; }
check "run-all.sh: with no shard every suite and the ratchet run once, install and root_upgrade whole" ra_whole
check "run-all.sh: with no shard a stray ARMATURE_INSTALL_PART does not cut the install suite" ra_whole ARMATURE_INSTALL_PART=1
check "run-all.sh: with no shard a stray ARMATURE_ROOT_UPGRADE_PART does not cut the root_upgrade suite" ra_whole ARMATURE_ROOT_UPGRADE_PART=1
prop_skips() {
  local c value want got args
  seed_rng 20261223
  for c in $(seq 60); do
    gen_text; value=$TEXT; [ $((RANDOM % 3)) -ne 0 ] || value=1
    args=("ARMATURE_SKIP_GUARD=$value"); want=''; [ "$value" != 1 ] || want='harness_guard '
    ra_run "${args[@]}" || return 1
    got=$(sed -n 's/^skip \([a-z_]*\):.*/\1/p' "$Y/ra.out" | tr '\n' ' ')
    [ "$got" = "$want" ] && [ "$(grep -c ':' "$RALOG")" -eq $(($(ra_list | wc -l) - $(wc -w <<<"$want"))) ] || { echo "case=$c ${args[*]} got=$got want=$want"; return 1; }
  done
}
check "property: over 60 generated skip values a suite is skipped only for exactly 1" prop_skips
ra_bad_shard() { ! ra_run "ARMATURE_SHARD=$1" && [ ! -s "$RALOG" ] && grep -q '^ARMATURE_SHARD must be' "$Y/ra.out"; }
for v in '' 0/4 5/4 1/0 0/0 1 4 /4 1/ a/b 01/4 1/04 ' 1/4' '1/4 ' '1 /4' 1/4/4 -1/4 1/-4 $'1/4\n' 1/99999999999999999999; do
  check "run-all.sh: ARMATURE_SHARD='$v' fails and runs nothing" ra_bad_shard "$v"
done

ra_shards() {
  local n=$1 i; shift
  : > "$Y/ra.all"; : > "$Y/ra.outs"; RCS=''
  for ((i = 1; i <= n; i++)); do
    if ra_run "ARMATURE_SHARD=$i/$n" "$@"; then RCS+=0; else RCS+=1; fi
    cat "$RALOG" >> "$Y/ra.all"; cat "$Y/ra.out" >> "$Y/ra.outs"
  done
}
shuffle() {
  local j k t
  for ((k = ${#names[@]} - 1; k > 0; k--)); do j=$((RANDOM % (k + 1))); t=${names[k]}; names[k]=${names[j]}; names[j]=$t; done
}
ra_partition() { [ "$(sort "$Y/ra.all")" = "$(ra_expect "$@" | sort)" ]; }
prop_shards() {
  local n c k t units want i names both=0
  seed_rng 20260721
  for n in 1 2 3 4 5 6 7 8 9 10; do
    for c in 1 2 3 4 5 6; do
      names=(); units=0
      for t in "${REAL[@]}" s1 s2 s3 s4; do [ $((RANDOM % 4)) -ne 0 ] || names+=("$t"); done
      if [ "$c" = 1 ]; then k=$((RANDOM % 3 + 1)); names=("${names[@]:0:k}"); fi
      shuffle
      for t in "${names[@]}"; do units=$((units + $(ra_expect "$t" | wc -l) - 1)); [ -f "$RA/tests/${t}_test.sh" ] || echo "$RASTUB" > "$RA/tests/${t}_test.sh"; done
      awk -v list="tests=(${names[*]})" '/^tests=\(/ { print list; skip = 1 } skip { if (index($0, ")")) skip = 0; next } { print }' "$ROOT/tests/run-all.sh" > "$RA/tests/run-all.sh"
      [[ " ${names[*]} " != *" install "* || " ${names[*]} " != *" root_upgrade "* ]] || both=$((both + 1))
      ra_shards "$n"
      want=''; for ((i = 1; i <= n; i++)); do if [ "$i" -le "$units" ]; then want+=0; else want+=1; fi; done
      ra_partition "${names[@]}" && [ "$RCS" = "$want" ] || { echo "n=$n case=$c list=${names[*]} rc=$RCS want=$want"; return 1; }
    done
  done
  [ "$both" -gt 0 ] || { echo "no list held a suite of two parts beside one of three"; return 1; }
}
check "property: for 1 to 10 shards over 60 generated suite lists every suite runs in exactly one shard, and an empty shard fails" prop_shards
cp "$ROOT/tests/run-all.sh" "$RA/tests/run-all.sh"

ra_without() {
  local t skip=" $* " out=()
  for t; do [[ " ${REAL[*]} " == *" $t "* ]] || return 1; done
  for t in "${REAL[@]}"; do [[ $skip == *" $t "* ]] || out+=("$t"); done
  [ "${#out[@]}" -gt 0 ] && ra_partition "${out[@]}"
}
ra_log() { ra_expect "$@" > "$Y/ra.all"; }
ra_kept=(); for t in "${REAL[@]}"; do [ "$t" = harness_guard ] || [ "$t" = hooks ] || ra_kept+=("$t"); done
ra_log "${ra_kept[@]}"
check "ra_without: true when every suite but the named ones ran once" ra_without harness_guard hooks
check "ra_without: false when a named suite ran" eval '! ra_without harness_guard hooks ci'
check "ra_without: false when a suite that is not named did not run" eval '! ra_without harness_guard'
check "ra_without: false for a name that is no suite" eval '! ra_without harness_guard hooks no_such_suite'
ra_log "${ra_kept[@]}" ci
check "ra_without: false when a suite ran twice" eval '! ra_without harness_guard hooks'
: > "$Y/ra.all"
check "ra_without: false for an empty log" eval '! ra_without harness_guard hooks'
rm "$Y/ra.all"
check "ra_without: false for a missing log" eval '! ra_without harness_guard hooks 2>/dev/null'
mkdir "$Y/ra.all"
check "ra_without: false for an unreadable log (a directory)" eval '! ra_without harness_guard hooks 2>/dev/null'
rmdir "$Y/ra.all"
ra_shards 8 ARMATURE_SKIP_GUARD=1
check "run-all.sh: eight shards with the guard skipped, as in CI, run every other suite once and all pass" eval '[ "$RCS" = 00000000 ] && ra_without harness_guard'
check "run-all.sh: a sharded run still says that harness_guard was skipped" grep -q '^skip harness_guard: ARMATURE_SKIP_GUARD=1' "$Y/ra.outs"
ra_shards 8 ARMATURE_INSTALL_PART=2 ARMATURE_ROOT_UPGRADE_PART=1
check "run-all.sh: a sharded run clears stray part variables and runs each part once" eval '[ "$RCS" = 00000000 ] && ra_partition "${REAL[@]}"'
ra_shards_of() { local i; for i in 1 2 3 4 5 6 7 8; do ra_run "ARMATURE_SHARD=$i/8" ARMATURE_SKIP_GUARD=1 || return 1; ! grep -q "^$1\$" "$RALOG" || echo "$i"; done; }
ra_apart() { local s=$1 p at all=' '; for ((p = 1; p <= $2; p++)); do at=$(ra_shards_of "$s:$p") && [[ $at == [1-8] && $all != *" $at "* ]] || return 1; all+="$at "; done; }
for s in install:3 root_upgrade:2; do
  check "run-all.sh: the ${s#*:} ${s%:*} parts land in different shards of eight" ra_apart "${s%:*}" "${s#*:}"
done
echo 'echo broken; exit 1' > "$RA/tests/hooks_test.sh"
ra_shards 5
check "run-all.sh: a failing suite fails its own shard only" eval '[ "$(tr -cd 1 <<<"$RCS")" = 1 ] && grep -q "^FAIL hooks" "$Y/ra.outs" && grep -q "^failed: hooks\$" "$Y/ra.outs"'
cat > "$RA/tests/hooks_test.sh" <<'EOF'
echo 'FAIL an early check'
printf 'FAIL a \rspoiled \033[31mcheck\n'
printf 'FAIL \xff a byte that is no text\n'
seq 30
echo 'ok   not a failure'
seq 30
echo '1 passed, 3 failed'; exit 1
EOF
ra_fails() {
  ra_run; [ $? = 1 ] && grep -qx 'FAIL an early check' "$Y/ra.out" && grep -qx 'FAIL a spoiled \[31mcheck' "$Y/ra.out" &&
    grep -qx 'FAIL  a byte that is no text' "$Y/ra.out" && no_ctrl < "$Y/ra.out" && absent '^ok   not a failure' "$Y/ra.out" &&
    [ "$(sed -n '/^FAIL hooks$/,/^ok   /p' "$Y/ra.out" | grep -c '^[0-9]*$')" = 19 ]
}
check "run-all.sh: a failing suite's FAIL lines above its last 20 lines are printed, without control characters" ra_fails
echo 'seq 30; exit 1' > "$RA/tests/hooks_test.sh"
ra_tail() { ra_run; [ $? = 1 ] && [ "$(sed -n '/^FAIL hooks$/,/^ok   /p' "$Y/ra.out" | grep -c '^[0-9]*$')" = 20 ]; }
check "run-all.sh: a failing suite with no FAIL line still shows its last 20 lines" ra_tail

IT="$ROOT/tests/install_test.sh"; RT="$ROOT/tests/root_upgrade_test.sh"
part_refused() { local out rc; out=$(env "$2=$3" timeout 20 bash "$1" 2>&1); rc=$?; [ "$rc" = 2 ] && [ "$(wc -l <<<"$out")" = 1 ] && [[ $out == "$2 must be"* ]]; }
parts_of() { grep -qx "split_part $3" "$1" && env -u "$3" ${2:+"$3=$2"} bash -c "$(sed '/^split_part /q' "$1")"$'\nfor p in 1 2 3 4; do in_part $p && printf $p; done; echo "${'"$3"'-}"' "$1"; }
split_suites=("$IT ARMATURE_INSTALL_PART 3" "$RT ARMATURE_ROOT_UPGRADE_PART 2")
for pair in "${split_suites[@]}"; do
  read -r file var n <<<"$pair"; name=${file##*/}
  for v in '' 0 $((n + 1)) 12 ' 1' '2 ' all; do
    check "$name: $var='$v' fails before any check" part_refused "$file" "$var" "$v"
  done
  want=1234/1/2; [ "$n" != 3 ] || want+=/3
  got=$(parts_of "$file" "" "$var"); for ((p = 1; p <= n; p++)); do got+=/$(parts_of "$file" "$p" "$var"); done
  check "$name: no part runs every part, and each of its $n parts runs only its own" test "$got" = "$want"
done
SP="$Y/sp"; mkdir -p "$SP"; cp "$ROOT/tests/_lib.sh" "$SP/"; echo "split=' other:2 install:4 '" > "$SP/run-all.sh"
sp_run() { env "ARMATURE_INSTALL_PART=$1" bash -c '. "$1/_lib.sh" && split_part ARMATURE_INSTALL_PART && echo "$PART"' - "$SP" 2>&1; }
check "split_part takes a suite's number of parts from run-all.sh" eval '[ "$(sp_run 4)" = 4 ] && [[ $(sp_run 5) == "ARMATURE_INSTALL_PART must be 1 to 4"* ]]'
: > "$SP/run-all.sh"
check "split_part refuses every part when run-all.sh names no number" eval '[[ $(sp_run 1) == "ARMATURE_INSTALL_PART must be"* ]]'
COPY='(^|[;&|{}()[:space:]])(function[[:space:]]+(in_part|split_part)($|[^A-Za-z0-9_])|(in_part|split_part)[[:space:]]*\()|(^|[;&|({[:space:]])PART='
check "the split suites take the part check and in_part from _lib.sh alone" absent -E "$COPY" "$IT" "$RT"
for v in 'in_part() { :; }' '\tin_part() { :; }' '\tsplit_part () { :; }' 'function in_part { :; }' ':;in_part() { :; }' '\tPART=1' ':;PART=1'; do
  printf '%b\n' "$v" > "$Y/copy.sh"
  check "a copy of the part check is found: $v" eval '! absent -E "$COPY" "$Y/copy.sh"'
done
prop_bad_parts() {
  local c pair file var
  seed_rng 20261224
  for c in $(seq 30); do
    gen_text; [[ $TEXT != [12] ]] || TEXT+=$TEXT
    for pair in "${split_suites[@]}"; do
      read -r file var _ <<<"$pair"
      part_refused "$file" "$var" "$TEXT" || { echo "case=$c $var='$TEXT'"; return 1; }
    done
  done
}
check "property: 30 generated part values other than 1 and 2 are each refused by both split suites" prop_bad_parts

RU="$Y/ru"; export RULOG="$Y/ru.log"; mkdir -p "$RU/tests" "$RU/template/.claude" "$RU/.claude" "$RU/.github"
cp "$ROOT/tests/_lib.sh" "$ROOT/tests/run-all.sh" "$RU/tests/"; : > "$RU/.github/CODEOWNERS"; echo 'own review guide' > "$RU/REVIEW.md"
echo '{"permissions":{"deny":["x"]}}' | tee "$RU/.claude/settings.json" > "$RU/template/.claude/settings.json"
echo 'mkdir -p .github/workflows .github/scripts .claude/hooks && touch .github/workflows/check.yml .github/scripts/check.sh .github/scripts/check-patterns.sh REVIEW.md .claude/hooks/cloud-check.sh' > "$RU/install.sh"
git init -q "$RU"
read -ra RU_REAL <<<"$(sed -n 's/^AFFECTED=(\(.*\))$/\1/p' "$RT")"
ru_run() { : > "$RULOG"; env -u ARMATURE_ROOT_UPGRADE_PART "$@" bash "$RU/tests/root_upgrade_test.sh" > "$Y/ru.out" 2>&1; }
ru_partition() {
  local t part want got setup=''
  sed "s/^AFFECTED=(.*)\$/AFFECTED=($*)/" "$RT" > "$RU/tests/root_upgrade_test.sh"
  for t; do echo 'n=${0##*/}; echo "${n%_test.sh}:${ARMATURE_ROOT_UPGRADE_PART-clear}" >> "$RULOG"' > "$RU/tests/${t}_test.sh"; done
  git -C "$RU" add -A && git -C "$RU" -c user.email=t@example.com -c user.name=t -c commit.gpgsign=false commit -q --allow-empty -m stub || return 1
  for part in all 1 2; do
    want=$(for t; do p=2; [ "$t" != harness_guard ] || p=1; [ "$part" != all ] && [ "$part" != "$p" ] || echo "$t"; done)
    if [ "$part" = all ]; then ru_run; else ru_run "ARMATURE_ROOT_UPGRADE_PART=$part"; fi || { cat "$Y/ru.out"; return 1; }
    got=$(sed -n 's/^ok   suite \([a-z0-9_]*\) passes in the upgraded clone$/\1/p' "$Y/ru.out")
    [ "$got" = "$want" ] && [ "$(cat "$RULOG")" = "$(sed '/./s/$/:clear/' <<<"$want")" ] || { echo "part=$part want=$want got=$got"; return 1; }
    got=$(grep '^ok ' "$Y/ru.out" | grep -vE '^ok   (affected )?suite ')
    [ "$part" != all ] || setup=$got
    [ -n "$setup" ] && [ "$got" = "$setup" ] && [ "$(grep -c '^ok   affected suite ' "$Y/ru.out")" = "$(grep -c . <<<"$want")" ] ||
      { echo "part=$part setup checks differ from the whole run"; return 1; }
  done
}
check "root_upgrade_test.sh: the two parts together run every check of the whole suite, part 1 only harness_guard" ru_partition "${RU_REAL[@]}"
prop_ru_parts() {
  local c t names
  seed_rng 20261225
  for c in $(seq 12); do
    names=(); for t in "${RU_REAL[@]}" s1 s2 s3 s4; do [ $((RANDOM % 3)) -eq 0 ] || names+=("$t"); done
    [ "${#names[@]}" -gt 0 ] || names=(s1)
    shuffle
    ru_partition "${names[@]}" || { echo "case=$c list=${names[*]}"; return 1; }
  done
}
check "property: over 12 generated AFFECTED lists every suite, new ones too, runs in exactly one part" eval '[ "${#RU_REAL[@]}" -ge 5 ] && prop_ru_parts'
parts_shape() {
  awk -v parts="${2:-2}" 'function code(t) {
      if (q != "") { if (!match(t, q == "\"" ? "^([^\"\\\\]|\\\\.)*\"" : "^[^\047]*\047")) return ""; t = substr(t, RLENGTH + 1); q = "" }
      gsub(/\\.|"([^"\\]|\\.)*"|\047[^\047]*\047|(^|[ \t;])#.*/, "", t)
      if (match(t, /["\047]/)) { q = substr(t, RSTART, 1); t = substr(t, 1, RSTART - 1) }
      return t
    }
    /^if in_part [0-9]+; then$/ { if ($3 + 0 != s + 1 || s >= parts || q != "" || (s && prev != "fi")) bad = 1; s++; next }
    /^echo "\$pass passed, \$fail failed"/ { if (s != parts || q != "" || prev != "fi") bad = 1; s = parts + 1 }
    !/^[ \t]*#/ && /(\$\(|`).*in_part|\$[{]?[#!]?PART([^A-Za-z0-9_]|$)|\(\(([^)]*[^A-Za-z0-9_])?PART([^A-Za-z0-9_]|$)/ { bad = 1 }
    { opened = q; c = code($0) }
    c ~ /(^|[^A-Za-z0-9_$.-])in_part([^A-Za-z0-9_.=-]|$)/ { bad = 1 }
    c ~ /(^|[^A-Za-z0-9_$.-])(if|elif|while)[ \t]+(![ \t]*(true|:)|false)([^A-Za-z0-9_.=-]|$)/ { bad = 1 }
    c ~ /(^|[^A-Za-z0-9_$.-])until[ \t]+(![ \t]*false|true|:)([^A-Za-z0-9_.=-]|$)/ { bad = 1 }
    c ~ /(^|[^A-Za-z0-9_$.-])(if|elif|while|until)[ \t]*(;|$)|(^|[;&|{(]|then|do|else)[ \t]*false[ \t]*&&/ { bad = 1 }
    { gsub(/(^|[^A-Za-z0-9_$.-])exit[ \t]+[1-9]([ \t;)}&|]|$)/, " ", c) }
    c ~ /(^|[^A-Za-z0-9_$.-])(exit|exec)([^A-Za-z0-9_.=-]|$)/ { bad = 1 }
    /(^|[^_a-z])check "/ { n[s + 0]++ }
    /^export[ \t]/ { if (s >= 1 && s <= parts) bad = 1 }
    s >= 1 && s <= parts && !/^[ \t]*#/ {
      rest = $0
      while (match(rest, /(^|[;&|{()!]|(^|[^A-Za-z0-9_$.-])(then|do|else|if|elif|while|until|time))[ \t]*([^ \t;&|{}()<>"\047=$`\\^!]+[ \t]*\([ \t]*\)|function[ \t]+[^ \t;&|{}()<>]+)/)) {
        f = substr(rest, RSTART, RLENGTH); rest = substr(rest, RSTART + RLENGTH)
        sub(/[ \t]*(\([ \t]*\))?$/, "", f); sub(/^.*[ \t;&|{()!]/, "", f)
        if (f !~ /^[A-Za-z_][A-Za-z0-9_:.-]*$/) bad = 1
        if (!(f in one) || (opened == "" && $0 ~ "^(function[ \t]+" f "|" f "[ \t]*\\()")) one[f] = s
      }
      for (f in one) if (one[f] < s && $0 ~ "(^|[^A-Za-z0-9_$.-])" f "($|[^A-Za-z0-9_=.-])") bad = 1
    }
    { prev = $0 }
    END { for (i = 1; i <= parts; i++) if (!n[i]) bad = 1; exit !(s == parts + 1 && q == "" && !bad && !n[0] && !n[parts + 1]) }' "$1"
}
check "install_test.sh: every check is inside exactly one of the three parts" parts_shape "$IT" 3
printf 'if in_part 1; then\ncheck "a" x\nfi\nif in_part 2; then\ncheck "b" x\nfi\necho "$pass passed, $fail failed"\n' > "$Y/shape.ok"
check "parts_shape accepts a file cut in two" parts_shape "$Y/shape.ok"
sed '/^echo /i if in_part 3; then\ncheck "c" x\nfi' "$Y/shape.ok" > "$Y/shape.three"
check "parts_shape accepts a file cut in three" parts_shape "$Y/shape.three" 3
check "parts_shape refuses a third part where two are expected" eval '! parts_shape "$Y/shape.three"'
parts_shape_three() { parts_shape "$1" 3; }
PS_THREE="$(declare -f parts_shape parts_shape_three)"
for v in '/check "c"/d' '$i check "late" x' '/^if in_part 3/i check "between" x' 's/in_part 3/in_part 2/' '/^if in_part 3/,/^fi/d' \
  '/check "a"/i h() { true; }\n/check "c"/i h' '/check "b"/i h() { true; }\n/check "c"/i h'; do
  mapfile -t edits <<<"${v//'\n'/$'\n'}"
  check "parts_shape refuses in a file of three parts: ${v//'\n'/ and }" edit_refused "$PS_THREE" parts_shape_three "$Y/shape.three" "${edits[@]/#/-e}"
done
PS_FNS="$(declare -f parts_shape)"
for v in '1i check "early" x' '/^if in_part 2/i check "between" x' '$i check "late" x' '/check "b"/d' '/check "a"/i export X=1' '/check "b"/i export X=1'; do
  check "parts_shape refuses the edit: $v" edit_refused "$PS_FNS" parts_shape "$Y/shape.ok" "$v"
done

PF='/check "a"/i h() { true; }'
ps_refused() { check "parts_shape refuses $1" edit_refused "$PS_FNS" parts_shape "$Y/shape.ok" "${@:2}"; }
ps_refused "a part 1 function called in part 2" -e "$PF" -e '/check "b"/i h'
ps_refused "a part 1 function called inside a check in part 2" -e "$PF" -e '/check "b"/s/x$/h/'
ps_refused "a part 1 function defined with the function keyword" -e '/check "a"/i function h { true; }' -e '/check "b"/i h'
check "parts_shape accepts a function of part 1 that part 2 defines again" edit_accepted "$PS_FNS" parts_shape "$Y/shape.ok" -e "$PF" -e '/check "b"/i h() { false; }; h'
check "parts_shape accepts a part 1 line that only quotes a definition" edit_accepted "$PS_FNS" parts_shape "$Y/shape.ok" -e "/check \"a\"/i grep '^h()' x" -e '/check "b"/i h'
both_ways() {
  ps_refused "a part 1 function $1, called in part 2" -e "/check \"a\"/i $2" -e "/check \"b\"/i $3"
  check "parts_shape accepts a part 1 function $1 that part 2 does not call" edit_accepted "$PS_FNS" parts_shape "$Y/shape.ok" "/check \"a\"/i $2"
}
both_ways "defined after then" 'if true; then h() { :; }; fi' h
both_ways "defined after do" 'for x in 1; do h() { :; }; done' h
both_ways "defined after else" 'if x; then :; else h() { :; }; fi' h
both_ways "defined after an opening bracket" '(h() { :; }; h)' h
both_ways "defined in a case arm" 'case x in x) h() { :; };; esac' h
both_ways "with a hyphen in its name" 'my-h() { :; }' my-h
both_ways "with blanks inside its brackets" 'h ( ) { :; }' h
ps_refused "a definition with a name that cannot be judged" '/check "a"/i a+b() { :; }'
ps_refused "a use before its redefinition on one line" -e "$PF" -e '/check "b"/i h; h() { false; }'
ps_refused "a redefinition that may not run" -e "$PF" -e '/check "b"/i x && h() { false; }' -e '/check "b"/i h'
for v in 'exit 0' 'exit' '[ -n x ] && exit 0' 'true || exit $?' 'if x; then exit; fi' "x; exit 0 $M exit 1" \
  'exit 256' 'exec true' 'if false; then' 'if ! true; then' 'while false; do' 'until true; do' 'false && {' 'elif false; then' 'if "false"; then'; do
  ps_refused "in part 2: $v" "/check \"b\"/i\\  $v"
  ps_refused "in part 1: $v" "/check \"a\"/i\\  $v"
done
ps_refused "a redefinition that is only text in a string" -e "$PF" -e "/check \"b\"/i x='one" -e "/check \"b\"/i h() { :; }'" -e '/check "b"/i h'
ps_refused "a quote left open at the end of a part" '/check "b"/i x="open'
ps_refused "a string that runs from part 1 into part 2" -e "/check \"a\"/i x='one" -e "/check \"b\"/i two'"
ps_refused "a quote left open after the summary" '$a x="open'
ps_refused "an exit 0 after the close of a string of two lines" -e "/check \"b\"/i x='one" -e "/check \"b\"/i two'; exit 0"
for v in 'x || exit 1' "printf 'exit 0\\\\n' > x" "echo \"if false; then\" $M exit 0" 'x --exit-code $on_exit' "x=\$(y) $M it's; exit"; do
  check "parts_shape accepts in part 2: $v" edit_accepted "$PS_FNS" parts_shape "$Y/shape.ok" "/check \"b\"/i $v"
done
check "parts_shape accepts a string of two lines that holds exit 0" edit_accepted "$PS_FNS" parts_shape "$Y/shape.ok" -e "/check \"b\"/i x='one" -e "/check \"b\"/i exit 0'"
for v in 'x="$(in_part 2 && echo y)"; [ -z "$x" ] || check "zz" true' '[ "$PART" = 2 ] && check "zz" true' 'x="`in_part 2 && echo y`"' 'x="${PART:-}"' '((PART == 2)) && check "zz" true' \
  '  if in_part 2; then check "zz" true; fi' '  if in_part 2; then' 'if in_part 4; then check "zz" true; fi' 'in_part 1 && check "zz" true' 'x; in_part 1 || :'; do
  check "parts_shape refuses another use of in_part or PART: $v" edit_refused "$PS_THREE" parts_shape_three "$Y/shape.three" "/check \"c\"/i\\$v"
done
check "parts_shape accepts in_part in a comment or in quoted text" edit_accepted "$PS_THREE" parts_shape_three "$Y/shape.three" -e $'/check "c"/i \043 in_part 2' -e "/check \"c\"/i x='in_part 2' y=\"in_part 1\""
check "parts_shape refuses a missing file" eval '! parts_shape "$Y/shape.none" 2>/dev/null'
check "parts_shape refuses an empty file" eval '! parts_shape "$Y/abs.empty"'

check "bash job: every seeded decoy or spelling at every line of the job is refused exactly when it changes what the job runs" eval 'sweep_ok bash "$sweep_bash" || { cat "$Y/sweep.bash"; false; }'
check "check.yml: every seeded decoy or spelling at every line of the file is refused exactly when it changes what runs" eval '[ "$(wc -w <<<"$CY_IN_RUN")" -eq 30 ] && sweep_ok check_yml "$sweep_check" || { cat "$Y/sweep.check_yml"; false; }'
check "property: over 100 generated comments and uses: lines, refused exactly when not a plain pinned line or uses is a word of it" eval 'wait "$word_check" 2>/dev/null; cat "$Y/sweep.word"; [ "$(cat "$Y/sweep.word.rc" 2>/dev/null)" = 0 ]'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
