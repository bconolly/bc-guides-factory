#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PAT="$ROOT/template/.github/scripts/check-patterns.sh"
CHK="$ROOT/capabilities/autonomous/check.sh"
GS="$ROOT/capabilities/_lib/git-safe.sh"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
. "$ROOT/tests/_seed.sh" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
OLD_TEST_PATH_RE='(^|/)(tests?|__tests__|specs?)/|(^|/)test_[^/]*$|_tests?\.[^/]*$|\.(test|spec)\.[^/]*$'
NAMES=(PROTECTED SKIP SKIPJS SHOULD_PANIC TESTMARK MARK ASSERT TEST_PATH_RE)

load() { [ -f "$PAT" ] && source "$PAT"; }
check "the patterns file exists" test -f "$PAT"
check "the patterns file holds assignments only" bash -c '[ -f "$1" ] && ! grep -qvE "^([A-Z_]+='"'"'[^'"'"']*'"'"')?$" "$1"' _ "$PAT"
check "the patterns file defines every pattern" bash -c 'source "$1" 2>/dev/null; shift; for n in "$@"; do [ -n "${!n:-}" ] || exit 1; done' _ "$PAT" "${NAMES[@]}"
check "the patterns file defines nothing else" bash -c '[ -f "$1" ] && ! grep -E "^[A-Za-z_]+=" "$1" | cut -d= -f1 | grep -vxE "$2"' _ "$PAT" "$(IFS='|'; echo "${NAMES[*]}")"
check "git-safe.sh sources the patterns file and defines none of them" bash -c 'grep -q "check-patterns.sh" "$1" && ! grep -qE "^(TEST_PATH_RE|PROTECTED)=" "$1"' _ "$GS"
check "check.sh defines none of the patterns and gets them through git-safe.sh" bash -c 'grep -q "_lib/git-safe.sh" "$1" && ! grep -qE "^($2)=" "$1"' _ "$CHK" "$(IFS='|'; echo "${NAMES[*]}")"
check "sourcing git-safe.sh alone gives TEST_PATH_RE" bash -c 'source "$1"; [ -n "${TEST_PATH_RE:-}" ]' _ "$GS"

ROOTED=(.claude/settings.json .claude/hooks/h.sh CLAUDE.md CLAUDE.local.md .mcp.json .gitmodules docs/plan/APPROVED docs/plan/plan.md docs/plan/items/FEAT-a/APPROVED docs/plan/items/FEAT-a/plan.md .github/workflows/ci.yml .github/scripts/check.sh .github/CODEOWNERS CODEOWNERS docs/CODEOWNERS REVIEW.md rust-toolchain rust-toolchain.toml .gitattributes .semgrepignore)
NESTED=()
for p in "${ROOTED[@]}"; do
  case "$p" in docs/plan/*|.github/workflows/*) ;; *) NESTED+=("sub/dir/$p") ;; esac
done
prop_protected() {
  load || return 1
  local p
  for p in "${ROOTED[@]}"; do [[ "$p" =~ $PROTECTED ]] || { echo "root not matched: $p"; return 1; }; done
  for p in "${NESTED[@]}"; do [[ "$p" =~ $PROTECTED ]] || { echo "nested not matched: $p"; return 1; }; done
  return 0
}
check "PROTECTED matches every listed path at the root and nested" prop_protected

split_alternatives() {
  local p=$1 i j c n=${#1} end depth=0 opens=(-1) bars=("")
  [ -n "$p" ] && [[ "$p" != *[$'\t\n']* ]] || return 1
  [[ x =~ $p ]] 2>/dev/null; [ $? != 2 ] || return 1
  for ((i = 0; i < n; i++)); do
    c=${p:i:1}
    case "$c" in
      \\) i=$((i + 1)); [ "$i" -lt "$n" ] || return 1 ;;
      '[')
        j=$((i + 1)); [ "${p:j:1}" != '^' ] || j=$((j + 1)); [ "${p:j:1}" != ']' ] || j=$((j + 1))
        while [ "$j" -lt "$n" ] && [ "${p:j:1}" != ']' ]; do
          case "${p:j:2}" in
            '[:'|'[.'|'[=') end="${p:j+1:1}]"; c=${p:j+2}; [[ "$c" == *"$end"* ]] || return 1; c=${c%%"$end"*}; j=$((j + ${#c} + 4)) ;;
            *) j=$((j + 1)) ;;
          esac
        done
        [ "$j" -lt "$n" ] || return 1; i=$j ;;
      '(') depth=$((depth + 1)); opens[depth]=$i; bars[depth]="" ;;
      '|') bars[depth]+=" $i" ;;
      ')')
        [ "$depth" -gt 0 ] || return 1
        print_without_each "$p" "${opens[depth]}" "$i" ${bars[depth]} || return 1
        depth=$((depth - 1)) ;;
    esac
  done
  [ "$depth" = 0 ] && print_without_each "$p" -1 "$n" ${bars[0]}
}
print_without_each() {
  local p=$1 o=$2 c=$3 j from to branch optional=0 b where=
  shift 3; b=("$o" "$@" "$c")
  if [ "$o" -ge 0 ]; then
    case "${p:c+1:1}" in '?') optional=1 ;; '*'|'{') return 1 ;; esac
    where=" in ${p:o:c-o+1} at character $((o + 1))"
  fi
  for ((j = 1; j < ${#b[@]}; j++)); do
    from=${b[j-1]}; to=${b[j]}; branch=${p:from+1:to-from-1}
    [ -n "$branch" ] || return 1
    if [ "${#b[@]}" -gt 2 ]; then
      if [ "$j" = 1 ]; then printf '%s\t%s\n' "$branch$where" "${p:0:from+1}${p:to+1}"
      else printf '%s\t%s\n' "$branch$where" "${p:0:from}${p:to}"; fi
    elif [ "$o" -lt 0 ]; then printf '%s\t\n' "$branch"
    elif [ "$optional" = 1 ]; then printf '%s\t%s\n' "$branch$where" "${p:0:o}${p:c+2}"
    fi
  done
  [ "$optional" = 0 ] || printf 'no %s at character %s\t%s\n' "${p:o:c-o+1}" "$((o + 1))" "${p:0:c+1}${p:c+2}"
}
classes_covered() {
  local pat=$1 list branch without s found bad=0 hits=()
  shift
  list=$(split_alternatives "$pat") || { echo "cannot split: $pat"; return 1; }
  for s; do [[ "$s" =~ $pat ]] && hits+=("$s"); done
  while IFS=$'\t' read -r branch without; do
    found=0
    for s in "${hits[@]}"; do
      [ -n "$without" ] && [[ "$s" =~ $without ]] 2>/dev/null
      [ $? != 1 ] || { found=1; break; }
    done
    [ "$found" = 1 ] || { echo "no sample covers: $branch"; bad=1; }
  done <<<"$list"
  [ "$bad" = 0 ] || echo "add a path to ROOTED that only this alternative matches, or remove the alternative if another already covers it"
  return $bad
}
SAMPLES=("${ROOTED[@]}" "${NESTED[@]}")
refused() { classes_covered "$@" >/dev/null; [ $? = 1 ]; }
protected_covered() { load && classes_covered "${PROTECTED:-}" "${SAMPLES[@]}"; }
check "every alternative in PROTECTED, at every depth, has a sample no other alternative covers" protected_covered

edited_refused() {
  load || return 1
  local new=${PROTECTED/"$1"/"$2"}
  [ "$new" != "$PROTECTED" ] && refused "$new" "${SAMPLES[@]}"
}
added_refused() { load && refused "$1" "${SAMPLES[@]}"; }
load
check "an added class with no sample is refused at the end of PROTECTED" added_refused "${PROTECTED:-}|(^|/)\.newthing\$"
check "an added class with no sample is refused at the start of PROTECTED" added_refused "(^|/)\.newthing\$|${PROTECTED:-}"
check "a duplicate of an existing class is refused" added_refused "${PROTECTED:-}|(^|/)REVIEW\.md\$"
check "a class covered only through another class's sample is refused" added_refused "${PROTECTED:-}|(^|/)\.github/CODEOWNERS\$"
check "an added name in the docs/plan group with no sample is refused" edited_refused '(APPROVED|' '(APPROVED|newthing|'
check "an added anchor in a shared anchor group with no sample is refused" edited_refused '(^|/)\.claude/' '(^|newthing-|/)\.claude/'
check "an added suffix beside an optional one with no sample is refused" edited_refused '(\.local)?' '(\.local|\.newthing)?'
check "an added class two groups deep with no sample is refused" edited_refused '(\.toml)?' '(\.(toml|newthing))?'
check "a group made optional with no sample for the bare form is refused" edited_refused '(APPROVED|plan\.md)' '(APPROVED|plan\.md)?'
says_what_to_do() {
  local out want
  out=$(classes_covered '^a(x|y)$' ax)
  want=$'no sample covers: y in (x|y) at character 3\nadd a path to ROOTED that only this alternative matches, or remove the alternative if another already covers it'
  [ "$out" = "$want" ] || { echo "$out"; return 1; }
}
check "an uncovered nested alternative is named with its group and position, and the fix" says_what_to_do
all_accepted() { local p; for p in "$@"; do classes_covered "$p" x.y 'a|b' '(' ')' >/dev/null || { echo "refused: $p"; return 1; }; done; }
check "brackets, escapes and classes inside brackets are split correctly" all_accepted '^x\.y$' '^a[|)(]b$' '^a\|b$' '^\($|^\)$' '^[]()|]$' '^[^]a|]$|^x\.y$' '^[[:alpha:]|]\.y$'
all_refused() { local p; for p in "$@"; do refused "$p" a ab x/a || { echo "not refused: [$p]"; return 1; }; done; }
check "a pattern that is empty, unbalanced or cannot be split is refused" all_refused '' '(' ')' 'a)' '(a' 'a(b' '[a' 'a[[:alpha:]' 'a\' '|a' 'a|' 'a||b' 'a(|b)' 'a()' 'a(b)*' 'a(b){2}' '+a'

rand_class() {
  local k=$1
  case $((RANDOM % 6)) in
    0) CLASS="^$k\$"; HITS=("$k") ;;
    1) CLASS="(^|/)$k\$"; HITS=("$k" "d/$k") ;;
    2) CLASS="^$k/(a|b\.md)\$"; HITS=("$k/a" "$k/b.md") ;;
    3) CLASS="^$k(\.(x|y))?\$"; HITS=("$k" "$k.x" "$k.y") ;;
    4) CLASS="^${k}[|)(]z\$"; HITS=("$k|z") ;;
    5) CLASS="^$k\|\(z\$"; HITS=("$k|(z") ;;
  esac
}
joined() { local IFS='|'; JOINED="$*"; }
prop_classes() (
  load || return 1
  seed_rng 20261223
  local i j k n at classes hits new extra pat name from to
  local froms=('(APPROVED|' '(^|/)\.claude/' '(\.local)?' '(\.toml)?')
  for ((i = 0; i < 15; i++)); do
    classes=(); hits=(); n=$((1 + RANDOM % 4))
    for ((j = 0; j < n; j++)); do rand_class "k${j}q$RANDOM"; classes+=("$CLASS"); hits+=("${HITS[@]}"); done
    joined "${classes[@]}"; pat=$JOINED
    classes_covered "$pat" "${hits[@]}" >/dev/null || { echo "covered pattern refused: $pat"; return 1; }
    for k in "${!hits[@]}"; do
      refused "$pat" "${hits[@]:0:k}" "${hits[@]:k+1}" || { echo "accepted without ${hits[k]}: $pat"; return 1; }
    done
    at=$((RANDOM % (n + 1))); rand_class "new$RANDOM"
    joined "${classes[@]:0:at}" "$CLASS" "${classes[@]:at}"; new=$JOINED
    refused "$new" "${hits[@]}" || { echo "class with no sample accepted: $new"; return 1; }
    classes_covered "$new" "${hits[@]}" "${HITS[@]}" >/dev/null || { echo "class with its samples refused: $new"; return 1; }
    pick "${classes[@]}"; refused "$pat|$PICK" "${hits[@]}" || { echo "duplicate accepted: $pat|$PICK"; return 1; }

    name="zz$RANDOM"
    case $((RANDOM % 6)) in
      0) new="(^|/)$name\$|$PROTECTED"; extra=("$name" "d/$name") ;;
      1) new="$PROTECTED|(^|/)$name\$"; extra=("$name" "d/$name") ;;
      *) j=$((RANDOM % ${#froms[@]})); from=${froms[j]}
         case $j in
           0) to="(APPROVED|$name|"; extra=("docs/plan/$name") ;;
           1) to="(^|$name-|/)\.claude/"; extra=("$name-.claude/x") ;;
           2) to="(\.local|\.$name)?"; extra=("CLAUDE.$name.md") ;;
           3) to="(\.(toml|$name))?"; extra=("rust-toolchain.$name") ;;
         esac
         new=${PROTECTED/"$from"/"$to"}
         [ "$new" != "$PROTECTED" ] || { echo "no place for $from"; return 1; } ;;
    esac
    refused "$new" "${SAMPLES[@]}" || { echo "added to PROTECTED with no sample, accepted: $new"; return 1; }
    classes_covered "$new" "${SAMPLES[@]}" "${extra[@]}" >/dev/null || { echo "added with samples ${extra[*]}, refused: $new"; return 1; }
  done
  return 0
)
check "property: 15 generated patterns and additions to PROTECTED are refused exactly when an alternative has no sample" prop_classes

prop_docs_free() {
  load || return 1
  local i n p seg segs=(docs plan guides notes a b adr spec deep) name names=(plan.md APPROVED REVIEW.md CLAUDE.md CLAUDE.local.md) want got
  for ((i = 0; i < 500; i++)); do
    p=docs; n=$((RANDOM % 4))
    while [ "$n" -gt 0 ]; do seg=${segs[RANDOM % ${#segs[@]}]}; p="$p/$seg"; n=$((n - 1)); done
    if [ $((RANDOM % 3)) = 0 ]; then name=${names[RANDOM % ${#names[@]}]}; else name="n$RANDOM.md"; fi
    p="$p/$name"; want=0; got=0
    case "$p" in docs/plan/plan.md|docs/plan/APPROVED|*/REVIEW.md|*/CLAUDE.md|*/CLAUDE.local.md) want=1 ;; esac
    [[ "$p" =~ $PROTECTED ]] && got=1
    [ "$got" = "$want" ] || { echo "docs path wrong: $p"; return 1; }
  done
  return 0
}
check "PROTECTED matches a generated docs path only for the plan, its approval, REVIEW.md and CLAUDE files (matching those anywhere is stricter and intended)" prop_docs_free
check "PROTECTED matches everything under .github at any depth and not docs/plan/progress.md" bash -c 'source "$1"; for p in .github/dependabot.yml .github/actions/x/action.yml .github/duplicate-allowlist.txt .github/workflows/ci.yml template/.github/workflows/ci.yml .github/scripts/x.sh; do [[ "$p" =~ $PROTECTED ]] || exit 1; done; [[ docs/plan/progress.md =~ $PROTECTED ]] && exit 1; exit 0' _ "$PAT"
check "git-safe.sh refuses explicitly when the patterns file is missing" bash -c 'd=$(mktemp -d); mkdir -p "$d/capabilities/_lib"; cp "$1" "$d/capabilities/_lib/"; out=$(bash -c "source $d/capabilities/_lib/git-safe.sh" 2>&1); rc=$?; rm -rf "$d"; [ "$rc" = 2 ] && grep -q "check-patterns.sh missing" <<<"$out"' _ "$GS"
check "PROTECTED matches only the plan and its approval under docs/plan" bash -c 'source "$1"; for p in docs/plan/APPROVED docs/plan/plan.md; do [[ "$p" =~ $PROTECTED ]] || exit 1; done; for p in docs/plan/progress.md docs/plan/deferred.md docs/plan/sub/plan.md docs/plan/APPROVED.md docs/intent.md; do [[ "$p" =~ $PROTECTED ]] && exit 1; done; exit 0' _ "$PAT"
check "PROTECTED does not match names near .semgrepignore" bash -c 'source "$1"; for p in semgrepignore sub/semgrepignore .semgrepignore.md x.semgrepignore .semgrepignore/x; do [[ "$p" =~ $PROTECTED ]] && { echo "protected: $p"; exit 1; }; done; exit 0' _ "$PAT"

prop_test_path() {
  load || return 1
  local i n p seg segs=(src tests test spec specs __tests__ lib app a_test.rs test_x.py x.test.ts y.spec.js mytests.go contest.rs latest.md) name ends=(a.rs b_test.py c.test.js d.spec.ts test_e.sh f_tests.go g.txt tests h)
  for ((i = 0; i < 500; i++)); do
    p=; n=$((RANDOM % 4))
    while [ "$n" -gt 0 ]; do seg=${segs[RANDOM % ${#segs[@]}]}; p="$p$seg/"; n=$((n - 1)); done
    p="$p${ends[RANDOM % ${#ends[@]}]}"
    local a=0 b=0
    [[ "$p" =~ $TEST_PATH_RE ]] && a=1
    [[ "$p" =~ $OLD_TEST_PATH_RE ]] && b=1
    [ "$a" = "$b" ] || { echo "differs: $p"; return 1; }
  done
  return 0
}
check "TEST_PATH_RE matches the same 500 generated paths as before" prop_test_path
check "TEST_PATH_RE is byte-equal to the previous value" bash -c 'source "$1"; [ "$TEST_PATH_RE" = "$2" ]' _ "$PAT" "$OLD_TEST_PATH_RE"

P="$W/p"; mkdir -p "$P/src"; git -C "$P" init -q -b main
git -C "$P" config user.email t@example.com; git -C "$P" config user.name t
echo x > "$P/src/a.rs"; git -C "$P" add -A; git -C "$P" commit -q -m base; BASE=$(git -C "$P" rev-parse HEAD); git -C "$P" checkout -q -b feature
fails_protected() {
  git -C "$P" reset -q --hard "$BASE"; mkdir -p "$P/$(dirname "$1")"; echo y > "$P/$1"
  git -C "$P" add -A; git -C "$P" commit -q -m c
  bash "$CHK" --project "$P" --base "$BASE" 2>&1 | grep -q '^FAIL protected-untouched'
}
for f in REVIEW.md .github/CODEOWNERS CODEOWNERS docs/CODEOWNERS .github/scripts/x.sh sub/REVIEW.md .github/dependabot.yml .github/actions/x/action.yml .github/duplicate-allowlist.txt .github/workflows/ci.yml template/.github/workflows/ci.yml .semgrepignore sub/.semgrepignore; do
  check "check.sh fails protected-untouched for a change to $f" fails_protected "$f"
done
passes_protected() { ! fails_protected "$1"; }
check "check.sh still passes protected-untouched for a docs change" passes_protected docs/notes.md

owner_covers() {
  local pat=$1 f=$2 re anchored=0 dir=0
  [[ "$pat" == /* ]] && { anchored=1; pat=${pat#/}; }
  [[ "$pat" == */ ]] && { dir=1; pat=${pat%/}; }
  [[ "$pat" == */* ]] && anchored=1
  re=$(printf '%s' "$pat" | sed -e 's/[.+^$(){}|]/\\&/g' -e 's/\*/[^\/]*/g')
  [ "$anchored" = 1 ] && re="^$re" || re="(^|/)$re"
  [ "$dir" = 1 ] && re="$re/" || re="$re(/|$)"
  [[ "$f" =~ $re ]]
}
uncovered() {
  local co=$1 f=$2 line pat
  while IFS= read -r line; do
    line=${line%%#*}; read -r pat _ <<<"$line"; [ -n "$pat" ] || continue
    owner_covers "$pat" "$f" && return 1
  done < "$co"
  return 0
}
prop_codeowners_covers() {
  load || return 1
  local co=$1 list=$2 f bad=0
  [ -f "$co" ] || { echo "missing $co"; return 1; }
  while IFS= read -r f; do
    [[ "$f" =~ $PROTECTED ]] || continue
    ! uncovered "$co" "$f" || { echo "not owned: $f"; bad=1; }
  done < "$list"
  for f in tests/x.sh test/x.sh __tests__/x.js spec/x.rb specs/x.rb src/a_test.rs src/a_tests.go src/a.test.ts src/a.spec.js test_a.py sub/test_a.py; do
    [[ "$f" =~ $TEST_PATH_RE ]] || { echo "not a test path: $f"; bad=1; continue; }
    ! uncovered "$co" "$f" || { echo "test path not owned: $f"; bad=1; }
  done
  return $bad
}
gen_id() {
  local i chars=abcXYZ019._- n=$((1 + RANDOM % 8)); ID=
  for ((i = 0; i < n; i++)); do ID+=${chars:RANDOM%${#chars}:1}; done
  case "$ID" in .|..) ID="FEAT-$ID" ;; esac
}
OTHERS=(progress.md deferred.md intent.md ux.md architecture.md security.md APPROVED.md plan.md.bak xplan.md mockups/plan.md decisions/APPROVED)
prop_item_pair() (
  load || return 1
  seed_rng 20261224
  local i f other co
  for co in template/.github/CODEOWNERS .github/CODEOWNERS; do
    grep '^/docs/plan/' "$ROOT/$co" > "$W/co-plan-${co%%/*}"
  done
  for ((i = 0; i < 300; i++)); do
    gen_id; pick "${OTHERS[@]}"; other="docs/plan/items/$ID/$PICK"
    for f in "docs/plan/items/$ID/plan.md" "docs/plan/items/$ID/APPROVED"; do
      [[ "$f" =~ $PROTECTED ]] || { echo "not protected: $f"; return 1; }
      (shopt -s nocasematch; [[ "${f^^}" =~ $PROTECTED ]]) || { echo "not protected in upper case: $f"; return 1; }
      for co in "$W"/co-plan-*; do ! uncovered "$co" "$f" || { echo "not owned: $f"; return 1; }; done
    done
    [[ "$other" =~ $PROTECTED ]] && { echo "protected: $other"; return 1; }
    for co in "$W"/co-plan-*; do uncovered "$co" "$other" || { echo "owned: $other"; return 1; }; done
  done
  return 0
)
check "property (300 cases): for a generated item id, its plan and marker are protected and owned, and its other files are neither" prop_item_pair
drift_lists() {
  local out=$1; shift
  git -C "$ROOT" ls-files template | sed 's|^template/||' > "$out/template-files"
  git -C "$ROOT" ls-files | grep -v '^template/' > "$out/root-files"
  printf '%s\n' "$@" .claude/agents/a.md .claude/skills/s/SKILL.md >> "$out/template-files"
  cat "$out/template-files" >> "$out/root-files"
}
drift_lists "$W" "${SAMPLES[@]}"
check "template CODEOWNERS covers every protected and test path in the template file list" prop_codeowners_covers "$ROOT/template/.github/CODEOWNERS" "$W/template-files"
check "this repo's CODEOWNERS covers every protected and test path in the repo file list" prop_codeowners_covers "$ROOT/.github/CODEOWNERS" "$W/root-files"
unowned_class_fails() (
  mkdir "$W/added" && drift_lists "$W/added" "${SAMPLES[@]}" .newthing || return 1
  load() { source "$PAT" && PROTECTED="$PROTECTED|(^|/)\.newthing\$"; }
  for pair in "template/.github/CODEOWNERS template-files" ".github/CODEOWNERS root-files"; do
    read -r co list <<<"$pair"
    out=$(prop_codeowners_covers "$ROOT/$co" "$W/added/$list") && return 1
    grep -qxF 'not owned: .newthing' <<<"$out" || return 1
  done
)
check "both CODEOWNERS drift checks fail for a class that has a sample and no line" unowned_class_fails
check "the template CODEOWNERS handle is a placeholder the owner replaces" bash -c 'grep -q "@your-github-handle" "$1" && grep -qi "replace" "$1"' _ "$ROOT/template/.github/CODEOWNERS"
check "this repo's CODEOWNERS names the owner and not the placeholder" bash -c 'grep -q "@bconolly" "$1" && ! grep -q "your-github-handle" "$1"' _ "$ROOT/.github/CODEOWNERS"
check "both CODEOWNERS say no review is required" bash -c 'for f in "$@"; do grep -qi "no review is required" "$f" || exit 1; done' _ "$ROOT/template/.github/CODEOWNERS" "$ROOT/.github/CODEOWNERS"
cut_owners() { grep -v "REVIEW.md" "$ROOT/template/.github/CODEOWNERS" > "$W/co-cut"; ! prop_codeowners_covers "$W/co-cut" "$W/template-files" >/dev/null; }
from_tests_dir() { (cd "$ROOT/tests" && prop_codeowners_covers "$ROOT/template/.github/CODEOWNERS" "$W/template-files" >/dev/null); }
check "the CODEOWNERS drift check passes from a directory holding files its globs would match" from_tests_dir
check "the CODEOWNERS drift check fails when a protected class has no line" cut_owners

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
