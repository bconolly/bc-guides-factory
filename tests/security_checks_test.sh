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
reports() { local out code; out=$(bash "$HU" "${@:3}" 2>/dev/null); code=$?; [ "$code" = "$1" ] && [ "$out" = "$2" ]; }
passes() { reports 0 '' "$@"; }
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
check "hidden breaks: a PDF is still scanned for the other characters" reports 1 "$f:2:1: U+200B ZERO WIDTH SPACE" "$f"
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
check "hidden breaks: tracked names with spaces and newlines are scanned" reports 1 ".github/a b.sh:1:2: ${break_names[0]}"$'\n'".github/c"$'\n'"d.sh:1:2: ${break_names[0]}"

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
check "hidden breaks property: one inserted break is reported at its line and column" bash -c '[ "$(bash "$1" "${@:3}" 2>/dev/null | LC_ALL=C sort)" = "$(LC_ALL=C sort <<<"$2")" ]' _ "$HU" "$(printf '%s\n' "${want[@]}")" "${dirty[@]}"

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
check "new deps: skips path, workspace and git dependencies and unchanged ones" bash -c "! grep -qE 'local|npm:w|npm:g\\b|serde|react' <<<\"\$1\"" _ "$out"
mkdir -p .github && printf '\043 reviewed\ncargo:real-crate  \043 checked by hand\nnpm:ghost\n' > .github/new-dependency-allowlist.txt
check "new deps: the allowlist clears flagged packages" [ "$(rc python3 -I "$ND" "$BASE")" = 0 ]
check "new deps: a shorter minimum age passes the new crate" bash -c "rm .github/new-dependency-allowlist.txt; printf 'npm:ghost\n' > .github/new-dependency-allowlist.txt; python3 -I '$ND' '$BASE' --min-age-days 5 >/dev/null 2>&1"
rm -rf .github
check "new deps: no base is a usage error (exit 2)" [ "$(rc python3 -I "$ND")" = 2 ]
check "new deps: a bad option is a usage error (exit 2)" [ "$(rc python3 -I "$ND" "$BASE" --min-age-days x)" = 2 ]
check "new deps: an unknown base fails closed (exit 2)" [ "$(rc python3 -I "$ND" deadbeefdeadbeefdeadbeefdeadbeefdeadbeef)" = 2 ]
printf '[package\n' > Cargo.toml; git add -A; git commit -qm broken
check "new deps: an unparsable manifest fails closed (exit 2)" [ "$(rc python3 -I "$ND" "$BASE")" = 2 ]
unset ARMATURE_DEPS_REGISTRY_FIXTURE ARMATURE_NOW

check "ci.yml runs cargo-deny on bans, licences and sources, pinned" bash -c "grep -qF 'cargo-deny@0.22.3' '$W' && grep -qF 'cargo deny --locked check bans licenses sources' '$W'"
check "ci.yml security job runs the hidden unicode, gitleaks and new dependency checks" bash -c "grep -qF 'bash .github/scripts/check-hidden-unicode.sh' '$W' && grep -qF 'gitleaks/v8@v8.30.1' '$W' && grep -qF 'gitleaks\" git --no-banner --redact .' '$W' && grep -qF 'python3 .github/scripts/check-new-deps.py \"\$BASE_SHA\"' '$W'"
check "ci.yml security job checks out full history without credentials" bash -c "grep -A6 -E '^  security:' '$W' | grep -qF 'fetch-depth: 0' && grep -A7 -E '^  security:' '$W' | grep -qF 'persist-credentials: false'"
check "ci.yml Semgrep is pinned, report only, with metrics off" bash -c "grep -B2 -F 'semgrep==1.189.0' '$W' | grep -qF 'continue-on-error: true' && grep -qF -- '--metrics=off' '$W'"
check "template ships deny.toml denying unknown registries and git sources" bash -c "grep -qx 'unknown-registry = \"deny\"' '$ROOT/template/deny.toml' && grep -qx 'unknown-git = \"deny\"' '$ROOT/template/deny.toml'"
check "template ships an empty new-dependency allowlist" bash -c "! grep -vE '^(#|$)' '$ROOT/template/.github/new-dependency-allowlist.txt'"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
