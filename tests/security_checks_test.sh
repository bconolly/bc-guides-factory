#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HU="$ROOT/template/.github/scripts/check-hidden-unicode.sh"
ND="$ROOT/template/.github/scripts/check-new-deps.py"
W="$ROOT/template/.github/workflows/ci.yml"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1
R=$(mktemp -d); trap 'rm -rf "$R"' EXIT
newrepo() { rm -rf "$R/$1"; mkdir -p "$R/$1"; cd "$R/$1" && git init -q && git config user.email t@example.com && git config user.name t && git config commit.gpgsign false; }
rc() { "$@" >/dev/null 2>&1; echo $?; }

newrepo hu
printf 'fn main() {}\n' > ok.rs
printf 'family \xf0\x9f\x91\xa8\xe2\x80\x8d\xf0\x9f\x91\xa9\n' > ui.tsx
printf '\xef\xbb\xbfleading byte order mark\n' > bom.md
head -c 2000 /dev/urandom > blob.bin
git add -A
check "hidden unicode: a clean repo passes (emoji joiner in code, leading BOM, binary file)" [ "$(rc bash "$HU")" = 0 ]
printf 'let a = 1; // \xe2\x80\xae x\n' > bidi.rs; git add bidi.rs
check "hidden unicode: a bidi override in code fails" [ "$(rc bash "$HU")" = 1 ]
check "hidden unicode: the report names file, line and code point" bash -c "bash '$HU' 2>/dev/null | grep -qx 'bidi.rs:1:15: U+202E RLO'"
git rm -q --cached bidi.rs; rm bidi.rs
printf 'Be helpful\xe2\x80\x8b.\n' > CLAUDE.md; git add CLAUDE.md
check "hidden unicode: a zero-width space in CLAUDE.md fails" [ "$(rc bash "$HU")" = 1 ]
git rm -q --cached CLAUDE.md; rm CLAUDE.md
mkdir -p .claude/skills/x && printf 'ok \xf3\xa0\x81\x81\n' > .claude/skills/x/SKILL.md; git add -A
check "hidden unicode: a tag character in a skill fails" [ "$(rc bash "$HU")" = 1 ]
git rm -rq --cached .claude; rm -rf .claude
printf 'a\0b \xe2\x80\x8b\n' > AGENTS.md; git add AGENTS.md
check "hidden unicode: a NUL byte does not hide an instruction file" [ "$(rc bash "$HU")" = 1 ]
git rm -q --cached AGENTS.md; rm AGENTS.md
printf 'x\xf3\xa0\x84\x80\n' > vs.ts; git add vs.ts
check "hidden unicode: a variation selector supplement character in code fails" [ "$(rc bash "$HU")" = 1 ]
git rm -q --cached vs.ts; rm vs.ts
printf 'x \xe2\x80\x8b\n' > untracked.md
check "hidden unicode: untracked files are not scanned by default" [ "$(rc bash "$HU")" = 0 ]
check "hidden unicode: a file named on the command line is scanned" [ "$(rc bash "$HU" untracked.md)" = 1 ]
check "hidden unicode: an unknown option is a usage error" [ "$(rc bash "$HU" --bogus)" = 2 ]
check "hidden unicode: a missing file is an error" [ "$(rc bash "$HU" nope.md)" = 2 ]
check "hidden unicode: the factory repo itself is clean" bash -c "cd '$ROOT' && bash '$HU' >/dev/null"

newrepo hb
mkdir -p .github/workflows .github/scripts .claude/hooks sub/.github .cursor .GitHub x.github docs/plan src
breaks=($'\r' $'\xc2\x85' $'\xe2\x80\xa8' $'\xe2\x80\xa9')
break_names=('U+000D LONE CARRIAGE RETURN' 'U+0085 NEXT LINE' 'U+2028 LINE SEPARATOR' 'U+2029 PARAGRAPH SEPARATOR')
reports() { local out code; out=$(bash "$HU" "${@:3}" 2>"${ERR:-/dev/null}"); code=$?; [ "$code" = "$1" ] && [ "$out" = "$2" ]; }
passes() { reports 0 '' "$@"; }
sorted_reports() { [ "$(bash "$HU" "${@:2}" 2>/dev/null | LC_ALL=C sort)" = "$(LC_ALL=C sort <<<"$1")" ]; }
for i in 0 1 2 3; do
  for f in .github/workflows/a.yml .claude/hooks/a.sh; do
    printf 'ok\nab %scd\n' "${breaks[i]}" > "$f"
    check "hidden breaks: ${break_names[i]} in ${f%%/*} is reported with line and column" reports 1 "$f:2:4: ${break_names[i]}" "$f"
  done
done
f=.github/scripts/b.sh
printf 'a\nbc\r' > "$f"
check "hidden breaks: a CR at the very end of a file is a lone CR" reports 1 "$f:2:3: ${break_names[0]}" "$f"
printf 'a\r\r\nb\r\n' > "$f"
check "hidden breaks: CR CR LF holds exactly one lone CR" reports 1 "$f:1:2: ${break_names[0]}" "$f"
printf 'a\xc2\x85b\xe2\x80\xa8c\n' > "$f"
check "hidden breaks: two on one line keep their own columns" reports 1 "$f:1:2: ${break_names[1]}"$'\n'"$f:1:4: ${break_names[2]}" "$f"
printf '\xef\xbb\xbfa\r\nb\r\n' > "$f"
check "hidden breaks: CRLF line endings pass, with a leading BOM" passes "$f"
printf '\xef\xbb\xbfa\rb\n' > "$f"
check "hidden breaks: the column is counted after a leading BOM" reports 1 "$f:1:2: ${break_names[0]}" "$f"
printf 'caf\xe9 \x85 \xa8 \xe2\x80 end\n' > "$f"
check "hidden breaks: raw bytes that are not UTF-8 invent no match" passes "$f"
printf '\xc2\r \xff\xc2\x85 and some plain text\n' > "$f"
check "hidden breaks: a broken byte before a CR or U+0085 does not hide it" reports 1 "$f:1:2: ${break_names[0]}"$'\n'"$f:1:5: ${break_names[1]}" "$f"

pad='and then a long enough run of plain text that the file does not count as binary'
for bad in $'\x80' $'\xc0' $'\xf5' $'\xff'; do
  printf '%s\xe2\x80\xa8 %s\xe2\x80\xae %s\n' "$bad" "$bad" "$pad$pad" > "$f"
  check "hidden breaks: the byte $(printf '%02X' "'$bad") does not swallow the character after it" reports 1 "$f:1:2: ${break_names[2]}"$'\n'"$f:1:5: U+202E RLO" "$f"
done

png() { printf '\x89PNG\r\n\x1a\n\0\0\0\rIHDR\r\xc2\x85\xe2\x80\xa8\0\0' > "$1"; }
png .github/logo.png; png .claude/hooks/shot.png; cp .github/logo.png .github/blob
check "hidden breaks: images and binary files under .github and .claude still pass" passes .github/logo.png .claude/hooks/shot.png .github/blob
pdf() { { printf '%s' "$2"; printf '%% %s\n' "$pad" "$pad" "$pad" "$pad" "$pad" "$pad" "$pad"; printf 'stream\nab\x8a\rcd\nendstream\n'; } > "$1"; }
mkdir -p .claude/skills/x
pdf .claude/skills/x/syn.pdf $'%PDF-1.4\n'; pdf .github/d.PDF $'%PDF-1.7\n'
check "hidden breaks: the sample PDF is text to -B, so only the PDF rule can pass it" perl -e 'exit(-B $ARGV[0] ? 1 : 0)' .claude/skills/x/syn.pdf
check "hidden breaks: a PDF with a long plain header and a CR in a stream passes" passes .claude/skills/x/syn.pdf .github/d.PDF
for f in .claude/no-header.pdf .claude/header-only.sh .claude/late.pdf .claude/x.pdf.sh; do
  case $f in *no-header*) pdf "$f" '' ;; *late*) pdf "$f" $'\n%PDF-1.4\n' ;; *) pdf "$f" $'%PDF-1.4\n' ;; esac
  check "hidden breaks: ${f##*/} is not a PDF by both name and header, so its CR is reported" bash -c 'bash "$1" "$2" 2>/dev/null | grep -q "U+000D LONE CARRIAGE RETURN"' _ "$HU" "$f"
done
f=.claude/old.pdf; pdf "$f" $'%PDF-1.4\n\xe2\x80\x8b\n'
check "hidden breaks: a real PDF is not scanned for the other characters" passes "$f"
f=.github/scripts/accents.sh
{ printf '# \xff'; printf '\xc3\xa9%.0s' {1..300}; printf '\necho ok\rrun\n'; } > "$f"
check "hidden breaks: the sample script counts as binary to -B and holds no NUL" bash -c 'perl -e '"'"'exit(-B $ARGV[0] ? 0 : 1)'"'"' "$1" && [ "$(tr -dc "\000" < "$1" | wc -c)" = 0 ]' _ "$f"
check "hidden breaks: many accented letters and a stray byte do not hide a lone CR in a script" reports 1 "$f:2:8: ${break_names[0]}" "$f"
f=.cursor/x.json; printf '{"a":"\xe2\x80\x8b"}\n' > "$f"
check "hidden unicode: a zero-width space in a .cursor file fails" reports 1 "$f:1:7: U+200B ZERO WIDTH SPACE" "$f"

for f in .github/workflows/n.yml .claude/n.YAML; do
  printf 'a\0\rb\n' > "$f"
  check "hidden breaks: a NUL does not hide a lone CR in ${f##*/}" reports 1 "$f:1:3: ${break_names[0]}" "$f"
done
printf 'a\0\xff \xe2\x80\x8bb\r' > .github/blob
check "hidden breaks: a binary file under .github is still scanned for the other characters" reports 1 '.github/blob:1:5: U+200B ZERO WIDTH SPACE' .github/blob

others=(docs/plan/n.md CLAUDE.md AGENTS.md .mcp.json .cursor/r.mdc .GitHub/w.yml x.github/w.yml .github.yml src/w.yml '.github\w.rs')
for f in "${others[@]}"; do printf 'a\rb\xc2\x85c\xe2\x80\xa8d\xe2\x80\xa9\n' > "$f"; done
check "hidden breaks: nothing changes outside folders named .github or .claude" passes "${others[@]}"
f=sub/.github/w.txt; printf 'a\r' > "$f"
check "hidden breaks: a .github folder at any depth is covered" reports 1 "$f:1:2: ${break_names[0]}" "$f"
rm -rf ./* .[!g]* .github sub
mkdir -p .github && printf 'a\r' > '.github/a b.sh' && printf 'a\r' > $'.github/c\nd.sh' && git add -A
check "hidden breaks: tracked names with spaces and newlines are scanned" reports 1 ".github/a b.sh:1:2: ${break_names[0]}"$'\n'".github/c\\x0Ad.sh:1:2: ${break_names[0]}"

seed_rng $((RANDOM + 1))
mkdir -p .github/p .claude/p
tokens=(a b ' ' : - $'\t' $'\xc3\xa9' $'\xf0\x9f\x98\x80' $'\xc2\x84' $'\xe2\x80\xa7' $'\n' $'\r\n' $'\n' $'\r\n')
dirs=(.github/p .claude/p); exts=(yml yaml sh md json)
bad_bytes=('' '' $'\x80' $'\xe2' $'\xff')
tail_pad=$(printf '%s' "$pad$pad$pad$pad")
clean=(); dirty=(); want=()
for c in {1..200}; do
  n=$((RANDOM % 30)); at=$((RANDOM % (n + 1))); b=$((RANDOM % 4))
  text=(); for ((i = 0; i < n; i++)); do pick "${tokens[@]}"; text+=("$PICK"); done
  head=("${text[@]:0:at}"); tail=("${text[@]:at}")
  pick "${bad_bytes[@]}"; [ -z "$PICK" ] || head+=("$PICK")
  line=1; col=1
  for t in "${head[@]}"; do case $t in *$'\n') line=$((line + 1)); col=1 ;; *) col=$((col + 1)) ;; esac; done
  pick "${dirs[@]}"; d=$PICK; pick "${exts[@]}"; e=$PICK
  printf '%s' "${head[@]}" "${tail[@]}" "$tail_pad" > "$d/$c-ok.$e"; clean+=("$d/$c-ok.$e")
  printf '%s' "${head[@]}" "${breaks[b]}" "${tail[@]}" "$tail_pad" > "$d/$c-bad.$e"; dirty+=("$d/$c-bad.$e")
  [ "$b" = 0 ] && [ "${text[at]:-}" = $'\n' ] || want+=("$d/$c-bad.$e:$line:$col: ${break_names[b]}")
done
check "hidden breaks property: the generator made both reported and CRLF-forming cases" test "${#want[@]}" -gt 150
check "hidden breaks property: the same text with only LF or CRLF passes" passes "${clean[@]}"
check "hidden breaks property: one inserted break is reported at its line and column" sorted_reports "$(printf '%s\n' "${want[@]}")" "${dirty[@]}"

newrepo media
mkdir -p .github docs/plan/mockups src
sig_png=$'\x89PNG\r\n\x1a\n'; sig_jpg=$'\xff\xd8\xff'; sig_webp=$'RIFF\x24\x01\n\x03WEBP'; sig_pdf='%PDF-'
payload=$'ab \xe2\x80\xae \xc2\xad\rcd\n'
real=(); fake=()
for spec in png:png jpg:jpg jpeg:jpg PNG:png Jpg:jpg gif:gif87 gif:gif89 webp:webp WebP:webp pdf:pdf PDF:pdf; do
  case ${spec#*:} in gif87) head=GIF87a ;; gif89) head=GIF89a ;; *) v=sig_${spec#*:}; head=${!v} ;; esac
  for d in .github docs/plan/mockups src; do
    f=$d/${spec#*:}.${spec%:*}; printf '%s' "$head" "$payload" > "$f"; real+=("$f")
  done
done
check "hidden media: a real PNG, JPEG, GIF, WebP or PDF passes in any folder" passes "${real[@]}"
fake_file() { printf '%s' "$2" "$payload" > ".github/$1"; fake+=(".github/$1"); }
for e in png jpg jpeg gif webp pdf; do fake_file "name-only.$e" 'plain '; done
for v in "$sig_png" "$sig_jpg" GIF89a "$sig_webp" "$sig_pdf"; do fake_file "bytes-only-${#fake[@]}.sh" "$v"; fake_file "bytes-only-${#fake[@]}" "$v"; done
fake_file gif-bytes.png GIF89a
fake_file png-bytes.jpg "$sig_png"
fake_file pdf-bytes.webp "$sig_pdf"
fake_file short.png $'\x89PNG\r\n\x1a '
fake_file short.jpg $'\xff\xd8 '
fake_file short.gif 'GIF88a'
fake_file riff-only.webp 'RIFF1234WAVE'
fake_file webp-only.webp 'ABCD1234WEBP'
fake_file short.pdf '%PDF '
fake_file late.gif ' GIF89a'
fake_file image.svg '<svg xmlns="http://www.w3.org/2000/svg">'
fake_file real.png.md "$sig_png"
flagged() { bash "$HU" "$@" 2>/dev/null | grep 'U+202E RLO' | sed 's/:[0-9]*:[0-9]*: U+.*//' | LC_ALL=C sort -u; }
all_flagged() { [ "$(flagged "$@")" = "$(printf '%s\n' "$@" | LC_ALL=C sort -u)" ]; }
check "hidden media: a name alone, bytes alone, a mismatch or an SVG is still checked" all_flagged "${fake[@]}"

seed_rng $((RANDOM + 1))
rm -rf .github/* docs; mkdir -p .github/p docs/plan/mockups
exts=(png jpg jpeg gif webp pdf svg sh PNG Gif)
kinds=(png jpg gif webp pdf none)
tokens=(a ' ' $'\n' $'\xc3\xa9' $'\xff' $'\x89' PNG GIF89a WEBP %PDF-)
files=(); want=()
for c in {1..200}; do
  pick "${exts[@]}"; e=$PICK; pick "${kinds[@]}"; k=$PICK
  [ $((c % 2)) = 0 ] || { k=${e,,}; k=${k/jpeg/jpg}; case $k in svg|sh) k=none ;; esac; }
  case $k in gif) pick GIF87a GIF89a; head=$PICK ;; none) head= ;; *) v=sig_$k; head=${!v} ;; esac
  cut=0; [ -z "$head" ] || [ $((RANDOM % 4)) != 0 ] || cut=1
  [ "$cut" = 0 ] || head=${head:0:$((${#head} - 1))}
  body=(); for ((i = RANDOM % 8; i > 0; i--)); do pick "${tokens[@]}"; body+=("$PICK"); done
  d=.github/p; [ $((c % 3)) != 0 ] || d=docs/plan/mockups
  f=$d/$c.$e; printf '%s' "$head" ' ' "${body[@]}" $'\n\xe2\x80\xae\n' > "$f"; files+=("$f")
  t=${e,,}; [ "${t/jpeg/jpg}" = "$k" ] && [ "$cut" = 0 ] || want+=("$f")
done
check "hidden media property: the generator made both skipped and checked cases" test "${#want[@]}" -gt 50 -a "${#want[@]}" -lt 150
check "hidden media property: a file is skipped only when its name and first bytes say the same type" \
  test "$(flagged "${files[@]}")" = "$(printf '%s\n' "${want[@]}" | LC_ALL=C sort -u)"

newrepo stray
rlo=$'\xe2\x80\xae'; zwsp=$'\xe2\x80\x8b'
long=$(printf '%s' "$pad" "$pad" "$pad" "$pad" "$pad" "$pad" "$pad" "$pad" "$pad" "$pad" "$pad" "$pad" "$pad" "$pad")
printf '%s\nab \xff%s\n' "$long" "$rlo" > a.rs
check "hidden stray: a stray byte does not hide a bidi control in code" reports 1 'a.rs:2:5: U+202E RLO' a.rs
printf '%s\nab \xff%s\n' "$long" "$zwsp" > a.md
check "hidden stray: nor a zero-width space in an instruction file outside .github and .claude" reports 1 'a.md:2:5: U+200B ZERO WIDTH SPACE' a.md
printf '%s\ncaf\xe9 na\xefve \xad \x85 \xa8 \x93q\x94 \xa9\r\n' "$long" > latin.md; cp latin.md latin.py
check "hidden stray: Latin-1 and Windows-1252 text gives no report" passes latin.md latin.py
printf 'ab \xff%s\n' "$rlo" > short.md
check "hidden stray: a short instruction file that counts as binary" reports 1 'short.md:1:5: U+202E RLO' short.md
cp short.md s.rs
check "hidden stray: a short code file with a stray byte and no NUL is scanned" reports 1 's.rs:1:5: U+202E RLO' s.rs
printf '\0%s\n' "$rlo" > nul.rs
check "hidden stray: a NUL byte alone does not make a text file binary" reports 1 'nul.rs:1:2: U+202E RLO' nul.rs
printf '\0\xff%s\n' "$rlo" > both.rs
check "hidden stray: a code file that is binary with a NUL byte is skipped" passes both.rs
printf '%8000s\0\n%s\n' '' "$rlo" > late.rs
check "hidden stray: a NUL byte after the first 8000 does not make code binary" reports 1 'late.rs:2:1: U+202E RLO' late.rs
printf '\xd0\x9f\xd1\x80\xd0\xb8\xd0\xb2\xd0\xb5\xd1\x82 \xd0\xbc\xd0\xb8\xd1\x80 \xff%s\n' "$rlo" > CLAUDE.md
check "hidden stray: a one line instruction file in another script" reports 1 'CLAUDE.md:1:13: U+202E RLO' CLAUDE.md

seed_rng $((RANDOM + 1))
tokens=(a b ' ' : - $'\t' $'\xc3\xa9' $'\xf0\x9f\x98\x80' $'\n' $'\r\n')
uncombinable=($'\x80' $'\xbf' $'\xc0' $'\xf5' $'\xff' $'\xe9 ' $'\xe2 ')
bidis=($'\xe2\x80\xaa' $'\xe2\x80\xae' $'\xe2\x81\xa6' $'\xe2\x81\xa9')
bidi_names=('U+202A LRE' 'U+202E RLO' 'U+2066 LRI' 'U+2069 PDI')
exts=(rs ts py md json); mkdir p
clean=(); dirty=(); want=()
for c in {1..200}; do
  n=$((RANDOM % 20)); at=$((RANDOM % (n + 1))); b=$((RANDOM % 4)); side=$((RANDOM % 3))
  text=(); for ((i = 0; i < n; i++)); do pick "${tokens[@]}"; text+=("$PICK"); done
  head=("${text[@]:0:at}"); tail=("${text[@]:at}")
  pick "${uncombinable[@]}"; [ "$side" = 1 ] || head+=("$PICK")
  pick "${uncombinable[@]}"; [ "$side" = 0 ] || tail=("$PICK" "${tail[@]}")
  short=$((c % 2)); line=$((2 - short)); col=1
  for t in "${head[@]}"; do case $t in *$'\n') line=$((line + 1)); col=1 ;; ?' ') col=$((col + 2)) ;; *) col=$((col + 1)) ;; esac; done
  pick "${exts[@]}"; e=$PICK
  prefix=$long$'\n'; [ "$short" = 0 ] || { prefix=; }
  printf '%s' "$prefix" "${head[@]}" "${tail[@]}" > "p/$c-ok.$e"; clean+=("p/$c-ok.$e")
  printf '%s' "$prefix" "${head[@]}" "${bidis[b]}" "${tail[@]}" > "p/$c-bad.$e"; dirty+=("p/$c-bad.$e")
  want+=("p/$c-bad.$e:$line:$col: ${bidi_names[b]}")
done
check "hidden stray property: stray bytes alone are not reported" passes "${clean[@]}"
check "hidden stray property: a bidi control beside stray bytes is reported at its line and column" sorted_reports "$(printf '%s\n' "${want[@]}")" "${dirty[@]}"

newrepo names
nl=$'bad\nname.md'; printf 'a %s\n' "$rlo" > "$nl"
check "hidden names: a newline in a reported name is escaped" reports 1 'bad\x0Aname.md:1:3: U+202E RLO' "$nl"
u=$'caf\xc3\xa9 \xe2\x80\xa7 \\n.md'; cp "$nl" "$u"
check "hidden names: a UTF-8 name with a space and a backslash is printed as it is" reports 1 "$u:1:3: U+202E RLO" "$u"
ln -s nowhere $'li\nnk'
ERR=/dev/stdout check "hidden names: the symbolic link message is one line" reports 0 'check-hidden-unicode: skipping li\x0Ank (symbolic link)' $'li\nnk'
ERR=/dev/stdout check "hidden names: the not-a-file message is one line, with no extra warning" reports 2 'check-hidden-unicode: no\x0D\x1B[2Jpe is not a regular file' $'no\r\e[2Jpe'
printf 'x\n' > $'no\nread'; chmod 000 $'no\nread'
if [ ! -r $'no\nread' ]; then
  ERR=/dev/stdout check "hidden names: the cannot-read message is one line" reports 2 'check-hidden-unicode: cannot read no\x0Aread' $'no\nread'
fi
rm -f -- *

names=('::error::x.md' $' \xc2\xa0::warning::y.md' $'\xcd\x8f::a.md' $'\xef\xb8\x8f::b.md' 'a##[error]z.md' 'a:::b.md' 'a:b.md' ':')
shown_names=('\x3A:error\x3A:x.md' $' \xc2\xa0''\x3A:warning\x3A:y.md' '\xCD\x8F\x3A:a.md' '\xEF\xB8\x8F\x3A:b.md' 'a#\x23[error]z.md' 'a\x3A\x3A:b.md' 'a:b.md' '\x3A')
for n in "${names[@]}"; do printf '%s\n' "$rlo" > "$n"; done
check "hidden names: no report line holds a workflow command, wherever the name puts it" reports 1 "$(printf '%s:1:1: U+202E RLO\n' "${shown_names[@]}")" "${names[@]}"
hidden=$'a\xe2\x80\xaeb\xe2\x80\x8bc\xef\xbb\xbfd\xd8\x9ce\xf3\xa0\x81\x81f\x80g\x9fh\xed\xa0\x80.md'
printf '%s\n' "$rlo" > "$hidden"
check "hidden names: bidi, zero-width and lone C1 bytes in a name are shown escaped" reports 1 'a\xE2\x80\xAEb\xE2\x80\x8Bc\xEF\xBB\xBFd\xD8\x9Ce\xF3\xA0\x81\x81f\x80g\x9Fh'$'\xed\xa0''\x80.md:1:1: U+202E RLO' "$hidden"
ignorable=$'a\xcd\x8fb\xef\xb8\x8f.md'; printf '%s\n' "$rlo" > "$ignorable"
check "hidden names: default-ignorable characters in a name are shown escaped" reports 1 'a\xCD\x8Fb\xEF\xB8\x8F.md:1:1: U+202E RLO' "$ignorable"
printf 'a\xcd\x8fb\xef\xb8\x8f\xe3\x85\xa4\n' > CLAUDE.md
check "hidden names: the same characters in file content are not newly reported" passes CLAUDE.md
rm -f -- *

name_tokens=(a b ' ' . $'\xc3\xa9' $'\xf0\x9f\x98\x80' $'\n' $'\r' $'\t' $'\e' $'\x01' $'\x7f' $'\xc2\x85' $'\xc2\x9b' $'\xe2\x80\xa8' $'\xe2\x80\xa9' $'\xe2\x80\xae' $'\xe2\x80\x8b' $'\x80' $'\x9b' $'\xcd\x8f' $'\xef\xb8\x8f' $'\xe3\x85\xa4')
shown_tokens=(a b ' ' . $'\xc3\xa9' $'\xf0\x9f\x98\x80' '\x0A' '\x0D' '\x09' '\x1B' '\x01' '\x7F' '\xC2\x85' '\xC2\x9B' '\xE2\x80\xA8' '\xE2\x80\xA9' '\xE2\x80\xAE' '\xE2\x80\x8B' '\x80' '\x9B' '\xCD\x8F' '\xEF\xB8\x8F' '\xE3\x85\xA4')
files=(); want=()
for c in {1..100}; do
  name="$c-"; shown="$c-"
  for ((i = RANDOM % 8; i >= 0; i--)); do k=$((RANDOM % ${#name_tokens[@]})); name+=${name_tokens[k]}; shown+=${shown_tokens[k]}; done
  printf '%s\n' "$rlo" > "$name"; files+=("$name"); want+=("$shown:1:1: U+202E RLO")
done
check "hidden names property: every report is exactly one line, with the name escaped" sorted_reports "$(printf '%s\n' "${want[@]}")" "${files[@]}"

newrepo enc
utf16() { iconv -f UTF-8 -t UTF-16LE > "$1"; }
printf '*.rs text working-tree-encoding=UTF-16LE\n*.yml text working-tree-encoding=UTF-16LE eol=crlf\n' > .gitattributes
mkdir -p sub .github
odd=$'sub/a b:\xc3\xa9\n*.rs'
for f in x.rs "$odd"; do printf 'a %s\n' "$rlo" | utf16 "$f"; done
printf 'a: 1\r\n' | utf16 .github/ok.yml
git add -A
both="$(printf '%s\n' 'sub/a b:'$'\xc3\xa9''\x0A*.rs:1:3: U+202E RLO' 'x.rs:1:3: U+202E RLO')"
check "hidden encoding: the run with no file list checks the text the commit holds" reports 1 "$both"
check "hidden encoding: so does a file list, with special characters in a name" reports 1 "$both" "$odd" x.rs
cd sub
check "hidden encoding: a file list given from a subfolder" reports 1 '../x.rs:1:3: U+202E RLO' ../x.rs
cd "$R"
check "hidden encoding: an absolute path given from outside the repository" reports 1 "$R/enc/x.rs:1:3: U+202E RLO" "$R/enc/x.rs"
printf 'a %s\n' "$rlo" > "$R/outside.rs"
check "hidden encoding: a file outside any repository is read as it is" reports 1 "$R/outside.rs:1:3: U+202E RLO" "$R/outside.rs"
cd "$R/enc"
check "hidden encoding: CRLF in the checkout of an index text with LF passes" passes .github/ok.yml
printf 'a %s\n' "$rlo" > new.rs
check "hidden encoding: an untracked file is read from the checkout" reports 1 'new.rs:1:3: U+202E RLO' new.rs
printf 'a: 1\xe2\x80\xa8b: 2\r\n' | utf16 .github/bad.yml; git add .github/bad.yml
check "hidden encoding: line breaks are judged on the text the commit holds" reports 1 ".github/bad.yml:1:5: ${break_names[2]}" .github/bad.yml
blob=$(git rev-parse :x.rs); rm -f ".git/objects/${blob:0:2}/${blob:2}"
ERR=/dev/stdout check "hidden encoding: a file that cannot be read from the index is an error" reports 2 'check-hidden-unicode: cannot read x.rs from the git index' x.rs
printf 'gitdir: /nonexistent\n' > sub/.git; printf 'ok\n' > sub/ok.txt
ERR=/dev/stdout check "hidden encoding: a repository that git cannot read is an error" reports 2 "check-hidden-unicode: cannot read the git index in $R/enc/sub" sub/ok.txt

raw() { git update-index --add --cacheinfo "100644,$(printf "$2" | git hash-object -w --no-filters --stdin),$1"; }
cloned() { git commit -qm raw && git clone -q . "$R/$1" && cd "$R/$1"; }
newrepo cp-src
raw .gitattributes '*.rs text working-tree-encoding=WINDOWS-1252\n*.yml text working-tree-encoding=WINDOWS-1252\n'
raw a.rs 'x \xc3\xa2\xe2\x82\xac\xc2\xae\n'
raw .github/w.yml 'a: \xc3\xa2\xe2\x82\xac\xc2\xa8b\n'
cloned cp
check "hidden encoding: a bidi control only the checkout holds is reported" reports 1 'a.rs:1:3: U+202E RLO' a.rs
check "hidden encoding: so is a line break only the checkout holds" reports 1 ".github/w.yml:1:4: ${break_names[2]}" .github/w.yml

newrepo same-src
raw .gitattributes '*.rs working-tree-encoding=UTF-8\n'
raw a.rs 'a \xe2\x80\xae\n'
cloned same
check "hidden encoding: one character in both texts is reported once" reports 1 'a.rs:1:3: U+202E RLO'

wide='working-tree-encoding=UTF-16LE'
for layout in root sub macro; do
  newrepo "$layout-src"; f=a.rs
  case $layout in
    root) raw .gitattributes "* $wide\n" ;;
    sub) f=sub/a.rs; raw sub/.gitattributes "* $wide\n" ;;
    macro) raw .gitattributes "[attr]enc $wide\n*.rs enc\n.gitattributes enc\n" ;;
  esac
  raw "$f" 'a \xe2\x80\xae\n'
  cloned "$layout"
  check "hidden encoding: attributes that are encoded on disk are read from the index ($layout)" reports 1 "$f:1:3: U+202E RLO"
done

spelled() { printf "$1" | iconv -f UTF-16LE -t UTF-8; }
newrepo spell-src
raw .gitattributes '*.sh working-tree-encoding=UTF-16LE\n*.yml working-tree-encoding=UTF-16LE\n'
cr=$(spelled '#_harmless_note_1\recho_evil_run\n#_file_end_xx\n')
ls_=$(spelled '#_note\xe2\x80\xa8echo_evil\n#_end_xx\n')
nul=$(spelled '#\0_harmless_note_1\recho_evil_run_\n')
for e in sh yml; do raw ".github/cr.$e" "$cr"; raw ".github/ls.$e" "$ls_"; raw ".github/nul.$e" "$nul"; done
cloned spell
for e in sh yml; do
  check "hidden encoding: a lone CR spelled by committed text is reported (.$e)" reports 1 ".github/cr.$e:1:18: ${break_names[0]}" ".github/cr.$e"
  check "hidden encoding: so is U+2028 (.$e)" reports 1 ".github/ls.$e:1:7: ${break_names[2]}" ".github/ls.$e"
  check "hidden encoding: a NUL byte beside it does not hide it (.$e)" reports 1 ".github/nul.$e:1:18: ${break_names[0]}" ".github/nul.$e"
done

newrepo twice-src
raw .gitattributes '*.yml working-tree-encoding=UTF-16 eol=crlf\n*.sh working-tree-encoding=UTF-32LE\n'
raw .github/a.yml 'a\rb\n'
raw .github/a.sh 'a\rb\n'
cloned twice
for e in sh yml; do
  check "hidden encoding: a lone CR in the text of a wide file is reported once (.$e)" reports 1 ".github/a.$e:1:2: ${break_names[0]}" ".github/a.$e"
done

newrepo removed-src
raw .gitattributes '*.sh working-tree-encoding=UTF-16LE\n'
head=$(spelled '#_\xc3\xa9'); mid=$(spelled '_note_1\recho_evil_run\n'); tail=$(spelled "$(printf '\\x80\\x81%.0s' {1..400})")
raw .github/push.sh "$head$(printf '\\0%.0s' {1..300})$mid$tail"
cloned removed
check "hidden encoding: the sample holds 600 NULs on disk" [ "$(tr -dc '\000' < .github/push.sh | wc -c)" = 600 ]
check "hidden encoding: removing NULs does not turn a script into a skipped binary" reports 1 ".github/push.sh:1:11: ${break_names[0]}" .github/push.sh

newrepo pdfenc-src
raw .gitattributes '*.pdf working-tree-encoding=GB18030\n'
raw a.pdf '%%PDF-1.4\n\xe2\x80\xae\n'
cloned pdfenc
check "hidden encoding: the sample checkout starts as a PDF and does not hold the bidi control as UTF-8" bash -c '[ "$(head -c 5 a.pdf)" = %PDF- ] && ! grep -q $'"'"'\xe2\x80\xae'"'"' a.pdf'
check "hidden encoding: the text the commit holds is checked even when the checkout looks like a PDF" reports 1 'a.pdf:2:1: U+202E RLO' a.pdf

newrepo late
printf '*.rs %s\n' "$wide" > .gitattributes
printf 'a %s\n' "$rlo" | utf16 a.rs; git add a.rs
check "hidden encoding: attributes that are not yet added still count" reports 1 'a.rs:1:3: U+202E RLO' a.rs

newrepo mods
printf 'ok\n' > ok.txt; git add ok.txt; git commit -qm base
link() { mkdir -p "$1"; git update-index --add --cacheinfo "160000,$(git rev-parse HEAD),$1"; }
for m in .claude/skills/ext deep/.github/act vendor/lib x.claude/y $'.github/m\nn'; do link "$m"; done
note='check-hidden-unicode: not checked, submodule'
want="$(printf '%s\n' "$note .claude/skills/ext" "$note .github/m\x0An" "$note deep/.github/act")"
ERR=/dev/stdout check "hidden submodules: each one under .github or .claude is named, and the run passes" reports 0 "$want"
ERR=/dev/stdout check "hidden submodules: a run with a file list names none" reports 0 '' ok.txt
printf '%s\n' "$rlo" > bad.txt; git add bad.txt
check "hidden submodules: they do not change the exit code of a failing run" [ "$(rc bash "$HU")" = 1 ]
newrepo modroot
git commit -qm base --allow-empty
git update-index --add --cacheinfo "160000,$(git rev-parse HEAD),.claude"; mkdir .claude
ERR=/dev/stdout check "hidden submodules: a .claude folder that is itself a submodule is named" reports 0 "$note .claude"

DOC="$ROOT/template/docs/security-checks.md"
newrepo leave
mkdir -p .github/scripts; cp "$HU" .github/scripts/
guide=$(grep -F 'git ls-files -z' "$DOC" | sed 's/^ *//')
check "hidden leave out: the guide holds the command once" [ "$(grep -c . <<<"$guide")" = 1 ]
placeholder=$(grep -o "':([a-z,]*)path/to/file'" <<<"$guide")
leave() { local spec="" p; for p; do spec+=" ${placeholder/path\/to\/file/$p}"; done; rc bash -c "${guide/"$placeholder"/"$spec"}"; }
printf 'a %s\n' "$rlo" > 'b a.md'; printf 'ok\n' > ./-first.md; printf 'ok\n' > ./--from
git add -A; git commit -qm base
git update-index --add --cacheinfo "160000,$(git rev-parse HEAD),vendor/lib"; mkdir -p vendor/lib
check "hidden leave out: the command leaves out a file and a submodule, with names that start with a dash" [ "$(leave 'b a.md' vendor/lib)" = 0 ]
check "hidden leave out: a file that is not left out still fails it" [ "$(leave vendor/lib)" != 0 ]
check "hidden leave out: a submodule that is not left out still fails it" [ "$(leave 'b a.md')" != 0 ]
check "hidden leave out: with no file left, nothing is checked and it passes" [ "$(leave .)" = 0 ]
mkdir -p 'app/[id]' app/i; for f in 'app/[id]/page.tsx' app/i/page.tsx; do printf 'a %s\n' "$rlo" > "$f"; done; git add app
check "hidden leave out: a path with brackets does not leave out a neighbour that matches it as a pattern" [ "$(leave 'b a.md' vendor/lib 'app/[id]/page.tsx')" != 0 ]
check "hidden leave out: and leaves out the file it names" [ "$(leave 'b a.md' vendor/lib 'app/[id]/page.tsx' app/i/page.tsx)" = 0 ]
git rm -rq --cached .; rm -rf -- ./* ./-first.md ./--from; git add .github
long_name=$(printf 'n%.0s' {1..200}); mkdir -p many
for i in {1000..1799}; do : > "many/$i-$long_name"; done
printf '%s\n' "$rlo" > many/0000.md; git add many
check "hidden leave out: the sample needs more than one xargs call" [ "$(git ls-files -z | xargs -0 sh -c 'echo call' x | wc -l)" -gt 1 ]
check "hidden leave out: a finding in the first of several calls fails the command" [ "$(leave vendor/lib)" != 0 ]
check "hidden leave out: and passes once that file is left out" [ "$(leave many/0000.md)" = 0 ]
mkdir -p "$R/norepo/.github/scripts"; cp "$HU" "$R/norepo/.github/scripts/"; cd "$R/norepo"
check "hidden leave out: outside a repository the command fails" [ "$(leave x)" != 0 ]

newrepo tmp
mkdir tmp "$R/tmpdir"; printf 'ok\n' > a.md; git add a.md
left() { TMPDIR="$R/tmpdir" bash "$HU" >/dev/null 2>&1; [ $? = "$1" ] && [ -z "$(ls -A "$R/tmpdir")" ]; }
check "hidden temp: a passing run leaves no file list behind" left 0
printf '%s\n' "$rlo" > a.md
check "hidden temp: nor does a failing run" left 1
printf '#!/bin/sh\nprintf "%%s\\n" "$2" >> "%s"\nexec %s "$@"\n' "$R/mktemp.log" "$(command -v mktemp)" > tmp/mktemp; chmod +x tmp/mktemp
PATH="$PWD/tmp:$PATH" TMPDIR="$R/tmpdir" bash "$HU" >/dev/null 2>&1
check "hidden temp: the list name comes from mktemp" [ -s "$R/mktemp.log" ]

newrepo nd
printf '[package]\nname = "x"\nversion = "0.1.0"\n[dependencies]\nserde = "1"\n' > Cargo.toml
mkdir web && echo '{"dependencies":{"react":"^19"}}' > web/package.json
git add -A && git commit -qm base; BASE=$(git rev-parse HEAD)
cat >> Cargo.toml <<'EOF'
tokio = { version = "1" }
fancy = { package = "real-crate", version = "1" }
local = { path = "../local" }
[target.'cfg(unix)'.dev-dependencies]
nix = "0.29"
EOF
echo '{"dependencies":{"react":"^19","zod":"^3","al":"npm:@scope/real@1.0.0","w":"workspace:*","g":"github:a/b"},"devDependencies":{"ghost":"1"}}' > web/package.json
git add -A && git commit -qm add
cat > "$R/fx.json" <<'EOF'
{"cargo:tokio":"2016-01-01T00:00:00+00:00","cargo:real-crate":"2026-12-01T00:00:00+00:00","cargo:nix":"2015-01-01T00:00:00+00:00","npm:zod":"2020-03-07T00:00:00+00:00","npm:@scope/real":"2019-01-01T00:00:00+00:00","npm:ghost":null}
EOF
export ARMATURE_DEPS_REGISTRY_FIXTURE="$R/fx.json" ARMATURE_NOW=2026-12-10T00:00:00+00:00
out=$(python3 -I "$ND" "$BASE" 2>&1); code=$?
check "new deps: flags a package that is too new or missing, exit 1" [ "$code" = 1 ]
check "new deps: flags the real name of a renamed crate" grep -qF 'FLAGGED  cargo:real-crate: first published 2026-12-01' <<<"$out"
check "new deps: flags a package the registry does not have" grep -qF 'FLAGGED  npm:ghost: not found' <<<"$out"
check "new deps: checks target tables and npm aliases" bash -c "grep -qF 'ok       cargo:nix' <<<\"\$1\" && grep -qF 'ok       npm:@scope/real' <<<\"\$1\"" _ "$out"
gitdep='FLAGGED  npm:g@github:a/b: not from the public registry (github:a/b) in web/package.json'
check "new deps: skips path and workspace dependencies and unchanged ones" bash -c "! grep -qE 'local|npm:w|serde|react' <<<\"\$1\"" _ "$out"
check "new deps: a new git dependency gets no 30-day lookup, only its source flagged" test "$(grep '^[^ ].*npm:g\b' <<<"$out")" = "$gitdep"
only_git() { out=$(python3 -I "$ND" "$@" 2>/dev/null); [ $? = 1 ] && [ "$(grep '^FLAGGED' <<<"$out")" = "$gitdep" ]; }
mkdir -p .github && printf '\043 reviewed\ncargo:real-crate  \043 checked by hand\nnpm:ghost\n' > .github/new-dependency-allowlist.txt
check "new deps: the allowlist clears flagged packages, though not a new source" only_git "$BASE"
printf 'npm:ghost\n' > .github/new-dependency-allowlist.txt
check "new deps: a shorter minimum age passes the new crate" only_git "$BASE" --min-age-days 5
rm -rf .github
check "new deps: no base is a usage error (exit 2)" [ "$(rc python3 -I "$ND")" = 2 ]
check "new deps: a bad option is a usage error (exit 2)" [ "$(rc python3 -I "$ND" "$BASE" --min-age-days x)" = 2 ]
check "new deps: an unknown base fails closed (exit 2)" [ "$(rc python3 -I "$ND" deadbeefdeadbeefdeadbeefdeadbeefdeadbeef)" = 2 ]
printf '[package\n' > Cargo.toml; git add -A; git commit -qm broken
check "new deps: an unparsable manifest fails closed (exit 2)" [ "$(rc python3 -I "$ND" "$BASE")" = 2 ]
unset ARMATURE_DEPS_REGISTRY_FIXTURE ARMATURE_NOW

CT="$ROOT/template/.github/scripts/ci_text.py"
PUB='registry+https://github.com/rust-lang/crates.io-index'; SPARSE='sparse+https://index.crates.io/'
rooted() { sed 's/^\[\[package\]\]$/[root]/'; }
pkg() { printf '[[package]]\nname = "%s"\nversion = "%s"\n' "$1" "$2"; [ -z "${3:-}" ] || printf 'source = "%s"\n' "$3"; }
index_fx() {
  jq -Rn 'def path: if length < 3 then "\(length)/\(.)" elif length == 3 then "3/\(.[0:1])/\(.)" else "\(.[0:2])/\(.[2:4])/\(.)" end;
    [inputs | split(" ")] | group_by(.[0]) | map({key: "https://index.crates.io/\(.[0][0] | ascii_downcase | path)",
      value: (map({name: .[0], vers: .[1]} + (if .[2] then {pubtime: .[2]} else {} end) | tojson) | join("\n"))}) | from_entries'
}
commit_all() { git add -A && git commit -qm "$1" --allow-empty; git rev-parse HEAD; }
nd() { out=$(python3 -I "$ND" "$@" 2>&1); code=$?; }
says() { grep -qxF -- "$1" <<<"$out"; }
export ARMATURE_DEPS_REGISTRY_FIXTURE="$R/index.json" ARMATURE_NOW=2026-12-26T12:00:00+00:00
old=2020-01-01T00:00:00Z
index_fx > "$R/index.json" <<EOF2
base 1.0.0 $old
young 1.0.0 2026-12-24T10:00:00Z
deep 2.0.0 $old
deep 2.0.1 2026-12-25T10:00:00Z
edge 1.0.0 2026-12-19T12:00:00Z
edge 1.0.1 2026-12-19T12:00:01Z
undated 1.0.0
odd 1.0.0 yesterday
naive 1.0.0 2020-01-01T00:00:00
later 1.0.0 2030-01-01T00:00:00Z
a 1.0.0 $old
ab 1.0.0 $old
abc 1.0.0 $old
MiXed 1.0.0 $old
EOF2

newrepo lock
{ pkg x 0.1.0; pkg base 1.0.0 "$PUB"; } > Cargo.lock; BASE=$(commit_all base)
{ pkg x 0.1.0; pkg base 1.0.0 "$SPARSE"; } > Cargo.lock; commit_all sparse >/dev/null
nd "$BASE"
check "lock: the same crate by the sparse or git form of crates.io is not new" test "$code" = 0 -a "$(grep -c 'base@' <<<"$out")" = 0
mkdir moved; git mv Cargo.lock moved/; commit_all moved >/dev/null; nd "$BASE"
check "lock: a moved lock file is not checked again" says '0 new locked versions checked.'
{ pkg x 0.1.0; pkg young 1.0.0 "$PUB"; pkg deep 2.0.1 "$PUB"; pkg edge 1.0.0 "$PUB"; pkg a 1.0.0 "$PUB"; pkg ab 1.0.0 "$PUB"; pkg abc 1.0.0 "$PUB"; pkg MiXed 1.0.0 "$SPARSE"; } > moved/Cargo.lock
commit_all young >/dev/null; nd "$BASE"
check "lock: a young version fails with exit 1" test "$code" = 1
check "lock: the line names the version and its publish date" says 'FLAGGED  cargo:young@1.0.0: published 24/12/2026, under 7 days ago'
check "lock: a young transitive version fails too" says 'FLAGGED  cargo:deep@2.0.1: published 25/12/2026, under 7 days ago'
check "lock: it says when waiting is enough" says 'Wait until 01/01/2027, then run the check again.'
check "lock: exactly 7 days old passes" says 'ok       cargo:edge@1.0.0 (published 19/12/2026)'
check "lock: short and mixed case names are looked up at their index paths" test "$(grep -cE '^ok +cargo:(a|ab|abc|MiXed)@' <<<"$out")" = 4
{ pkg edge 1.0.1 "$PUB"; } > moved/Cargo.lock; commit_all edge >/dev/null; nd "$BASE"
check "lock: one second short of 7 days fails" test "$code" = 1
mkdir .github; echo cargo:young > .github/new-dependency-allowlist.txt
{ pkg young 1.0.0 "$PUB"; } > moved/Cargo.lock; commit_all allow >/dev/null; nd "$BASE"
check "lock: a name line does not clear a young version" test "$code" = 1
rm -rf .github

for case in 'undated 1.0.0|no publish date' 'odd 1.0.0|no publish date' 'naive 1.0.0|no publish date' 'later 1.0.0|published 01/01/2030, under 7 days ago' \
  'base 9.9.9|not found in the registry' 'nosuchcrate 1.0.0|not found in the registry' '../base 1.0.0|not found in the registry'; do
  read -r n v <<<"${case%|*}"; pkg "$n" "$v" "$PUB" > moved/Cargo.lock; commit_all case >/dev/null; nd "$BASE"
  check "lock: $n $v fails: ${case#*|}" test "$code" = 1 -a "$(grep '^FLAGGED' <<<"$out")" = "FLAGGED  cargo:$n@$v: ${case#*|}"
done
for other in 'git+https://github.com/serde-rs/serde#abc123' 'registry+https://example.com/index' "$PUB/" 'sparse+https://index.crates.io'; do
  pkg base 1.0.0 "$other" > moved/Cargo.lock; commit_all other >/dev/null; nd "$BASE"
  check "lock: the same version from $other is flagged" says "FLAGGED  cargo:base@1.0.0: not from the public registry ($other)"
done
pkg base 1.0.0 'git+https://u:hunter2@h.test/r?token=abc#1' > moved/Cargo.lock; commit_all secret >/dev/null; nd "$BASE"
check "lock: a source is printed without its secrets" says 'FLAGGED  cargo:base@1.0.0: not from the public registry (git+https://***@h.test/r?***#1)'
pkg young 1.0.0 "$PUB" | rooted > moved/Cargo.lock; commit_all root >/dev/null; nd "$BASE"
check "lock: a young crate in [root] fails" says 'FLAGGED  cargo:young@1.0.0: published 24/12/2026, under 7 days ago'
pkg base 1.0.0 'git+https://example.com/r#1' | rooted > moved/Cargo.lock; commit_all root >/dev/null; nd "$BASE"
check "lock: a git crate in [root] is flagged" says 'FLAGGED  cargo:base@1.0.0: not from the public registry (git+https://example.com/r#1)'
{ pkg young 1.0.0 "$PUB"; pkg base 1.0.0 'git+https://example.com/r#1'; } > moved/Cargo.lock; commit_all both >/dev/null
jq -n '{"https://index.crates.io/yo/un/young": 503}' > "$R/bad.json"
ARMATURE_DEPS_REGISTRY_FIXTURE="$R/bad.json" nd "$BASE"
check "lock: another source is reported before a lookup that fails" test "$code" = 2 -a "$(grep -c '^FLAGGED  cargo:base@1.0.0: not from' <<<"$out")" = 1
pkg young 1.0.0 "$PUB" > moved/Cargo.lock; commit_all young >/dev/null
url=https://index.crates.io/yo/un/young
for case in '503|an HTTP error' '"not json"|an unreadable reply' '"[1]"|a reply of the wrong shape'; do
  jq -n --arg u "$url" --argjson b "${case%|*}" '{($u): $b}' > "$R/bad.json"
  ARMATURE_DEPS_REGISTRY_FIXTURE="$R/bad.json" nd "$BASE"
  check "lock: ${case#*|} is a failed lookup (exit 2)" test "$code" = 2 -a "$(grep -c "$url" <<<"$out")" = 1
done
ARMATURE_NOW=soon nd "$BASE"
check "lock: an unexpected error exits 2" test "$code" = 2
mkdir "$R/alone"; cp "$ND" "$R/alone/"
check "lock: a missing ci_text.py exits 2" test "$(rc python3 -I "$R/alone/check-new-deps.py" "$BASE")" = 2
cp "$CT" "$R/alone/"
check "lock: a missing dependency_files.py exits 2" test "$(rc python3 -I "$R/alone/check-new-deps.py" "$BASE")" = 2
check "lock: running the scripts writes no bytecode beside them" test ! -e "${ND%/*}/__pycache__"

GOOD=$(pkg base 1.0.0 "$PUB")
broken() {
  case $1 in
    0) printf '%s\n' "${GOOD:0:$2}"$'\x01'"${GOOD:$2}" ;;
    1) printf '%s\xff%s\n' "${GOOD:0:$2}" "${GOOD:$2}" ;;
    2) printf 'package = %s\n' "$2" ;;
    3) printf '[[package]]\nname = %s\nversion = "1"\n' "$2" ;;
    4) printf '[[package]]\nname = "n%s"\n' "$2" ;;
    5) printf '%s\nsource = %s\n' "$GOOD" "$2" ;;
    7) printf 'root = %s\n' "$2" ;;
    6) pkg base "$2" "$PUB"; printf '[[package]]\nname = "n"\nversion = "1"\nsource = ""\n' ;;
  esac
}
seed_rng $((RANDOM + 1))
pkg base 1.0.0 "$PUB" > moved/Cargo.lock; BASE=$(commit_all good)
bad_head=0; bad_base=0
for c in {1..100}; do
  broken $((c % 8)) $((RANDOM % ${#GOOD})) > moved/Cargo.lock; broke=$(commit_all broken); nd "$BASE"
  [ "$code" = 2 ] && grep -qF 'moved/Cargo.lock' <<<"$out" || { bad_head=$((bad_head + 1)); echo "case $c: exit $code: $out"; }
  printf '%s\n' "$GOOD" > moved/Cargo.lock; commit_all mended >/dev/null; nd "$broke"
  [ "$code" = 0 ] && says 'ok       cargo:base@1.0.0 (published 01/01/2020)' || { bad_base=$((bad_base + 1)); echo "case $c at base: exit $code: $out"; }
done
check "lock property: a broken lock file at HEAD exits 2 and names the file" test "$bad_head" = 0
check "lock property: a broken lock file at the base counts as empty, so all is checked" test "$bad_base" = 0
printf '[package]\nname = "x"\nversion = "0.1.0"\n[dependencies]\nghost = "1"\n' > Cargo.toml; printf '[' > moved/Cargo.lock; commit_all ghost >/dev/null; nd "$BASE"
check "new deps: a flagged direct dependency is still reported when a lock file is broken" \
  test "$code" = 2 -a "$(grep -cxF 'FLAGGED  cargo:ghost: not found in the registry' <<<"$out")" = 1
rm Cargo.toml
rm moved/Cargo.lock; printf '%s\n' "$GOOD" > real.lock; ln -s ../real.lock moved/Cargo.lock; LINKED=$(commit_all linked); nd "$BASE"
check "lock: a linked lock file at HEAD exits 2" test "$code" = 2
rm moved/Cargo.lock; printf '%s\n' "$GOOD" > moved/Cargo.lock; commit_all unlinked >/dev/null; nd "$LINKED"
check "lock: a linked lock file at the base counts as empty" says '1 new locked versions checked.'

newrepo lockpairs
seed_rng $((RANDOM + 1))
BASE=$(commit_all empty)
sources=('' "$PUB" "$SPARSE" 'git+https://example.com/r#1' 'registry+https://example.com/i')
versions=(1.0.0 1.0.1 2.0.0+meta)
: > "$R/rows"; : > "$R/base.rows"; : > "$R/head.rows"
for c in {1..200}; do
  mkdir "c$c" "h$c"; : > "c$c/Cargo.lock"
  base_root=$((RANDOM % 3)); head_root=$((RANDOM % 3))
  for n in "p$c-a" "p$c-b"; do
    pick "${versions[@]}"; v=$PICK; pick "${sources[@]}"; s=$PICK
    for x in "${versions[@]}"; do echo "$n $x $old" >> "$R/rows"; done
    if [ $((RANDOM % 4)) != 0 ]; then pkg "$n" "$v" "$s" | { if [ "${n: -1}$base_root" = a1 ] || [ "${n: -1}$base_root" = b2 ]; then rooted; else cat; fi; } >> "c$c/Cargo.lock"; echo "$n|$v|$s" >> "$R/base.rows"; fi
    [ $((RANDOM % 3)) != 0 ] || { pick "${versions[@]}"; v=$PICK; }
    [ $((RANDOM % 3)) != 0 ] || { pick "${sources[@]}"; s=$PICK; }
    if [ $((RANDOM % 5)) != 0 ]; then pkg "$n" "$v" "$s" | { if [ "${n: -1}$head_root" = a1 ] || [ "${n: -1}$head_root" = b2 ]; then rooted; else cat; fi; } >> "h$c/Cargo.lock"; echo "$n|$v|$s" >> "$R/head.rows"; fi
  done
  [ -e "h$c/Cargo.lock" ] || : > "h$c/Cargo.lock"
  [ $((c % 2)) = 0 ] || mv "c$c/Cargo.lock" "h$c/base.lock"
done
for c in {1..199..2}; do mv "h$c/base.lock" "c$c/Cargo.lock"; done
BASE=$(git add -A c* && git commit -qm base && git rev-parse HEAD)
rm -rf c[0-9]*; HEAD_AT=$(commit_all head)
canon() { sed "s#|$SPARSE\$#|$PUB#" "$1" | LC_ALL=C sort -u; }
want=$(LC_ALL=C comm -13 <(canon "$R/base.rows") <(canon "$R/head.rows") | awk -F'|' -v pub="$PUB" '
  $3 == pub { print "ok       cargo:" $1 "@" $2 " (published 01/01/2020)" }
  $3 != "" && $3 != pub { print "FLAGGED  cargo:" $1 "@" $2 ": not from the public registry (" $3 ")" }' | LC_ALL=C sort)
index_fx < "$R/rows" > "$R/pairs.json"
ARMATURE_DEPS_REGISTRY_FIXTURE="$R/pairs.json" nd "$BASE"
check "lock property: the generator made many checked entries" test "$(grep -c . <<<"$want")" -gt 80
check "lock property: exactly the entries whose name, version or source is not on the base are checked" \
  test "$(grep -E '^(ok|FLAGGED) ' <<<"$out" | LC_ALL=C sort)" = "$want"

newrepo npmspec
BASE=$(commit_all empty)
jq -n '{dependencies: {"brand-new": "github-release", "also-new": "git-next", g: "NPM:aliased@1.0.0", a: "user/repo", b: "../x", c: "~/x", d: "e.tgz", e: "ssh://h.test/r", f: "HTTPS://h.test/x.git"}}' > package.json
commit_all labels >/dev/null
jq -n '{"npm:aliased": "2026-12-25T00:00:00+00:00", "npm:brand-new": "2026-12-25T00:00:00+00:00", "npm:also-new": "2026-12-25T00:00:00+00:00"}' > "$R/spec.json"
ARMATURE_DEPS_REGISTRY_FIXTURE="$R/spec.json" nd "$BASE"
check "new deps: a label npm reads as a tag, such as github-release or git-next, meets the 30-day rule" \
  test "$code" = 1 -a "$(grep -cE '^FLAGGED  npm:(brand|also)-new: first published 2026-12-25' <<<"$out")" = 2
check "new deps: an npm: alias is one in any case, so its real name is checked" test "$(grep -c '^FLAGGED  npm:aliased: ' <<<"$out")" = 1
check "new deps: a URL, git, folder or tarball spec is not a registry name" test "$(grep -E '^(ok|FLAGGED) ' <<<"$out" | grep -vc 'not from the public registry')" = 3
cat > "$R/names.py" <<'EOF2'
import json, random, sys
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
from dependency_files import npm_names

rng = random.Random(int(sys.argv[2]))
skipped_before = ("file:", "link:", "workspace:", "git", "http:", "https:", "github:", "portal:")
parts = list(skipped_before) + ["npm:", "@", "@s/n", "n", "1.2.3", "^", " || ", "latest", "-next", "hub", "/", "\\", ":",
                                ".", "..", "~", "~/", ".tgz", ".TAR.GZ", ".tar", "ssh://", "HTTPS://", "*", ""]
seen = {"same": 0, "now checked": 0, "now skipped": 0}
for case in range(20000):
    spec = "".join(rng.choice(parts) for _ in range(rng.randint(0, 4)))
    if spec.startswith("npm:"):
        alias = spec[4:]
        old = {"npm:" + (alias.rsplit("@", 1)[0] if alias.rfind("@") > 0 else alias)}
    else:
        old = set() if spec.startswith(skipped_before) else {"npm:key"}
    new = npm_names(json.dumps({"dependencies": {"key": spec}}))
    path_like = any(c in spec for c in ":/\\") or spec.startswith((".", "~/")) or spec.lower().endswith((".tgz", ".tar.gz", ".tar"))
    if old == new:
        seen["same"] += 1
    elif not old and spec.startswith("git") and not path_like:
        seen["now checked"] += 1
    elif not new and not spec.startswith("npm:") and path_like:
        seen["now skipped"] += 1
    else:
        sys.exit(f"case {case}: {spec!r}: was {old}, now {new}")
assert min(seen.values()) > 50, seen
EOF2
seed_rng $((RANDOM + 1))
python3 -I "$R/names.py" "${ND%/*}" "$((RANDOM + 1))"; code=$?
check "new deps property: the only new answers are git... labels now checked, and URL, folder or tarball specs now skipped" test "$code" = 0

newrepo npm
npm_fx() {
  jq -Rn '[inputs | split(" ")] | group_by(.[0]) | map(.[0][0] as $n | {key: "https://registry.npmjs.org/\($n | sub("/"; "%2F"))",
    value: ({time: (map(select(.[2]) | {key: .[1], value: .[2]}) | from_entries),
      versions: (map({key: .[1], value: {dist: {tarball: "https://registry.npmjs.org/\($n)/-/\($n | sub(".*/"; ""))-\(.[1]).tgz",
        integrity: "sha512-\($n)", shasum: "00ff"}}}) | from_entries)} | tojson)}) | from_entries'
}
export ARMATURE_DEPS_REGISTRY_FIXTURE="$R/npm.json"
npm_fx > "$R/npm.json" <<EOF2
base 1.0.0 $old
young 1.0.0 2026-12-24T10:00:00Z
@s/deep 2.0.0 2026-12-25T10:00:00Z
undated 1.0.0
odd 1.0.0 yesterday
later 1.0.0 2030-01-01T00:00:00Z
EOF2
tgz() { echo "https://registry.npmjs.org/$1/-/${1##*/}-$2.tgz"; }
entry() { jq -nc --arg v "$2" --arg r "${3-$(tgz "$1" "$2")}" --argjson m "${4:-null}" '{version: $v} + (if $r == "" then {} else {resolved: $r} end) + $m'; }
lock() { jq -n '{lockfileVersion: 3, packages: ([$ARGS.positional | range(0; length; 2) as $i | {(.[$i]): (.[$i + 1] | fromjson)}] | add)}' --args '' '{}' "$@"; }
BASE=$(commit_all empty)
lock node_modules/young "$(entry young 1.0.0)" node_modules/base/node_modules/@s/deep "$(entry @s/deep 2.0.0)" node_modules/base "$(entry base 1.0.0)" > package-lock.json
lock node_modules/later "$(entry later 1.0.0)" > npm-shrinkwrap.json
commit_all young >/dev/null; nd "$BASE"
check "npm: a young version fails" test "$code" = 1 -a "$(grep -cxF 'FLAGGED  npm:young@1.0.0: published 24/12/2026, under 7 days ago' <<<"$out")" = 1
check "npm: a young transitive scoped version fails" says 'FLAGGED  npm:@s/deep@2.0.0: published 25/12/2026, under 7 days ago'
check "npm: an old version passes" says 'ok       npm:base@1.0.0 (published 01/01/2020)'
check "npm: npm-shrinkwrap.json is checked beside package-lock.json" says 'FLAGGED  npm:later@1.0.0: published 01/01/2030, under 7 days ago'
rm npm-shrinkwrap.json
one() { lock node_modules/x "$1" > package-lock.json; commit_all one >/dev/null; nd "$BASE"; }
only() { [ "$code" = 1 ] && [ "$(grep -E '^(ok|FLAGGED) ' <<<"$out")" = "$1" ]; }
only_ok() { [ "$code" = 0 ] && ! grep -q "^FLAGGED" <<<"$out"; }
for case in 'undated 1.0.0|no publish date' 'odd 1.0.0|no publish date' 'base 9.9.9|not found in the registry' \
  'nosuch 1.0.0|not found in the registry' '../base 1.0.0|not found in the registry'; do
  read -r n v <<<"${case%|*}"; one "$(entry "$n" "$v" "$(tgz "$n" "$v")" "{\"name\":\"$n\"}")"
  check "npm: $n $v fails: ${case#*|}" only "FLAGGED  npm:$n@$v: ${case#*|}"
done
bare='no "resolved" URL, and npm install does not add one to an existing lock file: delete it and node_modules, then run npm install --omit-lockfile-registry-resolved=false --before=2026-12-19' 
for meta in '{}' '{"inBundle":true}'; do
  one "$(entry base 1.0.0 '' "$(jq -c '.name = "base"' <<<"$meta")")"
  check "npm: an entry with no resolved, $meta, that nothing bundles is flagged, with how to regenerate the lock file" only "FLAGGED  npm:base@1.0.0: $bare"
done
for case in '["x"]|0' 'true|1' '[]|1'; do
  lock node_modules/p "$(entry base 1.0.0 "$(tgz base 1.0.0)" "{\"name\":\"base\",\"bundleDependencies\":${case%|*}}")" \
    node_modules/p/node_modules/x "$(entry base 1.0.0 '' '{"name":"base","inBundle":true,"integrity":"sha1-AP8="}')" > package-lock.json
  commit_all bundled >/dev/null; nd "$BASE"
  check "npm: a bundled entry needs no resolved only under a list of bundled names (${case%|*})" test "$code" = "${case#*|}"
done
one "$(entry base 1.0.0 "$(tgz base 1.0.0)" '{"name":"base","hasShrinkwrap":true}')"
check "npm: a package with its own shrinkwrap is flagged" only 'FLAGGED  npm:base@1.0.0: has its own npm-shrinkwrap.json, so npm installs what that lists, unchecked'
tagged() { echo "FLAGGED  npm:$1@$2: an entry asks for this tag, and an entry of that name is a link or has no registry URL, so npm ci may fetch the tag instead"; }
peer='{"name":"base","peerDependencies":{"x":"npm:young@latest","y":"next"}}'
one "$(entry base 1.0.0 "$(tgz base 1.0.0)" "$peer")"
check "npm: a tag spec is fine while nothing lacks a resolved URL" test "$code" = 0
lock node_modules/p "$(entry base 1.0.0 "$(tgz base 1.0.0)" "$(jq -c '.bundleDependencies = ["z"]' <<<"$peer")")" \
  node_modules/p/node_modules/x "$(entry base 1.0.0 '' '{"name":"base","inBundle":true}')" > package-lock.json
commit_all tag >/dev/null; nd "$BASE"
check "npm: a tag spec for an entry with no resolved URL is flagged, as npm would fetch the tag" \
  only "$(printf '%s\n' "$(tagged x npm:young@latest)" 'ok       npm:base@1.0.0 (published 01/01/2020)' 'ok       npm:base@1.0.0 (published 01/01/2020)')"
asks() { entry base 1.0.0 "$(tgz base 1.0.0)" "$(jq -nc --arg d "$1" --arg s "$2" '{name: "base", dependencies: {($d): $s}}')"; }
held() {
  lock node_modules/a "$(asks "$1" "$2")" "$3" "$4" node_modules/x "$(entry base 1.0.0 "$(tgz base 1.0.0)" '{"name":"base"}')" w '{"version":"1.0.0"}' > package-lock.json
  commit_all held >/dev/null; nd "$BASE"
}
for spec in npm:young@latest next 1.2.3-a_b - 1.2.3- 1.2.3-a..b 99999999999999999999.0.0 '^1.2.3-01' '1.2.3 - ^2' '=>1.0.0' '>=3 || insiders'; do
  held x "$spec" node_modules/a/node_modules/x '{"link":true,"resolved":"w"}'
  check "npm: $spec is a tag, and a link of that name gets it flagged" says "$(tagged x "$spec")"
done
for spec in '*' '' '1.x' '^1.2.3-rc.1' '>= 1.0 < 2.x || ~3 || 4.0.0 - 5' 'v1.2.3' ' ^1.0.0 ' '>=1.0.0-0 <2.0.0-placeholder-for-preset-env.20000000000' 'npm:base' 'NPM:young@^1'; do
  held x "$spec" node_modules/a/node_modules/x '{"link":true,"resolved":"w"}'
  check "npm: '$spec' is a range, so a link of that name is fine" test "$code" = 0
done
held X latest node_modules/a/node_modules/x '{"link":true,"resolved":"w"}'
check "npm: the name of a tag spec is matched as npm does, whatever its case" says "$(tagged X latest)"
held $'\xef\xbd\x98' latest node_modules/a/node_modules/x '{"link":true,"resolved":"w"}'
check "npm: and however it is spelled in Unicode" says "$(tagged $'\xef\xbd\x98' latest)"
held x latest node_modules/a/node_modules/x "$(entry base 1.0.0 'git+https://h.test/r#1' '{"name":"base"}')"
check "npm: a tag spec beside an entry from another source is flagged" says "$(tagged x latest)"
held x latest node_modules/a/node_modules/x "$(entry base 1.0.0 "$(tgz base 1.0.0)" '{"name":"base"}')"
check "npm: a tag spec is fine while every entry of that name is from the registry" test "$code" = 0
held x latest node_modules/a/node_modules/x '{"link":true,"resolved":"w"}'
TAGGED=$(git rev-parse HEAD); lock node_modules/a "$(asks x latest)" node_modules/b/node_modules/x '{"link":true,"resolved":"w"}' > package-lock.json
commit_all moved >/dev/null; nd "$TAGGED"
check "npm: a tag spec already on the base is flagged again when an entry it depends on changes" says "$(tagged x latest)"
for spec in . .. .hidden; do
  one "$(asks x "$spec")"
  check "npm: the spec $spec is a folder, not a registry spec" says "FLAGGED  npm:x@$spec: not from the public registry ($spec)"
done
for at in node_modules/a/node_modules/x/ node_modules/./x node_modules//x node_modules/a/../x /node_modules/x 'node_modules\x' \
  Node_Modules/x node_modules/a/b node_modules/.bin node_modules/@s node_modules x/ ./x a/./b; do
  lock "$at" "$(entry base 1.0.0)" > package-lock.json; commit_all at >/dev/null; nd "$BASE"
  check "npm: the location $at, which npm would not write, exits 2" test "$code" = 2 -a "$(grep -c 'not a location npm writes' <<<"$out")" = 1
done
lock ../w '{"version":"1.0.0"}' ../../p/node_modules/base "$(entry base 1.0.0)" 'my pkgs/w' '{}' > package-lock.json; commit_all up >/dev/null; nd "$BASE"
check "npm: a folder above the project, as npm writes it, is read" only_ok
one "$(entry base 1.0.0 'https://h.test/b.tgz' '{"name":"base","hasShrinkwrap":true}')"
check "npm: a shrinkwrap and another source are both reported" test "$(grep '^FLAGGED' <<<"$out" | LC_ALL=C sort)" = "$(printf '%s\n' \
  'FLAGGED  npm:base@1.0.0: has its own npm-shrinkwrap.json, so npm installs what that lists, unchecked' \
  'FLAGGED  npm:base@1.0.0: not from the public registry (https://h.test/b.tgz)')"
one "$(entry young 1.0.0 "$(tgz young 1.0.0)" '{"name":"young","hasShrinkwrap":true}')"
check "npm: a shrinkwrap is reported beside a young version" test "$(grep -c '^FLAGGED  npm:young@1.0.0: ' <<<"$out")" = 2
for lv in 1 4 '"3"' true null; do
  jq -n "{lockfileVersion: $lv, packages: {}}" > package-lock.json; commit_all lv >/dev/null; nd "$BASE"
  check "npm: lockfileVersion $lv exits 2" test "$code" = 2 -a "$(grep -c 'lockfileVersion 2 or 3' <<<"$out")" = 1
done
lock node_modules/base "$(entry base 1.0.0)" | jq '.lockfileVersion = 2' > package-lock.json; commit_all lv2 >/dev/null; nd "$BASE"
check "npm: lockfileVersion 2 is read" test "$code" = 0
for case in '""|{"version":"1.0.0","_resolved":"u"}' 'node_modules/x|{"version":"1.0.0","_resolved":"u"}' \
  'node_modules/x|{"link":true,"_integrity":"i"}' 'w/x|{"_hasShrinkwrap":true}' 'node_modules/x|{}'; do
  at=${case%%|*}; at=${at//\"/}
  lock "$at" "${case#*|}" > package-lock.json; commit_all under >/dev/null; nd "$BASE"
  check "npm: ${case#*|} at '$at' exits 2 and names the entry" test "$code" = 2 -a "$(grep -c "entry \"$at\"" <<<"$out")" = 1
done
one '{"name":"base","resolved":"git+https://h.test/r#1"}'
check "npm: a git package with no version is flagged, not unreadable" only 'FLAGGED  npm:base@: not from the public registry (git+https://h.test/r#1)'
one "$(entry base 'https://u:hunter2@h.test/a.tgz?sig=abc' '' '{"name":"base"}')"
check "npm: a URL as a version is printed without its secrets" only "$(printf 'FLAGGED  npm:base@https://***@h.test/a.tgz?***: %s\n' 'not found in the registry' "$bare")"
one "$(entry base 1.0.0 'https://h.test/b?k=a@b)c d#f' '{"name":"base"}')"
check "npm: nothing of a query string is printed" only 'FLAGGED  npm:base@1.0.0: not from the public registry (https://h.test/b?***#f)'
for url in "$(tgz young 1.0.0)" 'https://example.com/base-1.0.0.tgz' 'git+ssh://git@github.com/a/b.git#1' 'file:vendor/base.tgz'; do
  one "$(entry base 1.0.0 "$url" '{"name":"base"}')"
  check "npm: resolved $url is not the public source" only "FLAGGED  npm:base@1.0.0: not from the public registry ($url)"
done
one "$(entry base 1.0.0 'https://me:hunter2@example.com/b.tgz?X-Amz-Signature=abc' '{"name":"base"}')"
check "npm: credentials and query strings in a URL are not printed" only 'FLAGGED  npm:base@1.0.0: not from the public registry (https://***@example.com/b.tgz?***)'
one "$(entry base 1.0.0 "$(tgz base 1.0.0)" '{"name":"base","integrity":"sha1-AP8="}')"
check "npm: the registry's sha1 integrity passes" says 'ok       npm:base@1.0.0 (published 01/01/2020)'
one "$(entry base 1.0.0 "$(tgz base 1.0.0)" '{"name":"base","integrity":"sha512-base sha512-young"}')"
check "npm: another tarball's integrity fails, as npm would take it from its cache" only 'FLAGGED  npm:base@1.0.0: integrity is not the registry'"'"'s'
for spec in 'https://example.com/e.tgz' 'git+https://example.com/e' 'a/b' 'file:e.tgz' 'e.tgz' 'npm:e@https://example.com/e.tgz'; do
  one "$(entry base 1.0.0 "$(tgz base 1.0.0)" "{\"name\":\"base\",\"peerDependencies\":{\"dep\":\"$spec\"}}")"
  check "npm: an entry that asks for $spec is flagged" says "FLAGGED  npm:dep@$spec: not from the public registry ($spec)"
done
one "$(entry base 1.0.0 "$(tgz base 1.0.0)" '{"name":"base","dependencies":{"a":"^1 || >=2.0.0-rc.1","b":"latest","c":"npm:@s/n@~1.2","d":"*","e":""}}')"
check "npm: ranges, tags and npm: aliases are registry specs" test "$code" = 0
jq -n '{lockfileVersion: 1, dependencies: {base: {version: "1.0.0"}}}' > package-lock.json; commit_all v1 >/dev/null; V1=$(git rev-parse HEAD); nd "$BASE"
check "npm: a lockfileVersion 1 file at HEAD exits 2" test "$code" = 2 -a "$(grep -c 'package-lock.json.*lockfileVersion 2 or 3' <<<"$out")" = 1
for bad in '[]' '{"lockfileVersion":3,"packages":[]}' '{"lockfileVersion":3,"packages":{"node_modules/x":1}}' '{"lockfileVersion":3,"packages":{"node_modules/x":{"resolved":"https://registry.npmjs.org/a"}}}' \
  '{"lockfileVersion":3,"packages":{"node_modules/x":{"version":"1","resolved":5}}}' '{"lockfileVersion":3,"packages":{"node_modules/x":{"version":"1","dependencies":{"a":1}}}}'; do
  echo "$bad" > package-lock.json; commit_all bad >/dev/null; nd "$BASE"
  check "npm: $bad exits 2" test "$code" = 2 -a "$(grep -c 'cannot read package-lock.json' <<<"$out")" = 1
done
lock node_modules/base "$(entry base 1.0.0)" > package-lock.json; commit_all v3 >/dev/null; nd "$V1"
check "npm: a lockfileVersion 1 file at the base counts as empty" says '1 new locked versions checked.'
lock node_modules/young "$(entry young 1.0.0)" node_modules/base "$(entry base 1.0.0)" > package-lock.json; commit_all two >/dev/null
echo '{"dependencies":{"ghost":"1","zz":"1"}}' > package.json; commit_all deps >/dev/null
jq '. + {"https://registry.npmjs.org/base": 503, "npm:zz": "2026-12-25T00:00:00+00:00"}' "$R/npm.json" > "$R/bad.json"
ARMATURE_DEPS_REGISTRY_FIXTURE="$R/bad.json" nd "$BASE"
check "npm: a failed lookup exits 2" test "$code" = 2
check "npm: and hides neither a young version nor a new name found beside it" \
  test "$(grep -cE '^FLAGGED  (npm:young@1.0.0|npm:ghost): ' <<<"$out")" = 2

jq '. + {"npm:zz": 503, "npm:ghost": null}' "$R/npm.json" > "$R/bad.json"
ARMATURE_DEPS_REGISTRY_FIXTURE="$R/bad.json" nd "$BASE"
check "npm: a failed name lookup does not hide a young version" \
  test "$code" = 2 -a "$(grep -cE '^FLAGGED  (npm:young@1.0.0|npm:ghost): ' <<<"$out")" = 2

newrepo npmprop
seed_rng $((RANDOM + 1))
BASE=$(commit_all empty)
cat > "$R/gen.py" <<'EOF2'
import json, random, sys
rng, out = random.Random(int(sys.argv[1])), sys.argv[2]
rows, want = [], open(out + "/npm.want", "w")
for case in range(200):
    packages = {"": {"name": "root", "version": "1.0.0", "dependencies": {f"local-{case}": "file:w"}},
                f"w/local-{case}": {"name": f"local-{case}", "version": "1.0.0", "dependencies": {"dep": "file:../other"}}}
    parents = ["", f"w/local-{case}/", "node_modules/p/", "node_modules/@s/p/"]
    for i in range(rng.randint(1, 4)):
        name = rng.choice(["", "@s/", "@t-x/"]) + f"n{case}-{i}"
        folder, entry = name, {"version": "1.0.0"}
        if rng.random() < 0.3:
            folder, entry["name"] = rng.choice(["", "@a/"]) + f"alias{i}", name
        where = rng.choice(parents) + "node_modules/" + folder
        if rng.random() < 0.2:
            packages[where] = {"link": True, "resolved": f"w/local-{case}"}
            continue
        url = f"https://registry.npmjs.org/{name}/-/{name.split('/')[-1]}-1.0.0.tgz"
        rows.append(f"{name} 1.0.0 2020-01-01T00:00:00Z")
        kind = rng.choice(["exact", "absent", "changed"])
        if kind == "changed":
            at, char = rng.randrange(len(url)), rng.choice("aZ0.-/:?#@% ")
            url = rng.choice([url[:at] + url[at + 1:], url[:at] + char + url[at:], url[:at] + (char if char != url[at] else "q") + url[at + 1:], url + char])
        if kind != "absent":
            entry["resolved"] = url
        packages.setdefault(where, entry)
        if packages[where] is entry:
            want.write(f"{'ok' if kind == 'exact' else 'FLAGGED'} npm:{name}@1.0.0\n")
    with open(f"c{case}.json", "w") as handle:
        json.dump({"lockfileVersion": 3, "packages": packages}, handle)
open(out + "/npm.rows", "w").write("\n".join(rows) + "\n")
EOF2
python3 -I "$R/gen.py" "$((RANDOM + 1))" "$R"
for f in c*.json; do mkdir "${f%.json}"; mv "$f" "${f%.json}/package-lock.json"; done
commit_all generated >/dev/null
npm_fx < "$R/npm.rows" > "$R/npm.json"; nd "$BASE"
check "npm property: the generator made many checked entries" test "$(grep -c . "$R/npm.want")" -gt 200
check "npm property: every registry entry is checked, no local one is, and a changed resolved is flagged" \
  test "$(grep -E '^(ok|FLAGGED) ' <<<"$out" | sed -E 's/^(ok|FLAGGED) +(npm:[^ ]*@1\.0\.0).*/\1 \2/' | LC_ALL=C sort)" = "$(LC_ALL=C sort "$R/npm.want")"

newrepo hostile
BASE=$(commit_all empty)
d=$'##[error]\n::error::x'; mkdir "$d"
printf '[[package]]\nname = "::error::n\\n::warning::m"\nversion = "##[group]"\nsource = "git+::\\r::stop-commands::x"\n' > "$d/Cargo.lock"
commit_all hostile >/dev/null; nd "$BASE"
harmless() { [ -n "$out" ] && ! grep -qE '::|##\[' <<<"$out"; }
check "lock: hostile names, versions and sources are printed escaped" test "$code" = 1 -a "$(grep -c '^FLAGGED' <<<"$out")" = 1
check "lock: and none of them can issue a workflow command" harmless
printf '[' > "$d/Cargo.lock"; commit_all broken >/dev/null; nd "$BASE"
check "lock: nor can the path of an unreadable file" harmless
check "lock: the unreadable file message is one line" test "$code" = 2 -a "$(grep -c . <<<"$out")" = 1
nd $'::error::x\n##[y]'
check "lock: nor can the base argument" harmless

cat > "$R/live.py" <<'EOF2'
import http.client, importlib.util, io, json, sys, urllib.error, urllib.request
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("nd", sys.argv[1])
nd = importlib.util.module_from_spec(spec)
spec.loader.exec_module(nd)

def stub(reply):
    asked = []
    def urlopen(request, timeout):
        asked.append(request.full_url)
        if isinstance(reply, Exception):
            raise reply
        return reply
    urllib.request.urlopen = urlopen
    return asked

def http_error(code):
    return urllib.error.HTTPError("u", code, "no", None, None)

def refused(call):
    try:
        print("returned", repr(call()))
    except nd.CheckError as err:
        return str(err)
    sys.exit(1)

class CutOff(io.BytesIO):
    def read(self, *args):
        raise http.client.IncompleteRead(b"{")

case = sys.argv[2]
if case == "missing":
    stub(http_error(404))
    assert nd.fetch("https://x.test/a", None) is None
    assert nd.registry_created("cargo:a", None) is None
elif case == "failed":
    for reply in (http_error(403), http_error(503), urllib.error.URLError("down"), TimeoutError("slow"), CutOff()):
        stub(reply)
        refused(lambda: nd.fetch("https://x.test/a", None))
elif case == "dates":
    for dep, url, body in (("cargo:a", "https://crates.io/api/v1/crates/a", {"crate": {"created_at": "2020-01-02T03:04:05Z"}}),
                           ("npm:@s/a", "https://registry.npmjs.org/@s%2Fa", {"time": {"created": "2020-01-02T03:04:05.000Z"}})):
        asked = stub(io.BytesIO(json.dumps(body).encode()))
        assert nd.registry_created(dep, None).isoformat() == "2020-01-02T03:04:05+00:00" and asked == [url], asked
elif case == "undated":
    for value in (None, "", "yesterday", "2020-01-02T03:04:05", 5):
        stub(io.BytesIO(json.dumps({"crate": {"created_at": value}}).encode()))
        assert "no creation time in the response" in refused(lambda: nd.registry_created("cargo:a", None))
elif case == "odd":
    for body in ({}, [], {"crate": None}, {"crate": {}}, 5):
        for dep in ("cargo:a", "npm:a"):
            stub(io.BytesIO(json.dumps(body).encode()))
            refused(lambda: nd.registry_created(dep, None))
EOF2
live() { python3 -I "$R/live.py" "${NDL:-$ND}" "$1"; }
check "live registry: a 404 is a missing package" live missing
check "live registry: an HTTP error, a network error or a cut-off reply is no answer" live failed
check "live registry: crates.io and npm replies give the first publish date" live dates
check "live registry: a reply of the wrong shape is no answer" live odd
check "live registry: a creation date that is missing or odd is no answer" live undated

newrepo text
seed_rng $((RANDOM + 1))
cat > "$R/text.py" <<'EOF2'
import os, random, sys, unicodedata
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(sys.argv[1]))
from ci_text import shown

rng = random.Random(int(sys.argv[2]))
edges = [0xAD, 0x34F, 0x61C, 0x115F, 0x1160, 0x17B4, 0x17B5, 0x180B, 0x180F, 0x200B, 0x200F, 0x2028, 0x2029, 0x202A, 0x202E,
         0x2060, 0x2064, 0x2065, 0x206F, 0x3164, 0xFE00, 0xFE0F, 0xFEFF, 0xFFA0, 0xFFF0, 0xFFF8, 0x1BCA0, 0x1BCA3, 0x1D173,
         0x1D17A, 0xE0000, 0xE007F, 0xE0100, 0xE01EF, 0xE0FFF, 1, 9, 10, 13, 27, 0x7F, 0x80, 0x85, 0x9F]
near = sorted({c + step for c in edges for step in (-1, 0, 1) if c + step > 0} - {ord("/")})
plain = [b"a", b" ", b":", b":", b"#", b"#", b"[", b"\\", "\u00e9".encode(), b"\x80", b"\x9f", b"\xa0", b"\xff"]

def name():
    parts = [chr(rng.choice(near)).encode() if rng.random() < 0.3 else rng.choice(plain) for _ in range(rng.randint(1, 10))]
    return b"".join(parts)

names = [b"::error::x", b"a##[error]", b"a:::b", b":", b"####["] + [chr(c).encode() for c in near]
names += [name() for _ in range(200)]
with open(sys.argv[3], "wb") as want:
    for i, tail in enumerate(names):
        full = b"%d-" % i + tail
        with open(full, "wb") as handle:
            handle.write("\u202e\n".encode())
        want.write(shown(os.fsdecode(full)).encode("utf-8", "surrogateescape") + b":1:1: U+202E RLO\n")

def split(char):
    return "".join(chr(0xDC00 + byte) for byte in char.encode())

assert shown(split("\ufeff")) == "\\xEF\\xBB\\xBF", shown(split("\ufeff"))
every = [chr(c) for c in near] + list(":#[a\n\r ") + ["\ud800", "\udc80", "\udcff", "\udfff"]
every += [split(chr(c)) for c in edges if c > 0x7F]
for case in range(2000):
    text = "".join(rng.choice(every) if rng.random() < 0.7 else chr(rng.randrange(0x110000)) for _ in range(rng.randint(0, 12)))
    out = shown(text).encode("utf-8", "surrogateescape").decode("utf-8", "replace")
    assert "::" not in out and "##[" not in out, (case, text, out)
    assert not any(unicodedata.category(c) in ("Cc", "Zl", "Zp") or ord(c) in edges for c in out), (case, text, out)
EOF2
python3 -I "$R/text.py" "$CT" "$((RANDOM + 1))" "$R/shown.want"; code=$?
check "ci_text property: any text prints as one line with no :: and no ##[" test "$code" = 0
bash "$HU" ./* 2>/dev/null | sed 's#^\./##' | LC_ALL=C sort > "$R/shown.got"
check "ci_text property: it escapes the same samples as check-hidden-unicode.sh" \
  test -s "$R/shown.got" -a "$(LC_ALL=C sort "$R/shown.want")" = "$(cat "$R/shown.got")"
newrepo pjsrc
pj() { mkdir -p "$(dirname "$1")" && printf '%s\n' "$2" > "$1"; }
sources() { grep -F 'not from the public registry' <<<"$out" | LC_ALL=C sort; }
gone() { printf 'FLAGGED  npm:%s@%s: not from the public registry (%s) in sub/package.json\n' "$1" "$2" "$2"; }
echo '{}' > "$R/none.json"; export ARMATURE_DEPS_REGISTRY_FIXTURE="$R/none.json"
kept='{"dependencies":{"old":"user/repo"},"overrides":{"deep":{"older":"https://h.test/o.tgz"}}}'
pj package.json "$kept"; BASE=$(commit_all base)
pj sub/package.json "$kept"; rm package.json; commit_all moved >/dev/null; nd "$BASE"
check "pj: a source already on the base does not fail, though its package.json moved" test "$code" = 0
pj sub/package.json '{"dependencies":{"a":"https://h.test/a.tgz"},"devDependencies":{"b":"git+ssh://git@h.test/b.git"},
  "optionalDependencies":{"c":"file:vendor/c.tgz"},"peerDependencies":{"d":"npm:x@https://h.test/d.tgz"},
  "overrides":{"n@^1":{".":"user/dot","e":{"f":"e.tar.gz"}},"g":"$a","@s/h@2":"github:o/h"},
  "resolutions":{"**/i":"git://h.test/i"},"pnpm":{"overrides":{"q@>1>@s/j@<3":"bitbucket:o/j"}}}'
commit_all all >/dev/null; nd "$BASE"
want=$({ gone a https://h.test/a.tgz; gone b 'git+ssh://***@h.test/b.git' | sed 's/\*\*\*@/git@/g'; gone c file:vendor/c.tgz
  gone d 'npm:x@https://h.test/d.tgz'; gone n user/dot; gone f e.tar.gz; gone g https://h.test/a.tgz; gone @s/h github:o/h
  gone i git://h.test/i; gone @s/j bitbucket:o/j; } | LC_ALL=C sort)
check "pj: every dependency table, overrides at any depth, \$name, resolutions and pnpm.overrides are checked, with no lock file" \
  test "$code" = 1 -a "$(sources)" = "$want"
pj sub/package.json '{"dependencies":{"a":"file:../a","b":"../b","c":"./c","d":".","e":"/abs/e","f":"~/f","g":"workspace:^","h":"link:../h",
  "i":"portal:../i","k":"C:\\k","l":"FILE:l"},"overrides":{"m":"file:m","n":"$a","o":{"p":"$missing"}}}'
commit_all local >/dev/null; nd "$BASE"
check "pj: folder and workspace specs are skipped" test "$code" = 0
pj sub/package.json '{"dependencies":{"old":"user/repo"},"overrides":{"old":"user/repo"}}'; commit_all override >/dev/null; nd "$BASE"
check "pj: a source on the base that newly overrides is flagged" test "$code" = 1 -a "$(sources)" = "$(gone old user/repo)"
pj sub/package.json '{"dependencies":{"a":"https://me:hunter2@h.test/a.tgz?sig=abc"}}'; commit_all secret >/dev/null; nd "$BASE"
check "pj: a source is printed without its secrets" test "$(sources)" = \
  'FLAGGED  npm:a@https://***@h.test/a.tgz?***: not from the public registry (https://***@h.test/a.tgz?***) in sub/package.json'
pj sub/package.json '{"dependencies":'; commit_all broken >/dev/null; nd "$BASE"
check "pj: an unreadable package.json exits 2" test "$code" = 2

newrepo pjtag
npm_fx > "$R/tag.json" <<EOF2
base 1.0.0 $old
EOF2
export ARMATURE_DEPS_REGISTRY_FIXTURE="$R/tag.json"
linked() { lock node_modules/x "$1" w '{"version":"1.0.0"}' > package-lock.json; }
BASE=$(commit_all empty)
for case in 'package.json|{"dependencies":{"x":"latest"}}|latest' 'w/package.json|{"devDependencies":{"x":"npm:y@next"}}|npm:y@next' \
  'package.json|{"overrides":{"k":{"x@1":"beta"}}}|beta' 'package.json|{"resolutions":{"k/x":"rc"}}|rc'; do
  IFS='|' read -r at text spec <<<"$case"
  rm -rf w package.json; linked '{"link":true,"resolved":"w"}'; pj "$at" "$text"; commit_all tag >/dev/null; nd "$BASE"
  check "pj: the tag $spec in $at, for a name the lock file links, is flagged" says "$(tagged x "$spec")"
done
rm -rf w; pj package.json '{"dependencies":{"x":"^1"}}'; commit_all range >/dev/null; nd "$BASE"
check "pj: a range for a linked name is fine" test "$(grep -c 'asks for this tag' <<<"$out")" = 0
pj package.json '{"dependencies":{"x":"latest"}}'; TAGGED=$(commit_all tag)
lock node_modules/b/node_modules/x '{"link":true,"resolved":"w"}' w '{"version":"1.0.0"}' > package-lock.json; commit_all relink >/dev/null; nd "$TAGGED"
check "pj: a tag on the base is flagged again when the entry it depends on changes" says "$(tagged x latest)"
long=$(printf '1 %.0s' {1..129})
pj package.json "{\"dependencies\":{\"x\":\"$long\"}}"; commit_all long >/dev/null; nd "$BASE"
check "pj: a spec over 256 characters is a tag to npm, however it reads" says "$(tagged x "$long")"
rm package.json
for slow in "$(printf '1  %.0s' {1..40})!" "$(printf ' || %.0s' {1..40})!"; do
  lock node_modules/a "$(asks x "$slow")" > package-lock.json; commit_all slow >/dev/null
  timeout 10 python3 -I "$ND" "$BASE" >/dev/null 2>&1; code=$?
  check "npm: the spec '${slow:0:12}...' is judged in under 10 seconds" test "$code" = 0
done
for link in 1 0 '"x"' '{}' '[]' null; do
  linked "{\"link\":$link,\"resolved\":\"w\"}"; commit_all link >/dev/null; nd "$BASE"
  check "npm: link $link, which npm may read another way, exits 2 and names the entry" test "$code" = 2 -a "$(grep -c 'entry "node_modules/x"' <<<"$out")" = 1
done
linked "$(entry base 1.0.0 "$(tgz base 1.0.0)" '{"name":"base","link":false}')"; commit_all nolink >/dev/null; nd "$BASE"
check "npm: link false is an ordinary entry" test "$code" = 0

newrepo pjmore
missing() { grep -E '^FLAGGED  npm:[^ ]+: not found' <<<"$out" | sed 's/^FLAGGED  npm:\([^ ]*\): .*/\1/' | LC_ALL=C sort | tr '\n' ' '; }
export ARMATURE_DEPS_REGISTRY_FIXTURE="$R/none.json"
BASE=$(commit_all empty)
head_is() { pj sub/package.json "$1"; commit_all head >/dev/null; nd "${2:-$BASE}"; }
head_is '{"dependencies":{"brand-new":"catalog:","named":"catalog:react18"}}'
check "pj: a pnpm catalog: spec is looked up by name" test "$code" = 1 -a "$(missing)" = 'brand-new named ' -a -z "$(sources)"
head_is '{"dependencies":{"a":"patch:lodash@npm%3A4.17.21#~/.yarn/patches/l.patch"},"devDependencies":{"c":"patch:c@patch%3Ac@npm%253A1.0.0%23a.patch#b.patch"},
  "resolutions":{"b@npm:^1":"patch:b@npm%3A1.0.0#./p.patch::locator=x"}}'
check "pj: a yarn patch of a registry version is not a source, and the patched name is looked up" test "$(missing)" = 'b c lodash ' -a -z "$(sources)"
head_is '{"dependencies":{"d":"patch:a@https%3A%2F%2Fh.test%2Fa.tgz#p.patch","e":"jsr:^1","f":"exec:./x.js"}}'
check "pj: a patch of a URL, jsr: and an unknown protocol are flagged as sources" test "$(sources)" = "$( { gone d https://h.test/a.tgz; gone e jsr:^1; gone f exec:./x.js; } | LC_ALL=C sort)"
head_is '{"dependencies":{"a":"file:vendor/a.tar_gz","b":"b.TARxGZ"}}'
check "pj: a tarball is what npm's pattern says, with any character for the dot in tar.gz" test "$(sources)" = "$( { gone a file:vendor/a.tar_gz; gone b b.TARxGZ; } | LC_ALL=C sort)"
pj sub/package.json '{"devDependencies":{"x":"https://h.test/x.tgz"},"peerDependencies":{"x":"^1"}}'; X=$(commit_all x)
head_is '{"devDependencies":{"x":"https://h.test/x.tgz"},"peerDependencies":{"x":"^1"},"overrides":{"y":"$x"}}' "$X"
check "pj: \$name takes the spec of every table that names it" test "$(sources)" = "$(gone y https://h.test/x.tgz)"
head_is '{"overrides":{"x@https://h.test/k.tgz":{},"p":{"@s/y@git+https://h.test/y":{"q":"1.0.0"}},"r@https://h.test/r.tgz":{".":"1.0.0"},"s@^1":{}}}'
check "pj: an override with no . takes the spec in its key" test "$(sources)" = "$( { gone x https://h.test/k.tgz; gone @s/y git+https://h.test/y; } | LC_ALL=C sort)"
head_is '{"pnpm":{"packageExtensions":{"k@1":{"dependencies":{"a":"a/b"},"optionalDependencies":{"b":"c/d"},"peerDependencies":{"c":"e/f"}}}}}'
check "pj: pnpm packageExtensions are checked" test "$(sources)" = "$( { gone a a/b; gone b c/d; gone c e/f; } | LC_ALL=C sort)"
head_is '{"dependencies":{"a":"user:hunter2@h.test:o/r","b":"git@h.test:o/r","c":"u:p@ss@h.test:r"}}'
want=$({ gone a '***@h.test:o/r'; gone b git@h.test:o/r; gone c '***@h.test:r'; } | LC_ALL=C sort)
check "pj: a secret in an scp-like address is not printed, and git@host:path stays readable" test "$(sources)" = "$want"
head_is '{"dependencies":{"//":"see https://h.test"},"overrides":{"//":"a/b","p":{"//":"c/d"}}}'
check "pj: a // comment key is not a dependency" test "$code" = 0
head_is '{"overrides":{"a":"npm:swapped@^1"},"resolutions":{"c":"npm:^2","d":"npm:1.2.3"}}'
check "pj: an override alias with a range is looked up by its real name" test "$(missing)" = 'swapped '
mkdir .github; echo npm:ghost > .github/new-dependency-allowlist.txt; head_is '{"dependencies":{"ghost":"1"}}'
check "new deps: an allowlisted name leads to exit 0" test "$code" = 0
python3 -c 'import json; print(json.dumps({"overrides": {"a" * 200000 + "/": "1.0.0"}}))' > sub/package.json; commit_all key >/dev/null
timeout 10 python3 -I "$ND" "$BASE" >/dev/null 2>&1; code=$?
check "pj: a long override key is read in under 10 seconds" test "$code" = 0
rm -rf sub .github
lock w '{"version":"1.0.0","dependencies":{"a":"file:a.tgz","b":"workspace:*","c":"link:../c","d":"file:../d"}}' > package-lock.json
commit_all ws >/dev/null; nd "$BASE"
check "npm: a workspace entry skips folder specs and no tarball, as package.json does" only 'FLAGGED  npm:a@file:a.tgz: not from the public registry (file:a.tgz)'
lock node_modules/mylib '{"link":true,"resolved":"w"}' w '{"version":"1.0.0"}' > package-lock.json; pj w/package.json '{}'
pj examples/demo/package.json '{"dependencies":{"mylib":"latest"}}'; commit_all demo >/dev/null; nd "$BASE"
check "pj: a tag in a package.json that no lock file covers is not matched with its links" test "$(grep -c 'asks for this tag' <<<"$out")" = 0
rm -rf examples package-lock.json; mkdir -p app
lock node_modules/mylib '{"link":true,"resolved":"../w"}' ../w '{"version":"1.0.0"}' > app/package-lock.json
pj w/package.json '{"dependencies":{"mylib":"latest"}}'; commit_all beside >/dev/null; nd "$BASE"
check "pj: a folder beside the lock file, which it lists, is covered" says "$(tagged mylib latest)"
rm -rf app w; lock node_modules/mylib '{"link":true,"resolved":"w"}' w '{"version":"1.0.0"}' > package-lock.json
pj real/package.json '{"dependencies":{"mylib":"latest"}}'; ln -s real w; commit_all symlink >/dev/null; nd "$BASE"
check "pj: a lock folder with no package.json at its path makes the lock cover every package.json" says "$(tagged mylib latest)"
rm -rf w real package-lock.json
head_is '{"overrides":{"x@https://h.test/a>b.tgz":{},"y@https://h.test/c>d.tgz":{"z":"1.0.0"}}}'
check "pj: only a pnpm key is split at >" test "$(sources)" = "$( { gone x 'https://h.test/a>b.tgz'; gone y 'https://h.test/c>d.tgz'; } | LC_ALL=C sort)"
head_is '{"dependencies":{"brand-new":"patch:brand-new@npm%3Anext#p.patch","other":"patch:other@npm%3Alatest#p.patch"}}'
check "pj: npm: text with no @ in a patch is a tag of the patched package" test "$(missing)" = 'brand-new other '
head_is '{"overrides":{"ms":"npm:swapped"}}'
check "pj: an override alias to a name with no range is looked up" test "$(missing)" = 'swapped '
rm -rf sub; lock node_modules/x '{"link":true,"resolved":"w"}' w '{"version":"1.0.0"}' > package-lock.json; pj w/package.json '{}'
pj package.json '{"pnpm":{"packageExtensions":{"x":{}}}}'; commit_all ext >/dev/null; nd "$BASE"
check "pj: a table a packageExtensions entry lacks gives no spec" test "$code" = 0
rm -rf w package.json package-lock.json

newrepo pjprop
cat > "$R/pj.py" <<'EOF2'
import json, os, random, sys

rng = random.Random(int(sys.argv[1]))
registry = ["^1.0.0", "latest", "1.x", "npm:y@^2", "*"]
local = ["file:../d", "../d", "./d", "workspace:*", "link:d", "portal:d", "catalog:"]
remote = ["https://h.test/a.tgz", "git+https://h.test/r", "o/r", "github:o/r", "d.tgz", "file:d.tar.gz", "npm:y@https://h.test/y"]

def entry(case):
    """A spec and where it goes: a dependency table, or a chain of override selectors."""
    value = rng.choice(rng.choice([registry, local, remote]))
    keys = [f"p{case}k{rng.randrange(3)}" for _ in range(rng.randint(1, 3))]
    where = rng.choice(["dependencies", "devDependencies", "overrides"])
    return (where, tuple(keys if where == "overrides" else keys[:1])), value

def manifest(entries):
    data = {}
    for (where, path), value in entries.items():
        table = data.setdefault(where, {})
        for key in path[:-1]:
            if not isinstance(table.get(key), dict):
                table[key] = {".": table[key]} if key in table else {}
            table = table[key]
        if isinstance(table.get(path[-1]), dict):
            table[path[-1]]["."] = value
        else:
            table[path[-1]] = value
    return data

def sources(entries):
    return {(path if where == "overrides" else (), path[-1], value) for (where, path), value in entries.items() if value in remote}

for case in range(300):
    before = dict(entry(case) for _ in range(rng.randint(0, 6)))
    after = {at: value for at, value in before.items() if rng.random() < 0.8}
    after.update(entry(case) for _ in range(rng.randint(0, 3)))
    os.makedirs(f"c{case}")
    for side, entries in (("base", before), ("head", after)):
        with open(f"c{case}/{side}.json", "w") as handle:
            json.dump(manifest(entries), handle)
    for _, name, value in sources(after) - sources(before):
        print(f"FLAGGED  npm:{name}@{value}: not from the public registry ({value}) in c{case}/package.json")
EOF2
seed_rng $((RANDOM + 1))
want=$(python3 -I "$R/pj.py" "$((RANDOM + 1))" | LC_ALL=C sort -u)
for c in {0..299}; do cp "c$c/base.json" "c$c/package.json"; done; BASE=$(git add -A 'c*/package.json' && git commit -qm base && git rev-parse HEAD)
for c in {0..299}; do cp "c$c/head.json" "c$c/package.json"; done; git add -A 'c*/package.json' && git commit -qm head
ARMATURE_DEPS_REGISTRY_FIXTURE="$R/none.json" nd "$BASE"
check "pj property: the generator made many new sources" test "$(grep -c . <<<"$want")" -gt 80
check "pj property: for package.json pairs with nested overrides, exactly the new non-registry sources are flagged" \
  test "$(sources | LC_ALL=C sort -u)" = "$want"
newrepo except
al() { mkdir -p .github && printf '%s\n' "$@" > .github/new-dependency-allowlist.txt; }
exc() { printf '%s | %s | expires %s | remove when it is old enough' "$1" "$2" "${3:-25/01/2027}"; }
offered() { grep -E '^    (cargo|npm):' <<<"$out"; }
accept() { local lines; lines=$(offered | sed 's/<why>/checked by the owner/'); al "$lines"; nd "$BASE"; }
passed() { [ "$code" = 0 ] && ! grep -q '^FLAGGED' <<<"$out"; }
BASE=$(commit_all empty)
pkg young 1.0.0 "$PUB" > Cargo.lock; commit_all young >/dev/null
export ARMATURE_DEPS_REGISTRY_FIXTURE="$R/index.json"
nd "$BASE"
check "except: a young version is offered the line that clears it, expiring when it is old enough" says '    cargo:young@1.0.0 | <why> | expires 31/12/2026 | remove when it is 7 days old'
al "$(offered)"; nd "$BASE"
check "except: the line is refused until its reason is filled in" test "$code" = 2
rm -rf .github; nd "$BASE"; accept
check "except: the offered line, with a reason, clears the young version" passed
check "except: and says which version it allowed" says 'allowed  cargo:young@1.0.0 (exception in .github/new-dependency-allowlist.txt)'
al "$(exc cargo:young@1.0.0 'a fix' 26/12/2026)"; nd "$BASE"
check "except: a line holds to the end of its expiry day" passed
al "$(exc cargo:young@1.0.0 'a fix' 25/12/2026)"; nd "$BASE"
check "except: an expired line clears nothing" test "$code" = 1
check "except: and is reported" says 'expired  .github/new-dependency-allowlist.txt line 1 (expired 25/12/2026), clears nothing'
al "$(exc cargo:base@1.0.0 'a fix' 01/01/2026)"; printf '[[package]]\nname = "base"\nversion = "1.0.0"\nsource = "%s"\n' "$PUB" > Cargo.lock; commit_all old >/dev/null; nd "$BASE"
check "except: an expired line alone does not fail the check" test "$code" = 0
pkg young 1.0.0 "$PUB" > Cargo.lock; commit_all young >/dev/null
for case in "$(exc cargo:young@1.0.0 'a fix' 26/01/2027)|more than 30 days" "$(exc cargo:young@1.0.0 'a fix' 30/02/2027)|not a date" \
  'cargo:young@1.0.0|not a line' 'serde|not a line' 'npm:evil#x@1 | a | expires 01/01/2027 | remove when x|not a line' "$(exc cargo:young@1.0.0 '  ')|not a line" "$(exc cargo:young 'a fix')|not a line" "$(exc cargo:young@ 'a fix')|no version"; do
  al '# comment' '' "${case%|*}"; nd "$BASE"
  check "except: '${case%|*}' exits 2 with its line number: ${case##*|}" \
    test "$code" = 2 -a "$(grep -c "new-dependency-allowlist.txt line 3: .*${case##*|}" <<<"$out")" = 1
done
al "$(exc cargo:young@1.0.0 'a fix')"$'  \043 after PR \04312' 'npm:x#no space'; nd "$BASE"
check "except: a comment after a space is dropped, and a name line keeps the looser rule" passed
printf 'cargo:young@1.0.0 | a\x20| token hunter2\n' > .github/new-dependency-allowlist.txt; nd "$BASE"
check "except: a malformed line is not printed back" test "$code" = 2 -a "$(grep -c hunter2 <<<"$out")" = 0
printf '[[package]]\nname = "base"\nversion = "1.0.0"\nsource = "git+https://u:hunter2@h.test/r?token=abc#1"\n' > Cargo.lock; commit_all git >/dev/null
al "$(exc cargo:base@1.0.0 'a fix')"; nd "$BASE"
check "except: a line that does not name the other source leaves it flagged" test "$code" = 1
al "$(exc cargo:base@1.0.0 'from git+https://***@h.test/r?***#12 fix')"; nd "$BASE"
check "except: nor does one that names a longer source" test "$code" = 1
al "$(exc cargo:base@1.0.0 'from git+https://***@h.test/r?***#1')"; nd "$BASE"
check "except: nor does the offered reason with its <why> only deleted" test "$code" = 1
rm -rf .github; nd "$BASE"
check "except: the line offered for another source names it, masked" says '    cargo:base@1.0.0 | from git+https://***@h.test/r?***#1 <why> | expires 25/01/2027 | remove when this pull request merges'
accept
check "except: it works as copied, and holds no credential" test "$code" = 0 -a "$(grep -c 'hunter2\|abc' .github/new-dependency-allowlist.txt)" = 0
rm -rf .github Cargo.lock
npm_fx <<EOF2 | jq '."npm:real" = "2020-01-01T00:00:00+00:00"' > "$R/ex.json"
base 1.0.0 $old
young 1.0.0 2026-12-24T10:00:00Z
undated 1.0.0
EOF2
export ARMATURE_DEPS_REGISTRY_FIXTURE="$R/ex.json"
lock node_modules/young "$(entry young 1.0.0)" node_modules/a "$(entry base 1.0.0 'https://me:pw@h.test/a.tgz?sig=1' '{"name":"a"}')" \
  node_modules/b "$(entry base 1.0.0 '' '{"name":"base"}')" node_modules/c "$(entry base 1.0.0 "$(tgz base 1.0.0)" '{"name":"base","hasShrinkwrap":true,"dependencies":{"dep":"o/r"}}')" \
  node_modules/d "$(entry base 1.0.0 'https://h.test/d.tgz' '{"name":"d","hasShrinkwrap":true}')" node_modules/e '{"name":"e","resolved":"git+https://h.test/e#1"}' \
  node_modules/f "$(entry base 9.9.9 "$(tgz young 1.0.0)" '{"name":"base"}')" node_modules/g "$(entry undated 1.0.0 "$(tgz undated 1.0.0)" '{"name":"undated"}')" > package-lock.json
echo '{"dependencies":{"p":"https://me:pw@h.test/p.tgz?sig=1","j":"jsr:^1","k":"exec:./k.js","l":"npm:real@https://h.test/l.tgz","m":"u/r#semver:^1 || 2","n":"u/r:","s1":"ssh://git@h.test:22/o/r.git","s2":"git+ssh://git@github.com:o/r.git#abc","s3":"https://tok:en@npm.corp.test:4873/@s/n/-/n-1.tgz?t=a@b"}, "overrides":{"o":{"q":"github:o/q"}}}' > package.json
{ pkg base 1.0.0 'git+ssh://git@h.test:2222/o/r#abc'; pkg young 1.0.0 'sparse+https://u:p@corp.test:8443/index/'; } > Cargo.lock; commit_all every >/dev/null; nd "$BASE"
for line in 'npm:young@1.0.0 | <why>' 'npm:a@1.0.0 | from https://***@h.test/a.tgz?*** <why>' 'npm:base@1.0.0 | from no resolved URL <why>' 'npm:base@1.0.0 | from own npm-shrinkwrap.json <why>' 'npm:dep@o/r | from o/r <why>' 'npm:d@1.0.0 | from https://h.test/d.tgz <why>' \
  'npm:d@1.0.0 | from own npm-shrinkwrap.json <why>' 'npm:e@ | from git+https://h.test/e#1 <why>' "npm:base@9.9.9 | from $(tgz young 1.0.0) <why>" 'npm:undated@1.0.0 | <why>' 'npm:p@https://***@h.test/p.tgz?*** | from https://***@h.test/p.tgz?*** <why>' 'npm:j@jsr:^1 | from jsr:^1 <why>' \
  'npm:k@exec:./k.js | from exec:./k.js <why>' 'npm:l@npm:real@https://h.test/l.tgz | from npm:real@https://h.test/l.tgz <why>' 'npm:m@u/r#semver:^1 || 2 | from u/r#semver:^1 || 2 <why>' 'npm:q@github:o/q | from github:o/q <why>' 'npm:s1@ssh://git@h.test:22/o/r.git | from ssh://git@h.test:22/o/r.git <why>' 'npm:s2@git+ssh://git@github.com:o/r.git#abc | from git+ssh://git@github.com:o/r.git#abc <why>' 'npm:s3@https://***@npm.corp.test:4873/@s/n/-/n-1.tgz?*** | from https://***@npm.corp.test:4873/@s/n/-/n-1.tgz?*** <why>' 'cargo:base@1.0.0 | from git+ssh://git@h.test:2222/o/r#abc <why>' 'cargo:young@1.0.0 | from sparse+https://***@corp.test:8443/index/ <why>'; do
  check "except: offers ${line}" test "$(grep -cF "    $line | expires " <<<"$out")" = 1
done
accept
check "except: every offered line works as copied, with a reason" passed
keep=$(offered; cat .github/new-dependency-allowlist.txt)
al "$(grep -v 'from own npm-shrinkwrap' <<<"$keep")"; nd "$BASE"
check "except: a shrinkwrap is cleared only by a line that names it" test "$(grep -c '^FLAGGED.*own npm-shrinkwrap' <<<"$out")" = 2
al "$(exc npm:base@1.0.0 'a fix')"; nd "$BASE"
check "except: a missing resolved is cleared only by a line that names it" test "$(grep -c '^FLAGGED  npm:base@1.0.0: no "resolved"' <<<"$out")" = 1
al "$(exc npm:base@9.9.9 'a fix')"; nd "$BASE"
check "except: a registry URL the registry does not give must be named" says 'FLAGGED  npm:base@9.9.9: not found in the registry'
rm package.json package-lock.json Cargo.lock
lock node_modules/base "$(entry base 1.0.0 "$(tgz base 1.0.0)" '{"name":"base","integrity":"sha512-young"}')" > package-lock.json; commit_all integ >/dev/null
al "$(exc npm:base@1.0.0 'a fix')"; nd "$BASE"
check "except: an integrity that is not the registry's cannot be cleared, and no line is offered" test "$code" = 1 -a -z "$(offered)"
lock node_modules/x '{"link":true,"resolved":"w"}' w '{"version":"1.0.0"}' > package-lock.json; echo '{"dependencies":{"x":"latest"}}' > package.json
commit_all tagged >/dev/null; al "$(exc npm:x@latest 'from latest')"; nd "$BASE"
check "except: a tag beside a link cannot be cleared, and no line is offered" test "$code" = 1 -a -z "$(offered)"
rm -rf package.json .github
one "$(entry base 9.9.9 '' '{"name":"base"}')"; al "$(exc npm:base@9.9.9 'a fix')"; nd "$BASE"
check "except: a version the registry lacks still shows its missing resolved" test "$(grep -c '^FLAGGED.*no "resolved"' <<<"$out")" = 1
one "$(entry base 9.9.9 "$(tgz base 9.9.9)" '{"name":"base","hasShrinkwrap":true}')"; al "$(exc npm:base@9.9.9 "from $(tgz base 9.9.9) fix")"; nd "$BASE"
check "except: and its own shrinkwrap" test "$code" = 1 -a "$(grep -c '^FLAGGED.*own npm-shrinkwrap' <<<"$out")" = 1
pj package.json '{"dependencies":{"a":"https://evil.test/x.tgz#@github.com:good/r","b":"https://evil.test\\@github.com/x.tgz","c":"u/r | x | expires 02/01/2027 | remove when done #"}}'
al "$(exc 'npm:a@***@github.com:good/r' 'from ***@github.com:good/r fix')" "$(exc 'npm:b@https://***@github.com/x.tgz' 'from https://***@github.com/x.tgz fix')"
lock node_modules/x "$(entry base 9.9.9 "$(tgz base 9.9.9)" '{"name":"evil#x"}')" > package-lock.json; commit_all masked >/dev/null; rm -rf .github/x; nd "$BASE"
check "except: a source whose masking hides its host, or that our parser reads another way, gets no line and none clears it" test "$(grep -c '^FLAGGED' <<<"$out")" = 4 -a "$(offered | grep -c 'npm:[ab]@\|evil#x')" = 0 -a "$(offered | grep -c 'npm:c@')" = 0
rm -rf package.json package-lock.json .github
lock node_modules/mylib '{"link":true,"resolved":"my-node_modules"}' my-node_modules '{"version":"1.0.0"}' > package-lock.json
pj real/package.json '{"dependencies":{"mylib":"latest"}}'; ln -s real my-node_modules; commit_all symlink >/dev/null; nd "$BASE"
check "pj: a linked folder with node_modules inside its name is still a local folder" says "$(tagged mylib latest)"
rm -rf my-node_modules real package-lock.json
export ARMATURE_DEPS_REGISTRY_FIXTURE="$R/none.json"
head_is '{"overrides":{"a":"npm:1.2.3"},"pnpm":{"overrides":{"b":"npm:2.0.0"}},"resolutions":{"c":"npm:3.0.0"}}'
check "pj: a version-like alias is a package name to npm, and a version only in resolutions" test "$(missing)" = '1.2.3 2.0.0 '
newrepo exprop
export ARMATURE_DEPS_REGISTRY_FIXTURE="$R/index.json"
BASE=$(commit_all empty)
cat > "$R/ex.py" <<'EOF2'
import datetime, random, sys
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
from dependency_files import allowlist, source_need
redacted = __import__("check-new-deps").redacted
rng = random.Random(int(sys.argv[2]))
today = datetime.date(2026, 12, 26)
names = ["cargo:a-b_1", "npm:zod", "npm:@s/n", "npm:a.b"]
words = ["fix", "CVE-2026-0000", "from x", "3.99.0 is 7 days old", "é", "a#b", "|x"]
for case in range(3000):
    target = f"{rng.choice(names)}@{rng.choice(['1.0.0', '2.0.0-rc.1', 'https://h.test/a#1', 'u/r#semver:^1 || 2'])}"
    days = rng.randint(-40, 40)
    date = today + datetime.timedelta(days)
    fields = [target, " ".join(rng.choices(words, k=rng.randint(1, 3))), f"expires {date:%d/%m/%Y}",
              "remove when " + rng.choice(words)]
    line = rng.choice(["", "  "]) + " | ".join(fields) + rng.choice(["", " ", "\r", " \043 a | b"])
    try:
        found = allowlist(line, today)
    except ValueError:
        assert days > 30, line
    else:
        assert days <= 30 and found[0] == set() and [(e.target, e.expires) for e in found[1]] == [(target, date)], line
    drop = rng.randrange(4)
    short = [f for i, f in enumerate(fields) if i != drop]
    if rng.random() < 0.3:
        short = [f if i != drop else rng.choice(["", " ", "#"]) for i, f in enumerate(fields)]
    if drop == 0 and rng.random() < 0.5:
        short = [rng.choice(names), *fields[1:]]
    try:
        allowed = allowlist(" | ".join(short), today)
    except ValueError:
        pass
    else:
        assert allowed == (set(), []) and short[0] == "#", short
    lines = [rng.choice(["", "\043 c", rng.choice(names), rng.choice(names) + rng.choice(["#c", "  \043 c | d", " "])])
             for _ in range(rng.randint(0, 5))]
    assert allowlist("\n".join(lines), today) == ({s.split("#", 1)[0].strip() for s in lines} - {""}, []), lines
    scheme, user = rng.choice(["https://", "git+ssh://", ""]), rng.choice(["git@", "u:pw@"])
    tail = rng.choices(["a", "@", "/", "#", "?", ":", "\\", "github.com:"], k=rng.randrange(7))
    source = scheme + user + "evil.test" + rng.choice("/#?\\" if scheme else ":?#") + "".join(tail)
    assert source_need(source, redacted(source)) is None or "evil.test" in redacted(source), source
    for source in ("GIT+ssh://" + rng.choice(["", "x@"]) + "evil.test:p@good.test/r", "evil.test:x@good.test:o/" + "".join(tail)):
        assert source_need(source, redacted(source)) is None, source
    assert "s3cret" not in redacted(rng.choice(["https://", "ssh://"]) + rng.choice(["git@s3cret@", "a@b:s3cret/@", "git:s3cret@"]) + "h.test:22/r")
EOF2
seed_rng $((RANDOM + 1))
python3 -I "$R/ex.py" "${ND%/*}" "$((RANDOM + 1))"; code=$?
check "except property: only a complete line in date parses, and name lines read as before" test "$code" = 0
: > Cargo.lock; : > "$R/rows"; : > "$R/lines"; : > "$R/want"
for c in {1..120}; do
  pkg "p$c" 1.0.0 "$PUB" >> Cargo.lock; echo "p$c 1.0.0 2026-12-25T00:00:00Z" >> "$R/rows"
  case $((RANDOM % 6)) in
    0) exc "cargo:p$c@1.0.0" why >> "$R/lines" ;;
    1) exc "cargo:p$c@1.0.0" why 25/12/2026 >> "$R/lines" ;;
    2) exc "cargo:p$c@1.0.1" why >> "$R/lines" ;;
    3) exc "npm:p$c@1.0.0" why >> "$R/lines" ;;
    4) printf 'cargo:p%s' "$c" >> "$R/lines" ;;
  esac
  echo >> "$R/lines"
  grep -q "^cargo:p$c@1.0.0 | why | expires 25/01/2027 " "$R/lines" || echo "cargo:p$c@1.0.0" >> "$R/want"
done
commit_all many >/dev/null; index_fx < "$R/rows" > "$R/many.json"; al "$(cat "$R/lines")"
ARMATURE_DEPS_REGISTRY_FIXTURE="$R/many.json" nd "$BASE"
check "except property: a live line clears its own version and no other" \
  test -s "$R/want" -a "$(grep '^FLAGGED' <<<"$out" | sed 's/^FLAGGED  \([^ ]*\): .*/\1/' | LC_ALL=C sort)" = "$(LC_ALL=C sort "$R/want")"
unset ARMATURE_DEPS_REGISTRY_FIXTURE ARMATURE_NOW

newrepo semgrep
RS="$ROOT/template/.github/scripts/run-semgrep.py"; SHA=$(printf 'a%.0s' {1..40})
export SG="$R/sg"; mkdir -p "$SG/bin"
{ echo '#!/usr/bin/env bash'; cat <<'EOF2'; } > "$SG/bin/pipx"
echo "$*" >> "$SG/pipx.args"; pwd -P > "$SG/pipx.cwd"; echo 'stderr hunter2' >&2
[ -z "${SG_PIPX_RC:-}" ] || exit "$SG_PIPX_RC"
from="$SG/semgrep"; [ ! -d __pypackages__ ] || from=__pypackages__/semgrep
mkdir -p "$PIPX_BIN_DIR" "$PIPX_HOME/venvs/semgrep/bin" && cp "$from" "$PIPX_BIN_DIR/semgrep" && cp "$SG/python" "$PIPX_HOME/venvs/semgrep/bin/python"
EOF2
{ echo '#!/usr/bin/env bash'; cat <<'EOF2'; } > "$SG/python"
echo "rules $1 $2 ${*: -2}" >> "$SG/calls"; pwd -P > "$SG/list.cwd"; cat "$SG/list"; echo 'stderr hunter2' >&2; exit "${SG_LIST_RC:-0}"
EOF2
{ echo '#!/usr/bin/env bash'; cat <<'EOF2'; } > "$SG/semgrep"
echo "$*" >> "$SG/calls"
case "$*" in
  *--test*) cat "$SG/test"; exit "${SG_TEST_RC:-0}" ;;
esac
echo "$*" > "$SG/args"; pwd -P > "$SG/cwd"; echo "$0 ${PYTHONSAFEPATH-} ${PIPX_HOME-}" > "$SG/env"
if [ -n "${SG_HANG:-}" ]; then trap 'echo int > "$SG/int"' INT; bash -c 'trap "" INT; exec sleep 30' & echo $! > "$SG/pid"; wait; fi
cat "$SG/out"; echo 'stderr hunter2' >&2; exit "${SG_RC:-0}"
EOF2
chmod +x "$SG/bin/pipx" "$SG/semgrep" "$SG/python"; git commit -q --allow-empty -m base; mkdir sub
sg() { rm -f "$SG/args" "$SG/calls" "$SG/pipx.args"; out=$(PATH="$SG/bin:$PATH" python3 -I "${SGS:-$RS}" "$@" 2>&1); code=$?; }
sg_out() { jq -n --arg s "$1" --arg p "${2:-src/run.py}" --argjson e "${3:-[]}" '{errors: $e, paths: {scanned: ["a", "b"]},
  results: [{check_id: "py.shell-true", path: $p, start: {line: 12}, extra: {severity: $s, lines: "hunter2", message: "hunter2"}}]}' > "$SG/out"; }
gave() { [ "$code" = "$1" ] && [ "$out" = "$2" ]; }
AGAIN="Run the job again. If it fails again, check that the checkout has full history (fetch-depth: 0) and that semgrep.dev is reachable. If every run fails like this, see docs/security-checks.md."
unfinished() { gave 2 "${3:+$3$'\n'}run-semgrep: the scan did not finish ($1). This is not a finding, and not a pass."$'\n'"${2:-$AGAIN}"; }
SCAN="scan --config p/default --json --metrics=off --disable-nosem --timeout 30 --exclude .github/semgrep"
sg_out ERROR; sg "$SHA"; check "semgrep: a blocking finding on a base exits 1 and prints only rule, severity, path and line" \
  gave 1 $'BLOCKED  py.shell-true (ERROR) src/run.py:12\n2 files scanned.\n1 new high-severity finding. Fix it, or ask the owner to review it.'
check "semgrep: the scan has every flag, and the base" test "$(cat "$SG/args")" = "$SCAN --baseline-commit $SHA"
check "semgrep: pipx installs the pinned version" test "$(cat "$SG/pipx.args")" = "install semgrep==1.189.0"
isolated() { local at program="" safe="" home=""; at=$(cat "$SG/pipx.cwd"); read -r program safe home < "$SG/env"
  [ -n "$at" ] && [[ $at/ != "$(pwd -P)"/* ]] && [ ! -e "$at" ] && [ "$program $safe $home" = "$at/bin/semgrep 1 $at/home" ]; }
check "semgrep: pipx runs outside the checkout, then semgrep by its full path there, and the folder is removed" isolated
mkdir __pypackages__; printf '#!/bin/sh\necho planted\n' > __pypackages__/semgrep; chmod +x __pypackages__/semgrep
cd sub; sg "$SHA"; cd ..
check "semgrep: a planted __pypackages__ changes nothing" test "$code" = 1 -a "$(head -1 <<<"$out")" = 'BLOCKED  py.shell-true (ERROR) src/run.py:12'
check "semgrep: run from a subfolder, it scans from the top of the repository" test "$(cat "$SG/cwd")" = "$(pwd -P)"
rm -rf __pypackages__; SG_PIPX_RC=1 sg "$SHA"; check "semgrep: a failed install exits 2" unfinished "Semgrep could not be installed, pipx exit 1"
check "semgrep: and nothing is scanned after it" test ! -e "$SG/args"
sg; check "semgrep: with no base a finding is reported only" gave 0 $'found    py.shell-true (ERROR) src/run.py:12\n2 files scanned.\n1 finding, reported only.'
check "semgrep: with no base there is no baseline flag" test "$(cat "$SG/args")" = "$SCAN"
sg_out WARNING src/run.py '[{"level": "warn", "type": "Syntax error", "path": "bad.py", "message": "hunter2"},
  {"level": "warn", "type": ["PartialParsing", [{"path": "bad.py"}]], "path": "bad.py"}]'; sg "$SHA"
MISSED="Findings in the files not fully checked can be missed."
check "semgrep: a lower severity passes, a file read in part is listed once, and the summary says what it can miss" \
  gave 0 $'found    py.shell-true (WARNING) src/run.py:12\nnot fully checked  bad.py\n2 files scanned.\nno new high-severity finding in what was checked. '"$MISSED"
sg; check "semgrep: a report names the same limit" test "$(tail -1 <<<"$out")" = "1 finding, reported only. $MISSED"
echo '{"results": [], "paths": {"scanned": ["a"]}, "errors": [{"level": "warn", "type": "Timeout", "path": "a"}]}' > "$SG/out"; sg "$SHA"; UNCHECKED="Semgrep could not check a file or run a rule"
FILE_HELP="Running the job again will not help if the same file or rule fails every time: see docs/security-checks.md."
check "semgrep: a rule timeout that emptied the results is not a pass, and names the file" unfinished "$UNCHECKED" "$FILE_HELP" 'not checked  a (Timeout)'
jq -n '{results: [], paths: {scanned: []}, errors: [{level: "warn", type: "Timeout", path: "src/big.py"}, {level: "warn", type: "Timeout", path: "src/big.py"},
  {level: "warn", type: "hunter2", path: "::error::x", message: "hunter2"}, {level: "warn", type: "Out of memory"}]}' > "$SG/out"; sg "$SHA"
check "semgrep: each file not checked is listed once, safely, with only a known type" \
  unfinished "$UNCHECKED" "$FILE_HELP" $'not checked  src/big.py (Timeout)\nnot checked  \\x3A:error\\x3A:x'
echo '{"results": [], "errors": [], "paths": {"scanned": []}}' > "$SG/out"; sg "$SHA"; check "semgrep: an empty scan passes and says so" gave 0 $'0 files scanned.\nno new high-severity finding.'
jq -n '{errors: [], paths: {scanned: ["a"]}, results: [("ERROR", "HIGH") as $s | {check_id: "r", path: "a", start: {line: 1}, extra: {severity: $s}}]}' > "$SG/out"
sg "$(printf 'b%.0s' {1..64})"
check "semgrep: a 64 character id is accepted, and two blocking findings are counted" \
  gave 1 $'BLOCKED  r (ERROR) a:1\nBLOCKED  r (HIGH) a:1\n1 file scanned.\n2 new high-severity findings. Fix them, or ask the owner to review them.'
sg_out SEVERE $'x\n::error::y##[z]'; sg "$SHA"; check "semgrep: an unknown severity blocks, and a path cannot issue a workflow command" test "$code" = 1 -a "$(head -1 <<<"$out")" = 'BLOCKED  py.shell-true (SEVERE) x\x0A\x3A:error\x3A:y#\x23[z]:12'
USAGE="usage: run-semgrep.py [BASE_SHA], where BASE_SHA is a full commit id"
for bad in '' HEAD abc123 "$SHA$SHA" "-$SHA"; do
  sg "$bad"; check "semgrep: the argument '$bad' is not a commit id: exit 2, no scan" unfinished "$USAGE"
  check "semgrep: and Semgrep is not started for '$bad'" test ! -e "$SG/args"
done
sg "$SHA" "$SHA"; check "semgrep: an extra argument is a usage error" unfinished "$USAGE"
sg_out ERROR
for n in 1 2 7; do SG_RC=$n sg "$SHA"; check "semgrep: Semgrep exit $n is a scan that did not finish" unfinished "Semgrep exit $n"; done
sg_out ERROR src/run.py '[{"level": "error", "message": "hunter2"}]'; sg; check "semgrep: a JSON error of level error exits 2, with no base too" unfinished "Semgrep reported an error"
for bad in '' 'hunter2' '{"results": []}' '{"results": {}, "errors": []}' '{"results": [], "errors": ""}' '{"results": [], "errors": []}' \
  '{"results": [], "errors": [], "paths": {"scanned": 3}}'; do
  printf '%s' "$bad" > "$SG/out"; sg "$SHA"
  check "semgrep: the output '$bad' cannot be read: exit 2" test "$code" = 2 -a "$(grep -c 'could not be read' <<<"$out")" = 1 -a "$(grep -c hunter2 <<<"$out")" = 0
done
out=$(PATH="$R/none" "$(command -v python3)" -I "$RS" 2>&1); code=$?
check "semgrep: no pipx is exit 2" unfinished "unexpected error: FileNotFoundError"
cp "$RS" "$R/run-semgrep.py"; SGS="$R/run-semgrep.py" sg; check "semgrep: a missing ci_text.py is exit 2, never the exit of a finding" test "$code" = 2
stopped() { local i pid; pid=$(cat "$1") || return 1; for i in {1..50}; do grep -q '^State:[[:space:]]*[^Z]' "/proc/$pid/status" 2>/dev/null || return 0; sleep 0.1; done; return 1; }
sg_out ERROR; rm -f "$SG/int" "$SG/pid"; trap '' INT; SG_HANG=1 ARMATURE_SEMGREP_TIMEOUT=3 sg "$SHA"; trap - INT
check "semgrep: over the time limit is exit 2" unfinished "over the time limit"
check "semgrep: Semgrep is interrupted first, so that it can put the checkout back" test -s "$SG/int"
check "semgrep: and the children of the child are stopped" stopped "$SG/pid"
mkdir -p .github/semgrep/py; echo 'rules: []' > .github/semgrep/py/a.yaml
tests_out() { jq -n --argjson c "$1" --argjson m "${2:-{\}}" '{config_missing_tests: [], config_with_errors: [], results: {".github/semgrep/py/a.yaml": {checks: $c}}} + $m' > "$SG/test"; }
A=.github/semgrep/py/a.yaml
listed() { jq -n '[$ARGS.positional[] | split("|") | [.[0], .[1], .[2], .[3]]]' --args "$@" > "$SG/list"; }
loaded() { local id rules=(); for id; do rules+=("$A|github.semgrep.py.$id|$id"); done; listed "${rules[@]}"; }
passing='{passed: true, matches: {"a.py": {expected_lines: [2]}, "b.py": {expected_lines: []}}}'
ran() { sed 's/ --config p.default .*/ scan/; s/^scan --test .*/test/; s/^rules .*/rules/' "$SG/calls" 2>/dev/null | paste -sd' ' -; }
RULE_HELP="Fix the rule or its test in .github/semgrep: see docs/security-checks.md."
refused() { unfinished "$1" "$RULE_HELP" "${2:-}" && [ ! -e "$SG/args" ]; }
sg_out ERROR; tests_out "$(jq -n "{r1: $passing}")"; loaded r1; cd sub; sg "$SHA"; cd ..
check "semgrep local: rules are listed and tested, then scanned with the registry rules, after one install" \
  test "$code $(ran) $(wc -l < "$SG/pipx.args")" = "1 rules test scan scan 1"
check "semgrep local: the scan takes the rules folder as a second config" \
  test "$(cat "$SG/args")" = "$SCAN --config .github/semgrep --baseline-commit $SHA"
check "semgrep local: the list and the test run on the rules folder, the list from outside the checkout" \
  test "$(head -2 "$SG/calls")" = "rules -I -c $(pwd -P) .github/semgrep"$'\n''scan --test --json --metrics=off --disable-nosem .github/semgrep' \
  -a "$(cat "$SG/list.cwd")" = "$(cat "$SG/pipx.cwd")"
check "semgrep local: the log says how many rules were tested" test "$(head -1 <<<"$out")" = '1 local rule tested.'
tests_out "$(jq -n "{r1: $passing, r2: {passed: false, matches: {}}}")"; SG_TEST_RC=1 sg "$SHA"
check "semgrep local: a failed rule test exits 2, names the rule and scans nothing" \
  refused "a local rule test failed" 'test failed  .github/semgrep/py/a.yaml  r2'
tests_out "$(jq -n "{r1: $passing}")"; SG_TEST_RC=1 sg "$SHA"
check "semgrep local: a failed autofix test, which names no rule, exits 2" refused "a local rule test failed"
loaded r1 r2; sg
check "semgrep local: a second rule with no test in a tested file exits 2, with no base too" \
  refused "a local rule has no test" 'no test  github.semgrep.py.r2'
loaded r1
for checks in '{}' '{"r1": {"passed": true, "matches": {"a.py": {"expected_lines": []}}}}'; do
  tests_out "$checks"; sg "$SHA"
  check "semgrep local: a test file with no annotation for a match is no test ($checks)" \
    refused "a local rule has no test" 'no test  github.semgrep.py.r1'
done
tests_out '{}' '{"config_missing_tests": [".github/semgrep/b.yml"]}'; sg "$SHA"
check "semgrep local: a rule file with no test file exits 2" refused "a local rule has no test" 'no test  .github/semgrep/b.yml'
tests_out '{}' '{"config_with_errors": [{"filename": ".github/semgrep/::x.yml", "error": "hunter2"}]}'; sg "$SHA"
check "semgrep local: a rule file Semgrep cannot load exits 2 though the test exits 0, and prints no error text" \
  refused "Semgrep could not load a local rule" 'not loaded  .github/semgrep/\x3A:x.yml'
tests_out "$(jq -n "{r1: $passing}")"; SG_TEST_RC=2 sg "$SHA"
check "semgrep local: rule tests that did not run exit 2" refused "the local rule tests failed or did not run, Semgrep exit 2"
SG_LIST_RC=1 sg "$SHA"; check "semgrep local: rules that cannot be listed exit 2" refused "the local rules could not be listed, Semgrep's Python exit 1"
for file in test list; do
  tests_out "$(jq -n "{r1: $passing}")"; loaded r1; echo '{"hunter2": 1}' > "$SG/$file"; sg "$SHA"
  check "semgrep local: $file output that cannot be read exits 2" unfinished "its output could not be read"
done
tests_out "$(jq -n "{r1: $passing}")"
untested() { refused "$@" && ! grep -q -- --test "$SG/calls"; }
listed "$A|github.semgrep.py.r1|r1" ".github/semgrep/py/b.yml|github.semgrep.py.r1|r1"; sg "$SHA"
check "semgrep local: an id used by two rules exits 2 before any test" \
  untested "two local rules have the same id" 'repeated id  github.semgrep.py.r1'
listed "$A|github.semgrep.py.r1|r1" ".github/semgrep/b.yml|github.semgrep.r1|r1"; sg "$SHA"
check "semgrep local: a test of an id in one file does not count for that id in another" \
  refused "a local rule has no test" 'no test  github.semgrep.r1'
listed "$A|github.semgrep.py.r1|r1|join"; sg "$SHA"
check "semgrep local: a join rule exits 2 before any test" untested "join rules are not supported" 'join rule  github.semgrep.py.r1'
listed "$A"; sg "$SHA"
check "semgrep local: a rule file that cannot be listed is named" untested "Semgrep could not load a local rule" "not loaded  $A"
loaded r1; tests_out '{"\"hunter2\"  \u0023 ruleid: r1": {"passed": false, "matches": {}}}'; SG_TEST_RC=1 sg "$SHA"
check "semgrep local: a failed check named by test file text prints the rule file only" refused "a local rule test failed" "test failed  $A"
tests_out '{}'; loaded 'hunter2 x'; sg "$SHA"
check "semgrep local: an id that is not a plain name prints the rule file only" refused "a local rule has no test" "no test  $A"
for pair in '../../../README.md .github/semgrep/py/out.yml' '../.. .github/semgrep/linked'; do
  read -r target link <<<"$pair"; ln -s "$target" "$link"; sg "$SHA"
  check "semgrep local: a link in the rules folder exits 2 before anything runs ($link)" \
    test "$code $(head -1 <<<"$out") $(ran)" = "2 link  $link "
  rm "$link"
done
mv .github/semgrep real-rules; ln -s ../real-rules .github/semgrep; sg "$SHA"
check "semgrep local: a rules folder that is a link exits 2" test "$code $(head -1 <<<"$out") $(ran)" = "2 link  .github/semgrep "
rm .github/semgrep; mv real-rules .github/semgrep
mkdir -p "$SG/stub/semgrep" "$SG/stub/ruamel" top/.github/semgrep
touch "$SG/stub/semgrep/__init__.py" "$SG/stub/ruamel/__init__.py"
cat > "$SG/stub/semgrep/config_resolver.py" <<'EOF2'
def read_config_folder(loc):
    return [(str(path), path.read_text(), str(path)) for path in sorted(loc.rglob("*"))]
EOF2
printf 'def prepend_rule_path(path, rule):\n    return "full." + rule\n' > "$SG/stub/semgrep/rule_lang.py"
printf 'import json\nclass YAML:\n    def __init__(self, **how):\n        self.load = json.loads\n' > "$SG/stub/ruamel/yaml.py"
echo '{"rules": [{"id": "x"}, {"id": "y", "mode": "join"}]}' > top/.github/semgrep/a.yml; echo 'hunter2' > top/.github/semgrep/b.yml
out=$(cd "$SG" && PYTHONPATH="$SG/stub" python3 -c "$(python3 -c 'import runpy, sys; print(runpy.run_path(sys.argv[1])["LIST_RULES"])' "$RS")" "$R/semgrep/top" .github/semgrep)
check "semgrep local: the listing program gives each rule's file, full id, id and mode, and marks a broken file" test "$(jq -c . <<<"$out")" = \
  '[[".github/semgrep/a.yml","full.x","x",null],[".github/semgrep/a.yml","full.y","y","join"],[".github/semgrep/b.yml",null,null,null]]'
rm -r top
rm -r .github/semgrep; : > .github/semgrep; sg "$SHA"
check "semgrep local: a rules folder that cannot be read is not the same as no rules" unfinished "unexpected error: NotADirectoryError"
rm .github/semgrep; mkdir .github/semgrep; echo x > .github/semgrep/README.md; sg "$SHA"
check "semgrep local: a folder with no .yml or .yaml file changes nothing" test "$code $(cat "$SG/calls")" = "1 $SCAN --baseline-commit $SHA"
rm -r .github
cat > "$R/sg.py" <<'EOF2'
import io, json, random, sys, tempfile
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
rs = __import__("run-semgrep")
rng = random.Random(int(sys.argv[2]))
MARK, BASE = "hunter2", "a" * 40
state = {}
class Child:
    pid = 0
    def __init__(self, command, stdout, **options):
        listing = "list" if command[0].endswith("/python") else "scan"
        state["ran"].append(next((flag for flag in ("--test", "install") if flag in command), listing))
        self.scan = state["ran"][-1] == "scan"
        stdout.write(state["out"] if self.scan else state.get(state["ran"][-1], b""))
    def wait(self, timeout=None):
        if not self.scan:
            state["given"].append(timeout)
            return state["tested"] if state["ran"][-1] == "--test" else 0
        state["waits"].append(timeout)
        if state["slow"] == "twice" and len(state["waits"]) > 1:
            raise KeyboardInterrupt
        if state["slow"]:
            raise rs.subprocess.TimeoutExpired("semgrep", timeout)
        return state["code"]
    def poll(self):
        return None if self.scan and state["slow"] else 0
rs.subprocess.Popen, rs.os.killpg = Child, lambda pid, sent: state["sent"].append(sent)
rs.repo_top = lambda: "."
def run(argv, report, code=0, slow=False, tested=0):
    state["tested"] = tested
    state.update(out=report if isinstance(report, bytes) else json.dumps(report).encode(), code=code, slow=slow,
                 sent=[], waits=[], ran=[], given=[])
    out = io.TextIOWrapper(io.BytesIO())
    sys.stdout = sys.stderr = out
    try:
        got = rs.run(argv)
    finally:
        sys.stdout, sys.stderr = sys.__stdout__, sys.__stderr__
    text = out.buffer.getvalue().decode("utf-8", "surrogateescape")
    assert MARK not in text and "::" not in text and "##[" not in text, (report, text)
    return got, text
severities = ["ERROR", "HIGH", "CRITICAL", "WARNING", "INFO", "LOW", "MEDIUM", "INVENTORY", "EXPERIMENT", "error", "", "NEW"]
odd = ["a.py", "::error::x", "a##[group]b", "a\nb:", "\udcff", "é b"]
parsed = ["Lexical error", "Syntax error", "Other syntax error", "AST builder error", ["PartialParsing", [MARK]]]
others = ["Timeout", "Out of memory", "Fixpoint timeout", "Missing plugin", ["IncompatibleRule", MARK], "Rule parse error",
          "PatternParseError", "SemgrepError", "syntax error", "", MARK, None, 7, [], [MARK], [None], {MARK: 1}]
def finding():
    return {"check_id": rng.choice(odd), "path": rng.choice(odd), "start": {"line": rng.randrange(1, 999), "col": 1},
            "extra": {"severity": rng.choice(severities), "lines": MARK, "message": MARK, "fix": MARK, "metadata": {"a": MARK}}}
def report(least=0):
    warns = [{"level": rng.choice(["warn", "info"]), "type": rng.choice(parsed), "path": rng.choice(odd), "message": MARK}
             for _ in range(rng.randrange(3))]
    return {"results": [finding() for _ in range(rng.randrange(least, 4))], "errors": warns,
            "paths": {"scanned": rng.sample(odd, rng.randrange(3))}}
for case in range(3000):
    found, argv = report(), rng.choice([[], [BASE]])
    blocking = sum(r["extra"]["severity"] not in ("INFO", "LOW", "MEDIUM", "WARNING") for r in found["results"])
    got, text = run(argv, found)
    assert got == (1 if argv and blocking else 0), (argv, found, text)
    assert text.count("BLOCKED  ") == (blocking if argv else 0), (argv, found, text)
for code in [*range(1, 256), -1, -9, -15]:
    got, text = run(rng.choice([[], [BASE]]), report(1), code)
    assert got == 2 and f"Semgrep exit {code}" in text, (code, got, text)
for case in range(3000):
    bad = report(1)
    one = rng.choice(bad["results"])
    wrong = rng.choice([None, 7, MARK, {}, {MARK: 1}])
    kind = rng.randrange(7)
    if kind == 0:
        raw = json.dumps(bad).encode()
        bad = raw[:rng.randrange(len(raw))]
    elif kind == 1:
        key = rng.choice(["results", "errors", "paths"])
        bad.pop(key) if rng.random() < 0.2 else bad.update({key: wrong})
    elif kind == 2:
        key = rng.choice(["check_id", "path", "start", "extra"])
        one.pop(key) if rng.random() < 0.3 else one.update({key: rng.choice([None, 7, [], {}])})
    elif kind == 3:
        one[rng.choice(["extra", "start"])] = {"severity": rng.choice([None, 7, []]), "line": rng.choice([None, MARK])}
    elif kind == 4:
        bad["errors"].append({"level": rng.choice(["error", "fatal", "", None]), "message": MARK})
    elif kind == 5:
        bad["errors"].append(rng.choice([MARK, {"message": MARK}, None]))
    else:
        bad["paths"] = rng.choice([{}, {"scanned": None}, {"scanned": 3}, {"scanned": MARK}, []])
    got, text = run(rng.choice([[], [BASE]]), bad)
    assert got == 2 and "not a pass" in text, (bad, got, text)
def noted(entry):
    return run([BASE], {"results": [], "errors": [{"message": MARK, **entry}], "paths": {"scanned": ["a"]}})
for level in ["warn", "info"]:
    for kind in parsed:
        got, text = noted({"level": level, "type": kind, "path": "bad.py"})
        assert got == 0 and "not fully checked  bad.py" in text, (kind, got, text)
    unchecked = [{"type": kind, "path": "a"} for kind in others]
    unchecked += [{"path": "a"}] + [{"type": kind, **path} for kind in parsed for path in ({}, {"path": None}, {"path": 7})]
    for entry in unchecked:
        got, text = noted({"level": level, **entry})
        assert got == 2 and "could not check a file or run a rule" in text, (entry, got, text)
got, text = run([BASE], report(1), slow=True)
assert got == 2 and "over the time limit" in text, (got, text)
assert state["sent"][-2:] == [rs.signal.SIGINT, rs.signal.SIGKILL], state
assert len(state["waits"]) == 2 and sum(state["waits"]) <= 540 and state["waits"][1] >= 5, state
for value, most in [(None, 530), ("5", 5), ("9999", 530), ("inf", 530), ("nan", 530)]:
    rs.os.environ.update({"ARMATURE_SEMGREP_TIMEOUT": value} if value else {})
    assert run([], report())[0] in (0, 1) and most - 2 < state["waits"][0] <= most, (value, state)
rs.os.environ.pop("ARMATURE_SEMGREP_TIMEOUT", None)
got, text = run([BASE], report(1), slow="twice")
assert got == 2 and state["sent"][-2:] == [rs.signal.SIGINT, rs.signal.SIGKILL], (got, text, state)
top = tempfile.mkdtemp()
rs.os.makedirs(top + "/.github/semgrep")
open(top + "/.github/semgrep/a.yml", "w").close()
rs.repo_top = lambda: top
kinds = ["passes", "fails", "no check", "no annotation"]
for case in range(3000):
    rules = [(f".github/semgrep/{rng.choice('ab')}.yml", f"r{rng.randrange(8)}", rng.choice([None] * 15 + ["join"]),
              rng.choice(kinds[:1] * 6 + kinds)) for _ in range(rng.randrange(1, 5))]
    checks = {}
    for file, rule, _, kind in rules:
        if kind != "no check":
            checks.setdefault(file, {"checks": {}})["checks"][rule] = {
                "passed": kind != "fails", "matches": {MARK: {"expected_lines": [] if kind == "no annotation" else [2]}}}
    bare = [".github/semgrep/c.yml"] if rng.random() < 0.1 else []
    errors = [{"filename": "a.yml", "error": MARK}] if rng.random() < 0.1 else []
    code = rng.choice([0] * 8 + [1, 2, 7])
    state["--test"] = json.dumps({"results": checks, "config_missing_tests": bare, "config_with_errors": errors}).encode()
    state["list"] = json.dumps([[file, "github.semgrep." + rule, rule, mode] for file, rule, mode, _ in rules]).encode()
    argv, found, scanned = rng.choice([[], [BASE]]), report(), rng.choice([0] * 4 + [1, 2])
    repeated = len({rule for _, rule, _, _ in rules}) < len(rules)
    bad = bool(bare or errors or code or repeated) or any(mode or kind != "passes" for _, _, mode, kind in rules)
    got, text = run(argv, found, scanned, tested=code)
    blocking = any(r["extra"]["severity"] not in ("INFO", "LOW", "MEDIUM", "WARNING") for r in found["results"])
    assert got == (2 if bad or scanned else int(bool(argv) and blocking)), (rules, bare, errors, code, text)
    steps = ["install", "list", "--test", "scan"]
    assert state["ran"] == steps if not bad else state["ran"] == steps[:len(state["ran"])] and "scan" not in state["ran"], (rules, state)
    given = state["given"] + state["waits"][:1]
    assert given == sorted(given, reverse=True) and given[0] <= 530, given
EOF2
seed_rng $((RANDOM + 1))
env -u ARMATURE_SEMGREP_TIMEOUT python3 -I "$R/sg.py" "${ND%/*}" "$((RANDOM + 1))"; code=$?
check "semgrep property: exit 1 only for a blocking finding on a base, 2 for any run that did not finish, and no planted text" test "$code" = 0
unset SG

check "ci.yml runs cargo-deny on bans, licences and sources, pinned" bash -c "grep -qF 'cargo-deny@0.22.3' '$W' && grep -qF 'cargo deny --locked check bans licenses sources' '$W'"
check "ci.yml security job runs the hidden unicode, gitleaks and new dependency checks" bash -c "grep -qF 'bash .github/scripts/check-hidden-unicode.sh' '$W' && grep -qF 'run: bash .github/scripts/run-gitleaks.sh' '$W' && grep -qF 'python3 .github/scripts/check-new-deps.py \"\$BASE_SHA\"' '$W'"
check "ci.yml security job checks out full history without credentials" bash -c "grep -A6 -E '^  security:' '$W' | grep -qF 'fetch-depth: 0' && grep -A7 -E '^  security:' '$W' | grep -qF 'persist-credentials: false'"
security_job=$(sed -n '/^  security:/,/^  commit-size:/p' "$W" | sed '$d')
semgrep_steps=$(cat <<'EOF2'
      - name: Semgrep, new findings block
        if: github.event_name == 'pull_request'
        timeout-minutes: 10
        env:
          BASE_SHA: ${{ github.event.pull_request.base.sha }}
        run: python3 .github/scripts/run-semgrep.py "$BASE_SHA"
      - name: Semgrep, report only
        if: github.event_name != 'pull_request'
        timeout-minutes: 10
        run: python3 .github/scripts/run-semgrep.py
EOF2
)
check "ci.yml ends the security job with the two Semgrep steps, one for pull requests and one for the rest" \
  test "$(tail -n 10 <<<"$security_job")" = "$semgrep_steps"
check "ci.yml security job never carries on after a failure, and the workflow holds no Semgrep version" \
  test "$(grep -cE 'always\(\)|continue-on-error' <<<"$security_job") $(grep -c 'semgrep==' "$W")" = "0 0"
newrepo outside; rm -rf .git; out=$(GIT_CEILING_DIRECTORIES="$R" python3 -I "$ND" HEAD 2>&1); code=$?; cd "$R" || exit 1
check "check-new-deps outside a repository says why git failed" test "$code" = 2 -a "$(grep -c 'not a git repository' <<<"$out")" = 1
check "template ships deny.toml denying unknown registries and git sources" bash -c "grep -qx 'unknown-registry = \"deny\"' '$ROOT/template/deny.toml' && grep -qx 'unknown-git = \"deny\"' '$ROOT/template/deny.toml'"
check "template ships an empty new-dependency allowlist" bash -c "! grep -vE '^(#|$)' '$ROOT/template/.github/new-dependency-allowlist.txt'"

check "guide: Semgrep blocks new high-severity findings on pull requests, not report only" bash -c \
  "grep -qE '^\| Semgrep.*\| Fails the job: on a pull request' '$ROOT/template/docs/security-checks.md' && ! grep -qF 'No (report only)' '$ROOT/template/docs/security-checks.md'"
check "guide: a file with an encoding attribute is not skipped as an image or PDF" grep -qF '`working-tree-encoding` is not skipped as an image or PDF.' "$ROOT/template/docs/security-checks.md"
SEC="$ROOT/.github/workflows/secrets.yml"; IGN="$ROOT/.gitleaksignore"; Y=$R
gitleaks_step() { awk '/^      - |^ ? ?[^ #]/ { on = 0 } /^      - name: No secrets in the git history \(gitleaks\)$/ { on = 1 } on && !/^ *(#|$)/' "$1"; }
SECRETS_EXPECTED=$(cat <<EOF2
name: Secret scan
on:
  pull_request:
  push:
    branches: [main]
permissions:
  contents: read
concurrency:
  group: \${{ github.workflow }}-\${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: \${{ github.event_name == 'pull_request' }}
jobs:
  secrets:
    runs-on: ubuntu-24.04
    timeout-minutes: 10
    steps:
$(grep -m1 -F 'uses: actions/checkout@' <<<"$security_job")
        with:
          fetch-depth: 0
          persist-credentials: false
$(gitleaks_step "$W" | sed 's,bash \.github/,bash template/.github/,')
EOF2
)
export SECRETS_EXPECTED
secrets_ok() { no_yaml_breaks "$1" && [ "$(grep -vE '^ *(#|$)' "$1")" = "$SECRETS_EXPECTED" ]; }
ignore_ok() { absent -vE '^(#.*)?$|^[0-9a-f]{40}:[^:*?]+:[a-z0-9-]+:[1-9][0-9]*$' "$1"; }
SEC_FNS=$(declare -f secrets_ok ignore_ok)

check "ci.yml gitleaks step only calls the gitleaks script" \
  test "$(gitleaks_step "$W")" = $'      - name: No secrets in the git history (gitleaks)\n        run: bash .github/scripts/run-gitleaks.sh'
check "secrets.yml calls the same gitleaks script as the template, from template/" \
  test "$(gitleaks_step "$SEC")" = "$(gitleaks_step "$W" | sed 's,bash \.github/,bash template/.github/,')"
check "secrets.yml is exactly one read-only, unskippable job over the full history, for pull requests and main" secrets_ok "$SEC"
for e in 'a skipped job=/^  secrets:$/a\    if: false' 'a step that may fail=$a\        continue-on-error: true' \
  'a path filter=/^  pull_request:$/a\    paths: [src/**]' 'write access=s/contents: read/contents: write/' \
  'a shallow checkout=/fetch-depth: 0/d' 'stored credentials=/persist-credentials: false/d' \
  'another script=s,template/\.github,.github,' 'a scan that cannot fail=$s/$/ || true/'; do
  check "secrets.yml check: refused with ${e%%=*}" edit_refused "$SEC_FNS" secrets_ok "$SEC" "${e#*=}"
done

check ".gitleaksignore holds only comments and whole fingerprints" ignore_ok "$IGN"
check ".gitleaksignore lists something" grep -q '^[0-9a-f]' "$IGN"
for e in 'a bare path=tests/fixtures/secret-verdicts.txt' 'a bare rule=private-key' \
  'a fingerprint without a commit=tests/fixtures/secret-verdicts.txt:private-key:32' \
  'a short commit=6940212:tests/fixtures/secret-verdicts.txt:private-key:32'; do
  check ".gitleaksignore check: refused with ${e%%=*}" edit_refused "$SEC_FNS" ignore_ok "$IGN" "\$a${e#*=}"
done
check "no gitleaks config file, which could allow a path or a rule" test ! -e "$ROOT/.gitleaks.toml"
export GL="$R/gl"; mkdir -p "$GL/bin" "$GL/none"
printf '#!/bin/sh\necho "go $*" >> "$GL/log"; [ "$GL_GO" = 0 ] || exit 3; mkdir -p "$GOBIN" && cp "$GL/gitleaks" "$GOBIN/gitleaks"\n' > "$GL/bin/go"
printf '#!/bin/sh\necho "gitleaks $*" >> "$GL/log"; exit "$GL_EXIT"\n' > "$GL/gitleaks"; chmod +x "$GL/bin/go" "$GL/gitleaks"
export GL_WANT=$'go install github.com/zricethezav/gitleaks/v8@v8.30.1\ngitleaks git --no-banner --redact --ignore-gitleaks-allow .'
gl_run() { rm -rf "$GL/tmp" "$GL/log"; PATH="$GL/bin:$PATH" RUNNER_TEMP="$GL/tmp" GL_EXIT=$2 GL_GO=${3:-0} bash "$1" >"$GL/out" 2>&1; }
gitleaks_ok() { gl_run "$1" 0 && [ "$(cat "$GL/log")" = "$GL_WANT" ] || return 1; gl_run "$1" 1; [ $? -eq 1 ]; }
RG="$ROOT/template/.github/scripts/run-gitleaks.sh"; GL_FNS=$(declare -f gl_run gitleaks_ok)
check "run-gitleaks: installs the pinned version, scans the history with values hidden and allow comments ignored, and keeps the exit status" gitleaks_ok "$RG"
for e in 'another version=s/@v8\.30\.1/@v8.30.0/' 'allow comments honoured=s/ --ignore-gitleaks-allow//' \
  'values shown=s/ --redact//' 'a scan that cannot fail=$s/$/ || true/'; do
  check "run-gitleaks check: refused with ${e%%=*}" edit_refused "$GL_FNS" gitleaks_ok "$RG" "${e#*=}"
done
gl_run "$RG" 0 1; code=$?
check "run-gitleaks: a failed install fails, and nothing is scanned" test "$code" != 0 -a "$(grep -c '^gitleaks ' "$GL/log")" = 0
out=$(PATH="$GL/none" "$BASH" "$RG" 2>&1); code=$?
check "run-gitleaks: without Go it fails and says why" test "$code:$out" = '1:Go is not on this runner; gitleaks cannot be installed.'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
