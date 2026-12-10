#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HU="$ROOT/template/.github/scripts/check-hidden-unicode.sh"
ND="$ROOT/template/.github/scripts/check-new-deps.py"
W="$ROOT/template/.github/workflows/ci.yml"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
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
