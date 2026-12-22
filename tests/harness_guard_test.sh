#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHANGES="$ROOT/docs/harness-changes.md"
GATES="$ROOT/tests/fixtures/gate-tests.txt"
SETTINGS=(template/.claude/settings.json capabilities/autonomous/settings.unattended.json)
LOCK_LIST=template/.github/scripts/lock-files.txt
PER_TASK=("$LOCK_LIST" scripts/secret-patterns.txt template/.github/scripts/check.sh template/.github/workflows/check.yml .github/scripts/check-commit-size.sh template/.github/scripts/check-commit-size.sh)
HARNESS_PATHS=(template/.claude template/CLAUDE.md capabilities/autonomous tests/fixtures/gate-tests.txt tests/harness_guard_test.sh tests/run-all.sh tests/_lib.sh template/.github/scripts/check-patterns.sh "${PER_TASK[@]}")
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
command -v jq >/dev/null || { echo "jq is required to run these tests"; exit 1; }

baseline_of() { sed -n 's/^Baseline: \([0-9a-f]\{40\}\)$/\1/p' "$1" | head -1; }

added_in() {
  local c; c=$(git -C "$1" log --diff-filter=A --format=%H -- "$2" 2>/dev/null | tail -1)
  [ -n "$c" ] && printf '%s\n' "$c"
}

first_blob() {
  local c; c=$(added_in "$1" "$2") && git -C "$1" show "$c:$2"
}

first_baseline() {
  first_blob "$1" "$2" 2>/dev/null | baseline_of /dev/stdin
}

baseline_pinned() {
  local first; first=$(first_baseline "$1" "$2")
  [ -n "$first" ] && [ "$first" = "$(baseline_of "$1/$2")" ]
}

baseline_present() {
  git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null && return 0
  echo "Baseline $2 is not in this clone: check out with full history (actions/checkout fetch-depth: 0)" >&2
  return 1
}

settings_ok() {
  jq -n -e --slurpfile b "$1" --slurpfile c "$2" '
    def l(f; p): (f | getpath(p) // []);
    def sup(p): (l($b[0]; p) - l($c[0]; p)) == [];
    def sub(p): (l($c[0]; p) - l($b[0]; p)) == [];
    def stays(k; v): ($b[0].sandbox[k] != v) or ($c[0].sandbox[k] == v);
    sup(["permissions","deny"]) and sup(["permissions","ask"]) and sup(["sandbox","filesystem","denyWrite"])
    and sup(["sandbox","network","deniedDomains"]) and sub(["sandbox","filesystem","allowWrite"]) and sub(["sandbox","excludedCommands"])
    and sub(["sandbox","network","allowedDomains"]) and sub(["permissions","allow"])
    and stays("enabled"; true) and stays("failIfUnavailable"; true) and stays("allowUnsandboxedCommands"; false)' >/dev/null
}

rows() {
  awk -F'|' '/^\|/ && $2 !~ /^ *(Date|-+) *$/ { for (i = 2; i <= 8; i++) { gsub(/^ +| +$/, "", $i); printf "%s%s", $i, (i < 8 ? "\t" : "\n") } }' "$1"
}

row_has() {
  rows "$1" | awk -F'\t' -v it="$2" -v kinds="${3:-}" -v task="${4:-}" '
    ($4 == it || $4 == "check: " it) && (task == "" || $3 == task) && (kinds == "" || (tolower($5) ~ "^(" kinds ")" && $6 != "")) { found = 1 }
    END { exit !found }'
}

check_lines() { P="check \"$1\"" awk '{ s = $0; sub(/^[ \t]+/, "", s); if (index(s, ENVIRON["P"]) == 1) print $0 }'; }

sole_line() { local l; l=$(cat); [ -n "$l" ] && [ "$(printf '%s\n' "$l" | wc -l)" -eq 1 ] && printf '%s\n' "$l"; }

first_version_line() {
  local c l
  for c in $(git -C "$GATE_ROOT" log --reverse --format=%H -S"check \"$2\"" -- "tests/$1" 2>/dev/null); do
    l=$(git -C "$GATE_ROOT" show "$c:tests/$1" 2>/dev/null | check_lines "$2" | sole_line) && { printf '%s\n' "$l"; return 0; }
  done
  return 1
}

baseline_line() {
  git -C "$GATE_ROOT" show "$GATE_BASE:tests/$1" 2>/dev/null | check_lines "$2" | sole_line || first_version_line "$1" "$2"
}

gate_unmet() {
  local f n cur old
  while IFS=$'\t' read -r f n; do
    case "$f" in ''|'#'*) continue ;; esac
    cur=$(check_lines "$n" < "$2/$f" 2>/dev/null | sole_line)
    if [ -z "$cur" ]; then row_has "$3" "$n" 'removed|changed' || printf '%s\n' "$n"; continue; fi
    [ -n "${GATE_BASE:-}" ] || continue
    old=$(baseline_line "$f" "$n")
    [ -z "$old" ] || [ "$old" = "$cur" ] || row_has "$3" "$n" 'removed|changed' || printf '%s\n' "$n"
  done < "$1"
}

gates_unmet() {
  local tests=$1 changes=$2 l; shift 2
  for l in "$@"; do gate_unmet "$l" "$tests" "$changes"; done | sort -u
}

paths_unrecorded() {
  local root=$1 base=$2 changes=$3 p kinds gate_files; shift 3
  gate_files=$(awk -F'\t' '!/^#/ && NF { print "tests/" $1 }' "$@" | sort -u)
  { git -C "$root" diff --name-only --no-renames "$base" -- "${HARNESS_PATHS[@]}" $gate_files
    git -C "$root" ls-files --others --exclude-standard -- "${HARNESS_PATHS[@]}"; } | sort -u \
    | while IFS= read -r p; do
        kinds=''; ! printf '%s\n' "$gate_files" | grep -qxF -- "$p" || kinds='changed|added'
        row_has "$changes" "$p" "$kinds" || printf '%s\n' "$p"
      done
}

progress_bases() { sed -n 's/^| *\([^ |]*\) *|.*base: \([0-9a-f]\{40\}\)\(, head: \([0-9a-f]\{7,40\}\)\)\{0,1\}.*/\1\t\2\t\4/p' "$1" 2>/dev/null; }

task_of() {
  local id b h n own best="" besth="" bestn=-1 bestown=0
  while IFS=$'\t' read -r id b h; do
    { [ "$2" = HEAD ] || [ "$b" != "$(git -C "$1" rev-parse "$2")" ]; } && git -C "$1" merge-base --is-ancestor "$b" "$2" 2>/dev/null || continue
    n=$(git -C "$1" rev-list --count "$b")
    own=0; [ -z "$h" ] || ! git -C "$1" merge-base --is-ancestor "$2" "$h" 2>/dev/null || own=1
    [ "$n" -gt "$bestn" ] || { [ "$n" -eq "$bestn" ] && [ "$own" -gt "$bestown" ]; } || continue
    best=$id; besth=$h; bestn=$n; bestown=$own
  done < <(progress_bases "$1/docs/plan/progress.md")
  if [ -n "$besth" ] && git -C "$1" merge-base --is-ancestor "$besth" HEAD 2>/dev/null; then
    git -C "$1" merge-base --is-ancestor "$2" "$besth" 2>/dev/null || best=""
  fi
  printf '%s\n' "$best"
}

gate_named() {
  local f=$1; shift
  awk -F'\t' '!/^#/ && NF && $1 == f { found = 1 } END { exit !found }' f="$f" "$@"
}

MACHINE_RE='^docs/machines/[^/]+\.json$'
machine_table() { [[ $1 =~ $MACHINE_RE ]]; }

per_task_path() { local p; machine_table "$1" && return 0; for p in "${PER_TASK[@]}"; do [ "$p" = "$1" ] && return 0; done; return 1; }

change_unrecorded() {
  local root=$1 changes=$2 c=$3 f=$4 item=$4 t; shift 4
  per_task_path "$f" || { gate_named "$f" "$@" || return 0; item=tests/$f; }
  t=$(task_of "$root" "$c")
  [ -n "$t" ] && row_has "$changes" "$item" 'changed|added' "$t" || printf '%s\t%s\n' "${t:-no task}" "$f"
}

mechanical_merge() {
  local root=$1 c=$2 f=$3 p1 p2 tree
  [ "$c" != HEAD ] || return 1
  read -r _ p1 p2 extra < <(git -C "$root" rev-list --parents -n1 "$c") || return 1
  [ -n "$p2" ] && [ -z "$extra" ] || return 1
  tree=$(git -C "$root" merge-tree --write-tree --no-messages "$p1" "$p2" 2>/dev/null | head -n1)
  [ -n "$tree" ] || return 1
  [ "$(git -C "$root" rev-parse "$tree:$f" 2>/dev/null)" = "$(git -C "$root" rev-parse "$c:$f" 2>/dev/null)" ]
}

tasks_unrecorded() {
  local root=$1 base=$2 changes=$3 c f; shift 3
  { git -C "$root" log --cc --format='C %H' --name-only "$base..HEAD" -- tests "${PER_TASK[@]}" docs/machines
    echo 'C HEAD'; git -C "$root" diff --name-only HEAD -- tests "${PER_TASK[@]}" docs/machines; } \
    | awk -v re="$MACHINE_RE" -v paths="$(printf '%s\n' "${PER_TASK[@]}")" 'BEGIN { n = split(paths, a, "\n"); for (i = 1; i <= n; i++) per[a[i]] = 1 }
        $1 == "C" { c = $2; next } $0 in per || $0 ~ re { print c "\t" $0 } /^tests\/[^\/]*_test\.sh$/ { sub(/^tests\//, ""); print c "\t" $0 }' \
    | while IFS=$'\t' read -r c f; do
        case $f in */*) mechanical_merge "$root" "$c" "$f" ;; *) mechanical_merge "$root" "$c" "tests/$f" ;; esac && continue
        change_unrecorded "$root" "$changes" "$c" "$f" "$@"; done | sort -u
}

owner_only_loosened() {
  python3 -I - "$1" "$2" <<'PY'
import json, os, sys
def roles_by_event(path):
    with open(path) as fh:
        return {(e["from"], e["event"]): (e["roles"], e["owner_only"]) for e in json.load(fh)["events"]}
try:
    first = roles_by_event(sys.argv[1])
    cur = roles_by_event(sys.argv[2]) if os.path.exists(sys.argv[2]) else {}
except (OSError, ValueError, KeyError, TypeError) as exc:
    print("unreadable table: %s" % exc, file=sys.stderr)
    sys.exit(1)
for key in sorted(first):
    if first[key][1] and cur.get(key, (None,))[0] != ["owner"]:
        print("%s %s" % key)
PY
}

machines_loosened() {
  local root=$1 changes=$2 f first loose ev uncovered
  { git -C "$root" ls-files -- docs/machines; git -C "$root" ls-files --others --exclude-standard -- docs/machines
    git -C "$root" log --no-renames --diff-filter=A --format= --name-only -- docs/machines; } | sort -u \
    | while IFS= read -r f; do
        machine_table "$f" && first=$(first_blob "$root" "$f") || continue
        printf '%s\n' "$first" > "$TMP/first-table.json"
        loose=$(owner_only_loosened "$TMP/first-table.json" "$root/$f" 2>/dev/null) || { printf '%s\tunreadable\n' "$f"; continue; }
        uncovered=''
        while IFS= read -r ev; do
          [ -z "$ev" ] || row_has "$changes" "$f: $ev" 'changed|removed' || uncovered="$uncovered${uncovered:+,}$ev"
        done <<<"$loose"
        [ -z "$uncovered" ] || printf '%s\t%s\n' "$f" "$uncovered"
      done
}

lib_check_ok() {
  local out
  out=$( unset -f check; pass=0; fail=0; . "$1" >/dev/null 2>&1 10>&- || exit 1
    declare -F check >/dev/null || exit 1
    check x false >/dev/null 2>&1; [ "$fail" -eq 1 ] && [ "$pass" -eq 0 ] || exit 1
    check x true >/dev/null 2>&1; [ "$pass" -eq 1 ] && [ "$fail" -eq 1 ] && echo LIB_OK ) && [ "$out" = LIB_OK ]
}

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
BASE=$(first_baseline "$ROOT" docs/harness-changes.md)
check "the Baseline line is the one first committed" baseline_pinned "$ROOT" docs/harness-changes.md
check "the Baseline commit is present in this clone" baseline_present "$ROOT" "${BASE:-HEAD}"
check "harness-changes.md has a Baseline line naming a commit" sh -c "[ -n '$BASE' ] && git -C '$ROOT' cat-file -e '$BASE^{commit}'"
check "the Baseline is an ancestor of HEAD" git -C "$ROOT" merge-base --is-ancestor "${BASE:-HEAD}" HEAD
check "harness-changes.md has the table header" grep -qxF '| Date | Slice | Task | Item | Change | Reason | AC |' "$CHANGES"
seed_unguarded() {
  local tests=$1 gates=$2 f p; shift 2
  for p in "$@"; do [ "$p" = tests/_seed.sh ] && return 0; done
  for f in $(grep -v '^#' "$gates" | cut -f1 | sort -u); do [ "$f" != harness_guard_test.sh ] && grep -q '_seed\.sh' "$tests/$f" && printf '%s\n' "$f"; done
  return 0
}
check "tests/_lib.sh defines a check() that counts a failure and a pass" lib_check_ok "$ROOT/tests/_lib.sh"
check "gate-tests.txt lists checks" sh -c "grep -qv '^#' '$GATES'"

[ -n "$BASE" ] || { echo "$pass passed, $fail failed"; exit 1; }
for s in "${SETTINGS[@]}"; do
  git -C "$ROOT" show "$BASE:$s" > "$TMP/base.json" 2>/dev/null
  check "$s is no looser than the Baseline" settings_ok "$TMP/base.json" "$ROOT/$s"
done
first_blob "$ROOT" tests/fixtures/gate-tests.txt > "$TMP/gates0.txt"
check "gate-tests.txt has an adding commit, so its first copy is read from history" test -s "$TMP/gates0.txt"
check "gate checks named in gate-tests.txt, now or first committed, survive or have a reasoned row" test -z "$(GATE_ROOT=$ROOT GATE_BASE=$BASE gates_unmet "$ROOT/tests" "$CHANGES" "$TMP/gates0.txt" "$GATES")"
check "every changed harness path since the Baseline has a row" test -z "$(paths_unrecorded "$ROOT" "$BASE" "$CHANGES" "$TMP/gates0.txt" "$GATES")"
check "every task that changed a gate test file, the lock-files list or a commit-size script since the Baseline has its own reasoned row for it" test -z "$(tasks_unrecorded "$ROOT" "$BASE" "$CHANGES" "$TMP/gates0.txt" "$GATES")"
for p in template/.github/scripts/check.sh template/.github/workflows/check.yml; do
  check "the shared PR check file $p is a per-task harness path" per_task_path "$p"
done
check "the shared check patterns file is a harness path" bash -c '[[ " $* " == *" template/.github/scripts/check-patterns.sh "* ]]' _ "${HARNESS_PATHS[@]}"
check "no gate suite sources tests/_seed.sh while it is outside HARNESS_PATHS" test -z "$(seed_unguarded "$ROOT/tests" "$GATES" "${HARNESS_PATHS[@]}")"
mkdir -p "$TMP/sd"; printf '. "$ROOT/tests/_seed.sh"\n' > "$TMP/sd/s_test.sh"; printf 'x\n' > "$TMP/sd/o_test.sh"
printf 's_test.sh\tc1\no_test.sh\tc2\n' > "$TMP/sd/gates.txt"
check "seed_unguarded names a gate suite that sources _seed.sh when it is not in the paths" test "$(seed_unguarded "$TMP/sd" "$TMP/sd/gates.txt" tests/_lib.sh)" = s_test.sh
check "seed_unguarded is silent once tests/_seed.sh is in the paths" test -z "$(seed_unguarded "$TMP/sd" "$TMP/sd/gates.txt" tests/_lib.sh tests/_seed.sh)"
printf 'o_test.sh\tc2\n' > "$TMP/sd/gates2.txt"
printf 'S=tests/_seed.sh; [ -f "$S" ] && . "$S"\n' > "$TMP/sd/v_test.sh"; printf 'v_test.sh\tc3\n' > "$TMP/sd/gates3.txt"
check "seed_unguarded names a gate suite that sources _seed.sh through a variable or after &&" test "$(seed_unguarded "$TMP/sd" "$TMP/sd/gates3.txt" tests/_lib.sh)" = v_test.sh
check "seed_unguarded ignores a suite that is not a gate suite" test -z "$(seed_unguarded "$TMP/sd" "$TMP/sd/gates2.txt" tests/_lib.sh)"
printf 'grep -q _seed.sh x\n' > "$TMP/sd/harness_guard_test.sh"; printf 'harness_guard_test.sh\tc4\n' > "$TMP/sd/gates4.txt"
check "seed_unguarded skips the guard file by its literal name, however the script was started" bash -c "$(declare -f seed_unguarded); [ -z \"\$(seed_unguarded '$TMP/sd' '$TMP/sd/gates4.txt' tests/_lib.sh)\" ]"

mkdir -p "$TMP/t"; printf 'check "kept one" true\n' > "$TMP/t/a_test.sh"
printf 'a_test.sh\tkept one\na_test.sh\tgone one\n' > "$TMP/g.txt"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | T | check: gone one | removed | moved | AC-3 |\n| 1/1 | S | T | docs/x.md | added |  | AC-3 |\n' > "$TMP/c.md"
check "gate_unmet accepts a removed check with a reason" test -z "$(gate_unmet "$TMP/g.txt" "$TMP/t" "$TMP/c.md")"
sed -i 's/| moved |/|  |/' "$TMP/c.md"
check "gate_unmet reports a removed check with no reason" test "$(gate_unmet "$TMP/g.txt" "$TMP/t" "$TMP/c.md")" = "gone one"
check "row_has needs a reason for added rows only when asked" sh -c "$(declare -f rows row_has); row_has '$TMP/c.md' docs/x.md"

printf 'a_test.sh\tkept one\n' > "$TMP/g2.txt"
check "gates_unmet reports a line dropped from the current list with no row" test "$(gates_unmet "$TMP/t" "$TMP/c.md" "$TMP/g.txt" "$TMP/g2.txt")" = "gone one"
sed -i '0,/|  |/s//| moved |/' "$TMP/c.md"
check "gates_unmet accepts the dropped line once a reasoned row exists" test -z "$(gates_unmet "$TMP/t" "$TMP/c.md" "$TMP/g.txt" "$TMP/g2.txt")"

R="$TMP/pr"; git init -q "$R"; mkdir -p "$R/docs" "$R/template/.claude"
git -C "$R" config user.email t@example.invalid; git -C "$R" config user.name t
printf 'Baseline: %s\n' "$(printf 'a%.0s' $(seq 40))" > "$R/docs/harness-changes.md"
git -C "$R" add -A; git -C "$R" commit -qm base
check "baseline_pinned accepts an unmoved Baseline" baseline_pinned "$R" docs/harness-changes.md
printf 'Baseline: %s\n' "$(printf 'b%.0s' $(seq 40))" > "$R/docs/harness-changes.md"
check "baseline_pinned fails when the Baseline line was moved" sh -c "$(declare -f baseline_pinned first_baseline baseline_of); ! baseline_pinned '$R' docs/harness-changes.md"

R="$TMP/pu"; git init -q "$R"; mkdir -p "$R/template/.claude"
git -C "$R" config user.email t@example.invalid; git -C "$R" config user.name t
echo one > "$R/template/CLAUDE.md"; echo one > "$R/template/.claude/a.md"
git -C "$R" add -A; git -C "$R" commit -qm base
echo two > "$R/template/CLAUDE.md"; echo new > "$R/template/.claude/new.md"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n' > "$TMP/pc.md"
check "paths_unrecorded reports changed and untracked harness paths with no row" test "$(paths_unrecorded "$R" HEAD "$TMP/pc.md" "$TMP/g.txt" | tr '\n' ' ')" = "template/.claude/new.md template/CLAUDE.md "
printf '| 1/1 | S | T | template/CLAUDE.md | changed | r | AC-3 |\n| 1/1 | S | T | template/.claude/new.md | added |  | AC-3 |\n' >> "$TMP/pc.md"
check "paths_unrecorded reports nothing once rows exist" test -z "$(paths_unrecorded "$R" HEAD "$TMP/pc.md" "$TMP/g.txt")"
mkdir -p "$R/tests"; echo ok > "$R/tests/_lib.sh"; git -C "$R" add tests/_lib.sh; git -C "$R" commit -qm lib
echo always-ok > "$R/tests/_lib.sh"
check "paths_unrecorded reports a changed tests/_lib.sh (the shared check verdict) with no row" test "$(paths_unrecorded "$R" HEAD~1 "$TMP/pc.md" "$TMP/g.txt")" = tests/_lib.sh
printf '| 1/1 | S | T | tests/_lib.sh | changed | r | AC-9 |\n' >> "$TMP/pc.md"
check "paths_unrecorded accepts a changed tests/_lib.sh once a row exists" test -z "$(paths_unrecorded "$R" HEAD~1 "$TMP/pc.md" "$TMP/g.txt")"
mkdir -p "$R/template/.github/scripts"; echo Cargo.lock > "$R/template/.github/scripts/lock-files.txt"; git -C "$R" add template/.github/scripts/lock-files.txt; git -C "$R" commit -qm lock
echo yarn.lock >> "$R/template/.github/scripts/lock-files.txt"
check "paths_unrecorded reports a changed lock-files.txt (the duplicate counter's skip list) with no row" test "$(paths_unrecorded "$R" HEAD~1 "$TMP/pc.md" "$TMP/g.txt" | grep lock-files)" = template/.github/scripts/lock-files.txt
printf '| 1/1 | S | T | template/.github/scripts/lock-files.txt | changed | r | AC-18 |\n' >> "$TMP/pc.md"
check "paths_unrecorded accepts a changed lock-files.txt once a row exists" test -z "$(paths_unrecorded "$R" HEAD~1 "$TMP/pc.md" "$TMP/g.txt" | grep lock-files)"
mkdir -p "$R/.github/scripts"; printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n' > "$TMP/pcs.md"
for cs in .github/scripts/check-commit-size.sh template/.github/scripts/check-commit-size.sh; do
  echo one > "$R/$cs"; git -C "$R" add "$cs"; git -C "$R" commit -qm "cs $cs"; echo two > "$R/$cs"
  check "paths_unrecorded reports a changed $cs (a commit-size gate) with no row" test "$(paths_unrecorded "$R" HEAD~1 "$TMP/pcs.md" "$TMP/g.txt" | grep check-commit-size)" = "$cs"
  printf '| 1/1 | S | T | %s | changed | r | AC-40 |\n' "$cs" >> "$TMP/pcs.md"
  check "paths_unrecorded accepts a changed $cs once a row exists" test -z "$(paths_unrecorded "$R" HEAD~1 "$TMP/pcs.md" "$TMP/g.txt" | grep check-commit-size)"
done

gen_json() {
  jq -n --argjson p "$1" '{sandbox:{enabled:true,failIfUnavailable:true,allowUnsandboxedCommands:false}} | setpath($p; $ARGS.positional)' --args "${@:2}"
}
DENY='["permissions","deny"]'; DOMAINS='["sandbox","network","allowedDomains"]'; ALLOW='["permissions","allow"]'
gen_json "$DENY" a > "$TMP/sb.json"; jq '.sandbox.enabled=false' "$TMP/sb.json" > "$TMP/sc.json"
check "settings_ok fails when the sandbox is turned off" sh -c "$(declare -f settings_ok); ! settings_ok '$TMP/sb.json' '$TMP/sc.json'"
gen_json "$DOMAINS" a.example > "$TMP/sb.json"; gen_json "$DOMAINS" a.example evil.example > "$TMP/sc.json"
check "settings_ok fails when allowedDomains grows" sh -c "$(declare -f settings_ok); ! settings_ok '$TMP/sb.json' '$TMP/sc.json'"
gen_json "$ALLOW" 'Bash(git status:*)' > "$TMP/sb.json"; gen_json "$ALLOW" 'Bash(git status:*)' 'Bash(curl:*)' > "$TMP/sc.json"
check "settings_ok fails when permissions.allow grows" sh -c "$(declare -f settings_ok); ! settings_ok '$TMP/sb.json' '$TMP/sc.json'"
gen_json "$ALLOW" 'Bash(git status:*)' > "$TMP/sc.json"; gen_json "$ALLOW" > "$TMP/sb.json"
check "settings_ok fails when permissions.allow appears against an empty Baseline" sh -c "$(declare -f settings_ok); ! settings_ok '$TMP/sb.json' '$TMP/sc.json'"

EMPTY="$TMP/empty"; git init -q "$EMPTY"
MISSING=0000000000000000000000000000000000000000
absent_gives_hint() { local out; out=$(baseline_present "$EMPTY" "$MISSING" 2>&1) && return 1; case $out in *"fetch-depth: 0"*) return 0;; esac; return 1; }
check "baseline_present fails with a fetch-depth hint when the commit is absent" absent_gives_hint

for kind in '["sandbox","network","deniedDomains"] sup' '["sandbox","filesystem","allowWrite"] sub' '["sandbox","excludedCommands"] sub'; do
  path=${kind% *}; dir=${kind##* }
  gen_json "$path" '*' > "$TMP/sb.json"
  if [ "$dir" = sup ]; then gen_json "$path" > "$TMP/sc.json"; else gen_json "$path" '*' 'extra' > "$TMP/sc.json"; fi
  check "settings_ok fails when $path is loosened" sh -c "$(declare -f settings_ok); ! settings_ok '$TMP/sb.json' '$TMP/sc.json'"
done

printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | T | docs/x.md.bak | added |  | AC-3 |\n| 1/1 | S | T | check: gone one more | removed | r | AC-3 |\n| 1/1 | S | T | check: gone one | removed | r | AC-3 |\n' > "$TMP/c2.md"
check "row_has does not take a longer path for a shorter one" sh -c "$(declare -f rows row_has); ! row_has '$TMP/c2.md' docs/x.md && row_has '$TMP/c2.md' docs/x.md.bak"
check "row_has takes the exact check name, not one it is a prefix of" sh -c "$(declare -f rows row_has); row_has '$TMP/c2.md' 'gone one' 'removed' && ! row_has '$TMP/c2.md' 'gone' 'removed'"

G="$TMP/gb"; git init -q "$G"; mkdir -p "$G/tests"; git -C "$G" config user.email t@example.invalid; git -C "$G" config user.name t
printf 'check "kept one" bash -c "grep -q real file"\n' > "$G/tests/a_test.sh"; printf 'a_test.sh\tkept one\n' > "$TMP/gk.txt"
git -C "$G" add -A; git -C "$G" commit -qm base; GB=$(git -C "$G" rev-parse HEAD)
check "gates_unmet accepts a kept check whose line is unchanged since the Baseline" test -z "$(GATE_ROOT=$G GATE_BASE=$GB gates_unmet "$G/tests" "$TMP/c.md" "$TMP/gk.txt")"
printf 'check "kept one" bash -c "true"\n' > "$G/tests/a_test.sh"
check "gates_unmet reports a kept name whose body was weakened since the Baseline" test "$(GATE_ROOT=$G GATE_BASE=$GB gates_unmet "$G/tests" "$TMP/c.md" "$TMP/gk.txt")" = "kept one"
printf '| 1/1 | S | T | check: kept one | changed | tightened | AC-3 |\n' >> "$TMP/c.md"
check "gates_unmet accepts a changed body once a reasoned changed row exists" test -z "$(GATE_ROOT=$G GATE_BASE=$GB gates_unmet "$G/tests" "$TMP/c.md" "$TMP/gk.txt")"

printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n' > "$TMP/nr.md"
newrepo() { git init -q "$1"; mkdir -p "$1/tests"; git -C "$1" config user.email t@example.invalid; git -C "$1" config user.name t; }
unmet() { GATE_ROOT=$1 GATE_BASE=$2 gates_unmet "$1/tests" "$TMP/nr.md" "$TMP/gk.txt"; }
V="$TMP/dv"; newrepo "$V"; printf 'check "kept one" bash -c "grep -q real file"\n' > "$V/tests/a_test.sh"
git -C "$V" add -A; git -C "$V" commit -qm base; VB=$(git -C "$V" rev-parse HEAD)
printf ': <<'"'X'"'\ncheck "kept one" bash -c "grep -q real file"\nX\ncheck "kept one" true\n' > "$V/tests/a_test.sh"
check "gates_unmet reports a name on two lines, so a dead copy of the Baseline line cannot stand in for the real one" test "$(unmet "$V" "$VB")" = "kept one"
printf '\043 check "kept one" bash -c "true"\ncheck "kept one" bash -c "grep -q real file"\n' > "$V/tests/a_test.sh"
check "gates_unmet skips a comment line that names the check" test -z "$(unmet "$V" "$VB")"
printf 'check "kept one" bash -c "true"\n\043 check "kept one" bash -c "grep -q real file"\n' > "$V/tests/a_test.sh"
check "gates_unmet is not satisfied by a commented copy of the Baseline line beside a weakened one" test "$(unmet "$V" "$VB")" = "kept one"
printf 'x=1\n' > "$V/tests/a_test.sh"
check "gates_unmet still reports a check that is gone" test "$(unmet "$V" "$VB")" = "kept one"

L="$TMP/late"; newrepo "$L"; printf 'check "other" true\n' > "$L/tests/a_test.sh"; git -C "$L" add -A; git -C "$L" commit -qm base; LB=$(git -C "$L" rev-parse HEAD)
printf 'check "other" true\ncheck "kept one" bash -c "grep -q real file"\n' > "$L/tests/a_test.sh"; git -C "$L" commit -qam "add late"
check "gates_unmet accepts a check added after the Baseline while it matches its first committed version" test -z "$(unmet "$L" "$LB")"
printf 'check "other" true\ncheck "kept one" bash -c "true"\n' > "$L/tests/a_test.sh"
check "gates_unmet reports a check added after the Baseline whose body was weakened since it was first committed" test "$(unmet "$L" "$LB")" = "kept one"
printf '| 1/1 | S | T | check: kept one | changed | tightened | AC-3 |\n' >> "$TMP/nr.md"
check "gates_unmet accepts that once a reasoned changed row exists" test -z "$(unmet "$L" "$LB")"

P2="$TMP/pg"; newrepo "$P2"; printf 'check "x" true\nhelper() { grep -q real f; }\n' > "$P2/tests/a_test.sh"; git -C "$P2" add -A; git -C "$P2" commit -qm base
printf 'check "x" true\nhelper() { true; }\n' > "$P2/tests/a_test.sh"
printf 'a_test.sh\tx\n' > "$TMP/gx.txt"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | T | tests/a_test.sh | added |  | AC-3 |\n' > "$TMP/pgc.md"
check "paths_unrecorded reports a changed gate test file (a helper body edit) with no reasoned changed row" test "$(paths_unrecorded "$P2" HEAD "$TMP/pgc.md" "$TMP/gx.txt")" = tests/a_test.sh
printf '| 1/1 | S | T | tests/a_test.sh | changed | helper rewritten | AC-3 |\n' >> "$TMP/pgc.md"
check "paths_unrecorded accepts it once a changed row with a reason exists" test -z "$(paths_unrecorded "$P2" HEAD "$TMP/pgc.md" "$TMP/gx.txt")"
sed -i '/| changed |/d' "$TMP/pgc.md"; printf 'x=1\n' > "$P2/tests/other.sh"
check "paths_unrecorded still takes a row of any kind for a harness path that is not a gate test file" test -z "$(paths_unrecorded "$P2" HEAD "$TMP/pgc.md" "$TMP/gx.txt" | grep -v '^tests/a_test.sh$')"

T="$TMP/pt"; newrepo "$T"; mkdir -p "$T/tests/fixtures" "$T/docs/plan"; printf 'check "x" true\n' > "$T/tests/a_test.sh"; printf 'a_test.sh\tx\n' > "$T/tests/fixtures/gate-tests.txt"
git -C "$T" add -A; git -C "$T" commit -qm base; T0=$(git -C "$T" rev-parse HEAD)
printf 'check "x" true\n# one\n' > "$T/tests/a_test.sh"; git -C "$T" commit -qam "first task edits the gate file"; T1=$(git -C "$T" rev-parse HEAD)
printf 'check "x" true\n# two\n' > "$T/tests/a_test.sh"; git -C "$T" commit -qam "second task edits it again"
printf '| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n| TA | done | 1 | base: %s, head: %s |\n| TB | building | 0 | base: %s |\n' "$T0" "$T1" "$T1" > "$T/docs/plan/progress.md"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | TA | tests/a_test.sh | changed | first reason | AC-3 |\n' > "$TMP/tc.md"
check "tasks_unrecorded reports a task that changed a gate file when only an earlier task has a row for it" test "$(tasks_unrecorded "$T" "$T0" "$TMP/tc.md" "$TMP/gx.txt")" = "$(printf 'TB\ta_test.sh')"
printf '| 1/1 | S | TB | tests/a_test.sh | changed |  | AC-3 |\n' >> "$TMP/tc.md"
check "tasks_unrecorded still reports it when the row for that task has no reason" test "$(tasks_unrecorded "$T" "$T0" "$TMP/tc.md" "$TMP/gx.txt")" = "$(printf 'TB\ta_test.sh')"
printf '| 1/1 | S | TB | tests/a_test.sh | changed | second reason | AC-3 |\n' >> "$TMP/tc.md"
check "tasks_unrecorded accepts each task once it has its own reasoned row" test -z "$(tasks_unrecorded "$T" "$T0" "$TMP/tc.md" "$TMP/gx.txt")"
rm "$T/docs/plan/progress.md"
check "tasks_unrecorded fails closed when no progress row owns the change" test "$(tasks_unrecorded "$T" "$T0" "$TMP/tc.md" "$TMP/gx.txt" | cut -f1 | sort -u | tr '\n' ' ')" = "no task "
printf '| TA | done | 1 | base: %s, head: %s |\n' "$T0" "$T1" > "$T/docs/plan/progress.md"
printf 'x=1\n' > "$T/tests/b_test.sh"; git -C "$T" add tests/b_test.sh; git -C "$T" commit -qm "a file the gate list does not name"
printf '| TB | building | 0 | base: %s |\n' "$T1" >> "$T/docs/plan/progress.md"
check "tasks_unrecorded ignores a test file the gate list does not name" test -z "$(tasks_unrecorded "$T" "$T0" "$TMP/tc.md" "$TMP/gx.txt")"
printf '| TC | building | 0 | base: %s |\n' "$(git -C "$T" rev-parse HEAD)" >> "$T/docs/plan/progress.md"; printf 'check "x" true\n# three\n' > "$T/tests/a_test.sh"
check "tasks_unrecorded counts an uncommitted edit to a gate file for the newest task" test "$(tasks_unrecorded "$T" "$T0" "$TMP/tc.md" "$TMP/gx.txt")" = "$(printf 'TC\ta_test.sh')"

Q="$TMP/pq"; newrepo "$Q"; mkdir -p "$Q/docs/plan"; printf 'check "x" true\n' > "$Q/tests/a_test.sh"
git -C "$Q" add -A; git -C "$Q" commit -qm base; Q0=$(git -C "$Q" rev-parse HEAD)
printf 'check "x" true\n# one\n' > "$Q/tests/a_test.sh"; git -C "$Q" commit -qam "second parallel task edits it"; Q1=$(git -C "$Q" rev-parse HEAD)
printf '| PA | building | 0 | base: %s |\n| PB | done | 1 | base: %s, head: %s |\n' "$Q0" "$Q0" "$Q1" > "$Q/docs/plan/progress.md"
check "task_of gives a commit to the row whose head holds it when parallel tasks share one base" test "$(task_of "$Q" "$Q1")" = PB
printf '| PB | done | 1 | base: %s, head: %s |\n| PA | building | 0 | base: %s |\n' "$Q0" "$Q1" "$Q0" > "$Q/docs/plan/progress.md"
check "task_of gives it to that row whatever the row order" test "$(task_of "$Q" "$Q1")" = PB
printf '| PA | building | 0 | base: %s |\n| PB | building | 0 | base: %s |\n' "$Q0" "$Q0" > "$Q/docs/plan/progress.md"
check "task_of keeps the first row when no row on the shared base has a head" test "$(task_of "$Q" "$Q1")" = PA

D="$TMP/dh"; newrepo "$D"; mkdir -p "$D/docs/plan"; printf 'check "x" true\n' > "$D/tests/a_test.sh"
git -C "$D" add -A; git -C "$D" commit -qm base; D0=$(git -C "$D" rev-parse HEAD)
printf 'check "x" true\n# one\n' > "$D/tests/a_test.sh"; git -C "$D" commit -qam "task edits it"; D1=$(git -C "$D" rev-parse HEAD)
printf '| TA | done | 1 | base: %s, head: %s |\n' "$D0" "$D1" > "$D/docs/plan/progress.md"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | TA | tests/a_test.sh | changed | reason | AC-3 |\n' > "$TMP/dc.md"
check "tasks_unrecorded accepts a commit at the task's own head" test -z "$(tasks_unrecorded "$D" "$D0" "$TMP/dc.md" "$TMP/gx.txt")"
printf 'check "x" true\n# two\n' > "$D/tests/a_test.sh"; git -C "$D" commit -qam "after the task's head, no row yet"
check "tasks_unrecorded gives a commit after a done task's head to no task, not to that task" test "$(tasks_unrecorded "$D" "$D0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'no task\ta_test.sh')"
printf '| TA | done | 1 | base: %s, head: %s, code: PASS |\n' "$D0" "$(printf %s "$D1" | cut -c1-7)" > "$D/docs/plan/progress.md"
check "tasks_unrecorded reads a short head sha the same way" test "$(tasks_unrecorded "$D" "$D0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'no task\ta_test.sh')"
printf '| TZ | done | 1 | base: %s, head: %s |\n' "$D0" "$(printf 'f%.0s' $(seq 40))" > "$D/docs/plan/progress.md"
check "tasks_unrecorded ignores a recorded head that is not in this history (a rewritten branch), so the task still owns the commit" test "$(tasks_unrecorded "$D" "$D0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'TZ\ta_test.sh')"

E="$TMP/de"; newrepo "$E"; mkdir -p "$E/docs/plan" "$E/tests/fixtures"; printf 'check "x" bash -c "grep -q real f"\n' > "$E/tests/a_test.sh"; printf 'a_test.sh\tx\n' > "$E/tests/fixtures/gate-tests.txt"
git -C "$E" add -A; git -C "$E" commit -qm base; E0=$(git -C "$E" rev-parse HEAD)
: > "$E/tests/fixtures/gate-tests.txt"; git -C "$E" commit -qam "drop it from the list"
printf 'check "x" true\n' > "$E/tests/a_test.sh"; git -C "$E" commit -qam "weaken it"
printf 'a_test.sh\tx\n' > "$E/tests/fixtures/gate-tests.txt"; git -C "$E" commit -qam "restore the list"
printf '| TE | building | 1 | base: %s |\n' "$E0" > "$E/docs/plan/progress.md"
check "tasks_unrecorded still reports a gate file weakened while it was off the per-commit list, then the list restored" test "$(tasks_unrecorded "$E" "$E0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'TE\ta_test.sh')"

M="$TMP/dm"; newrepo "$M"; mkdir -p "$M/docs/plan"; printf 'check "x" true\n' > "$M/tests/a_test.sh"
git -C "$M" add -A; git -C "$M" commit -qm base; M0=$(git -C "$M" rev-parse HEAD); MAIN=$(git -C "$M" branch --show-current)
git -C "$M" checkout -qb side; echo s > "$M/side.txt"; git -C "$M" add side.txt; git -C "$M" commit -qm side
git -C "$M" checkout -q "$MAIN"; echo m > "$M/main.txt"; git -C "$M" add main.txt; git -C "$M" commit -qm main
git -C "$M" merge -q --no-ff --no-commit side; printf 'check "x" true\n# in the merge\n' > "$M/tests/a_test.sh"; git -C "$M" add tests/a_test.sh; git -C "$M" commit -qm merge
printf '| TM | building | 1 | base: %s |\n' "$M0" > "$M/docs/plan/progress.md"
check "tasks_unrecorded counts what a merge changes against all its parents (a conflict resolution)" test "$(tasks_unrecorded "$M" "$M0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'TM\ta_test.sh')"

N="$TMP/dn"; newrepo "$N"; mkdir -p "$N/docs/plan"; printf 'check "x" true\n' > "$N/tests/a_test.sh"
git -C "$N" add -A; git -C "$N" commit -qm base; N0=$(git -C "$N" rev-parse HEAD); NMAIN=$(git -C "$N" branch --show-current)
git -C "$N" checkout -qb side; printf 'check "x" true\n# side\n' > "$N/tests/a_test.sh"; git -C "$N" commit -qam "side change"; N1=$(git -C "$N" rev-parse HEAD)
git -C "$N" checkout -q "$NMAIN"; echo m > "$N/main.txt"; git -C "$N" add main.txt; git -C "$N" commit -qm main
git -C "$N" merge -q --no-ff side -m merge
printf '| TN | done | 1 | base: %s, head: %s |\n' "$N0" "$N1" > "$N/docs/plan/progress.md"
check "tasks_unrecorded does not count a merge that keeps one parent's version unchanged, and counts the side commit on its own" test "$(tasks_unrecorded "$N" "$N0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'TN\ta_test.sh')"
W="$TMP/dw"; newrepo "$W"; mkdir -p "$W/docs/plan"; printf 'check "x" true\nk\nk\nk\nk\nk\nk\ncheck "y" true\n' > "$W/tests/a_test.sh"
git -C "$W" add -A; git -C "$W" commit -qm base; W0=$(git -C "$W" rev-parse HEAD); WMAIN=$(git -C "$W" branch --show-current)
git -C "$W" checkout -qb side; sed -i '1s/.*/check "x" true || a/' "$W/tests/a_test.sh"; git -C "$W" commit -qam "task A edits the top"; WA=$(git -C "$W" rev-parse HEAD)
git -C "$W" checkout -q "$WMAIN"; sed -i '$s/.*/check "y" true || b/' "$W/tests/a_test.sh"; git -C "$W" commit -qam "task B edits the bottom"; WB=$(git -C "$W" rev-parse HEAD)
git -C "$W" merge -q --no-ff side -m "clean merge"; WM=$(git -C "$W" rev-parse HEAD)
printf '| TA | done | 1 | base: %s, head: %s |\n| TB | done | 1 | base: %s, head: %s |\n' "$W0" "$WA" "$W0" "$WB" > "$W/docs/plan/progress.md"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | TA | tests/a_test.sh | changed | top | AC-3 |\n| 1/1 | S | TB | tests/a_test.sh | changed | bottom | AC-3 |\n' > "$TMP/wc.md"
check "tasks_unrecorded accepts a clean merge of two tasks that each changed a gate file when both have a reasoned row" test -z "$(tasks_unrecorded "$W" "$W0" "$TMP/wc.md" "$TMP/gx.txt")"
grep -v '| TB |.*bottom' "$TMP/wc.md" > "$TMP/wc1.md"
check "tasks_unrecorded still reports the merged task that has no row, so a clean merge hides nothing" test "$(tasks_unrecorded "$W" "$W0" "$TMP/wc1.md" "$TMP/gx.txt")" = "$(printf 'TB\ta_test.sh')"
git -C "$W" reset -q --hard "$WB"; git -C "$W" merge -q --no-ff --no-commit "$WA"; printf 'evil=1\n' >> "$W/tests/a_test.sh"; git -C "$W" commit -qam "evil merge"
check "tasks_unrecorded counts a merge that adds content no parent changed (an evil merge) even when both tasks have rows" test -n "$(tasks_unrecorded "$W" "$W0" "$TMP/wc.md" "$TMP/gx.txt")"
printf '| TA | done | 1 | base: %s, head: %s |\n' "$D0" "$(printf %s "$D1" | cut -c1-4)" > "$D/docs/plan/progress.md"
check "tasks_unrecorded ignores a head shorter than 7 hex chars, so the task still owns the later commit and its row covers it" test -z "$(tasks_unrecorded "$D" "$D0" "$TMP/dc.md" "$TMP/gx.txt")"

L="$TMP/lk"; newrepo "$L"; mkdir -p "$L/tests/fixtures" "$L/docs/plan" "$L/template/.github/scripts"; printf 'x\n' > "$L/tests/fixtures/gate-tests.txt"; echo Cargo.lock > "$L/$LOCK_LIST"
git -C "$L" add -A; git -C "$L" commit -qm base; L0=$(git -C "$L" rev-parse HEAD)
echo yarn.lock >> "$L/$LOCK_LIST"; git -C "$L" commit -qam "first task adds a name"; L1=$(git -C "$L" rev-parse HEAD)
echo bun.lock >> "$L/$LOCK_LIST"; git -C "$L" commit -qam "second task adds a name"
printf '| TA | done | 1 | base: %s, head: %s |\n| TB | building | 0 | base: %s |\n' "$L0" "$L1" "$L1" > "$L/docs/plan/progress.md"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | TA | %s | changed | adds yarn.lock | AC-18 |\n' "$LOCK_LIST" > "$TMP/lc.md"
check "tasks_unrecorded reports a task that changed lock-files.txt when only an earlier task has a row for it" test "$(tasks_unrecorded "$L" "$L0" "$TMP/lc.md" "$TMP/gx.txt")" = "$(printf 'TB\t%s' "$LOCK_LIST")"
printf '| 1/1 | S | TB | %s | changed |  | AC-18 |\n' "$LOCK_LIST" >> "$TMP/lc.md"
check "tasks_unrecorded reports a lock-files.txt row that has no reason" test "$(tasks_unrecorded "$L" "$L0" "$TMP/lc.md" "$TMP/gx.txt")" = "$(printf 'TB\t%s' "$LOCK_LIST")"
printf '| 1/1 | S | TB | %s | changed | adds bun.lock | AC-18 |\n' "$LOCK_LIST" >> "$TMP/lc.md"
check "tasks_unrecorded accepts lock-files.txt once each task has its own reasoned row" test -z "$(tasks_unrecorded "$L" "$L0" "$TMP/lc.md" "$TMP/gx.txt")"
for CS in .github/scripts/check-commit-size.sh template/.github/scripts/check-commit-size.sh; do
  K="$TMP/cs"; rm -rf "$K"; newrepo "$K"; mkdir -p "$K/tests/fixtures" "$K/docs/plan" "$K/${CS%/*}"; printf 'x\n' > "$K/tests/fixtures/gate-tests.txt"; echo ': 0' > "$K/$CS"
  git -C "$K" add -A; git -C "$K" commit -qm base; K0=$(git -C "$K" rev-parse HEAD)
  echo ': 1' > "$K/$CS"; git -C "$K" commit -qam "first task edits the script"; K1=$(git -C "$K" rev-parse HEAD)
  echo ': 2' > "$K/$CS"; git -C "$K" commit -qam "second task edits it"
  printf '| TA | done | 1 | base: %s, head: %s |\n| TB | building | 0 | base: %s |\n' "$K0" "$K1" "$K1" > "$K/docs/plan/progress.md"
  printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | TA | %s | changed | first edit | AC-41 |\n' "$CS" > "$TMP/kc.md"
  check "tasks_unrecorded reports a task that changed $CS when only an earlier task has a row for it" test "$(tasks_unrecorded "$K" "$K0" "$TMP/kc.md" "$TMP/gx.txt")" = "$(printf 'TB\t%s' "$CS")"
  printf '| 1/1 | S | TB | %s | changed |  | AC-41 |\n' "$CS" >> "$TMP/kc.md"
  check "tasks_unrecorded reports a $CS row that has no reason" test "$(tasks_unrecorded "$K" "$K0" "$TMP/kc.md" "$TMP/gx.txt")" = "$(printf 'TB\t%s' "$CS")"
  printf '| 1/1 | S | TB | %s | changed | second edit | AC-41 |\n' "$CS" >> "$TMP/kc.md"
  check "tasks_unrecorded accepts $CS once each task has its own reasoned row" test -z "$(tasks_unrecorded "$K" "$K0" "$TMP/kc.md" "$TMP/gx.txt")"
  echo ': 3' > "$K/$CS"; printf '| TC | building | 0 | base: %s |\n' "$(git -C "$K" rev-parse HEAD)" >> "$K/docs/plan/progress.md"
  check "tasks_unrecorded counts an uncommitted edit to $CS for the newest task" test "$(tasks_unrecorded "$K" "$K0" "$TMP/kc.md" "$TMP/gx.txt")" = "$(printf 'TC\t%s' "$CS")"
done

U="$TMP/un"; git init -q "$U"; mkdir -p "$U/tests/fixtures"; git -C "$U" config user.email t@example.invalid; git -C "$U" config user.name t
echo x > "$U/tests/fixtures/gate-tests.txt"; git -C "$U" add tests/fixtures/gate-tests.txt
check "first_blob fails for a file that is only staged, never committed" sh -c "$(declare -f first_blob added_in); ! first_blob '$U' tests/fixtures/gate-tests.txt >/dev/null"
git -C "$U" commit -qm add; echo y > "$U/tests/fixtures/gate-tests.txt"
check "first_blob returns the first committed copy" sh -c "$(declare -f first_blob added_in); [ \"\$(first_blob '$U' tests/fixtures/gate-tests.txt)\" = x ]"
: > "$TMP/empty_lib.sh"; printf 'check() { pass=$((pass+1)); }\n' > "$TMP/pass_lib.sh"; printf 'check() { fail=$((fail+1)); }\n' > "$TMP/fail_lib.sh"; printf 'exit 0\n' > "$TMP/exit_lib.sh"
printf 'trap "echo LIB_OK" EXIT\n' > "$TMP/trap_lib.sh"; printf 'echo LIB_OK >&10\n' > "$TMP/fd_lib.sh"
printf 'set -e\ncheck() { if [ "$2" = true ]; then pass=$((pass+1)); else fail=$((fail+1)); fi; }\n' > "$TMP/good_lib.sh"
check "lib_check_ok fails for an empty helper" bash -c "$(declare -f lib_check_ok); ! lib_check_ok '$TMP/empty_lib.sh'"
check "lib_check_ok fails for a check() that always passes" bash -c "$(declare -f lib_check_ok); ! lib_check_ok '$TMP/pass_lib.sh'"
check "lib_check_ok fails for a check() that never passes" bash -c "$(declare -f lib_check_ok); ! lib_check_ok '$TMP/fail_lib.sh'"
check "lib_check_ok fails for a helper that exits 0 before any count is checked" bash -c "$(declare -f lib_check_ok); ! lib_check_ok '$TMP/exit_lib.sh'"
check "lib_check_ok fails for a helper whose EXIT trap prints the marker" bash -c "$(declare -f lib_check_ok); ! lib_check_ok '$TMP/trap_lib.sh'"
check "lib_check_ok fails for a helper that writes the marker to the saved stdout" bash -c "$(declare -f lib_check_ok); ! lib_check_ok '$TMP/fd_lib.sh'"
check "lib_check_ok passes for a helper with a correct check(), also under set -e" bash -c "$(declare -f lib_check_ok); lib_check_ok '$TMP/good_lib.sh'"
suite_list() { awk '/^tests=\(/ { on = 1 } on { sub(/#.*/, ""); i = index($0, ")"); if (i) { print substr($0, 1, i - 1); exit } print }' "$1"; }
check "run-all.sh runs the guard" bash -c "$(declare -f suite_list); suite_list '$ROOT/tests/run-all.sh' | grep -qw harness_guard"
printf 'tests=(install ci)
echo harness_guard
' > "$TMP/one.sh"; printf 'tests=(install \043 harness_guard
  ci)
' > "$TMP/cm.sh"; printf 'tests=(install
  harness_guard) ci
' > "$TMP/two.sh"
check "suite_list stops at the first ), so a later word does not satisfy the check" bash -c "$(declare -f suite_list); ! suite_list '$TMP/one.sh' | grep -qw harness_guard && suite_list '$TMP/one.sh' | grep -qw install"
check "suite_list ignores a comment" bash -c "$(declare -f suite_list); ! suite_list '$TMP/cm.sh' | grep -qw harness_guard && suite_list '$TMP/cm.sh' | grep -qw ci"
check "suite_list keeps the words before the first ) on a multi-line list" bash -c "$(declare -f suite_list); suite_list '$TMP/two.sh' | grep -qw harness_guard && ! suite_list '$TMP/two.sh' | grep -qw ci"

mkmachine_repo() {
  newrepo "$1"; mkdir -p "$1/docs/machines" "$1/docs/plan"; cp "$2" "$1/docs/machines/m.json"
  git -C "$1" add -A; git -C "$1" commit -qm base
}
EVO='{"from":"a","event":"%s","to":"b","roles":["owner"],"owner_only":true,"guards":[]}'
EVR='{"from":"a","event":"%s","to":"b","roles":["owner","developer"],"owner_only":false,"guards":[]}'
mj() { jq -n --argjson ev "[$*]" '{machine:"m",initial:"a",states:["a","b"],terminal:["b"],roles:["owner","developer"],events:$ev}'; }
O1=$(printf "$EVO" e1); O2=$(printf "$EVO" e2); R3=$(printf "$EVR" e3)
mj "$O1,$O2,$R3" > "$TMP/m0.json"
mj "$O1,$R3" > "$TMP/m-drop.json"
mj "$O1,$O2,$R3" | jq '.events[1].roles += ["developer"] | .events[1].owner_only = false' > "$TMP/m-open.json"
mj "$O1,$O2,$R3,$(printf "$EVO" e4)" > "$TMP/m-add.json"
mj "$O1,$O2,$(printf "$EVO" e3)" > "$TMP/m-tight.json"
check "owner_only_loosened names an owner-only event that was dropped" test "$(owner_only_loosened "$TMP/m0.json" "$TMP/m-drop.json")" = "a e2"
check "owner_only_loosened names an owner-only event opened to another role" test "$(owner_only_loosened "$TMP/m0.json" "$TMP/m-open.json")" = "a e2"
check "owner_only_loosened is silent when an owner-only event is added" test -z "$(owner_only_loosened "$TMP/m0.json" "$TMP/m-add.json")"
check "owner_only_loosened is silent when roles are tightened to owner only" test -z "$(owner_only_loosened "$TMP/m0.json" "$TMP/m-tight.json")"
check "owner_only_loosened names every owner-only event of a table that is gone" test "$(owner_only_loosened "$TMP/m0.json" "$TMP/none.json" | tr '\n' ,)" = "a e1,a e2,"

MR="$TMP/mr"; mkmachine_repo "$MR" "$TMP/m0.json"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n' > "$TMP/mc.md"
check "machines_loosened is silent for a table that matches its first version" test -z "$(machines_loosened "$MR" "$TMP/mc.md")"
cp "$TMP/m-drop.json" "$MR/docs/machines/m.json"
check "machines_loosened reports a dropped owner-only event with no row" test "$(machines_loosened "$MR" "$TMP/mc.md")" = "$(printf 'docs/machines/m.json\ta e2')"
printf '| 1/1 | S | T | docs/machines/m.json | changed |  | AC-10.5 |\n' >> "$TMP/mc.md"
check "machines_loosened still reports it when the row has no reason" test -n "$(machines_loosened "$MR" "$TMP/mc.md")"
printf '| 1/1 | S | T | docs/machines/m.json | changed | whole-table row | AC-10.5 |\n' >> "$TMP/mc.md"
check "machines_loosened is not satisfied by a row that names the table but not the event" test -n "$(machines_loosened "$MR" "$TMP/mc.md")"
mj "$R3" > "$TMP/m-drop-all.json"; cp "$TMP/m-drop-all.json" "$MR/docs/machines/m.json"
check "machines_loosened lists every uncovered loosened event of one table in one line" test "$(machines_loosened "$MR" "$TMP/mc.md")" = "$(printf 'docs/machines/m.json\ta e1,a e2')"
cp "$TMP/m-drop.json" "$MR/docs/machines/m.json"
printf '| 1/1 | S | T | docs/machines/m.json: a e1 | changed | e1 reworded | AC-10.5 |\n' >> "$TMP/mc.md"
check "machines_loosened is not satisfied by a reasoned row for another event of the table" test "$(machines_loosened "$MR" "$TMP/mc.md")" = "$(printf 'docs/machines/m.json\ta e2')"
printf '| 1/1 | S | T | docs/machines/m.json: a e2 | changed | e2 moved to the slice table | AC-10.5 |\n' >> "$TMP/mc.md"
check "machines_loosened accepts it once a reasoned row names the event" test -z "$(machines_loosened "$MR" "$TMP/mc.md")"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n' > "$TMP/mc.md"
cp "$TMP/m-open.json" "$MR/docs/machines/m.json"
check "machines_loosened reports an owner-only event opened to another role" test "$(machines_loosened "$MR" "$TMP/mc.md")" = "$(printf 'docs/machines/m.json\ta e2')"
cp "$TMP/m-add.json" "$MR/docs/machines/m.json"
check "machines_loosened passes when an owner-only event is added" test -z "$(machines_loosened "$MR" "$TMP/mc.md")"
cp "$TMP/m-tight.json" "$MR/docs/machines/m.json"
check "machines_loosened passes when roles are tightened" test -z "$(machines_loosened "$MR" "$TMP/mc.md")"
git -C "$MR" commit -qam "later change"; cp "$TMP/m-drop.json" "$MR/docs/machines/m.json"
check "machines_loosened compares with the first committed version, not the latest" test -n "$(machines_loosened "$MR" "$TMP/mc.md")"
rm "$MR/docs/machines/m.json"
check "machines_loosened reports a table that was deleted" test -n "$(machines_loosened "$MR" "$TMP/mc.md")"
git -C "$MR" commit -qam "delete the table"
check "machines_loosened still reports a table whose deletion is committed" test -n "$(machines_loosened "$MR" "$TMP/mc.md")"
MV="$TMP/mv"; mkmachine_repo "$MV" "$TMP/m0.json"; git -C "$MV" mv docs/machines/m.json docs/machines/n.json; git -C "$MV" commit -qm "rename the table"
check "machines_loosened reports a table whose rename is committed (the old path is gone)" test -n "$(machines_loosened "$MV" "$TMP/mc.md")"
printf 'not json' > "$MR/docs/machines/m.json"
check "machines_loosened reports a table that cannot be read" test "$(machines_loosened "$MR" "$TMP/mc.md")" = "$(printf 'docs/machines/m.json\tunreadable')"

MT="$TMP/mt"; mkmachine_repo "$MT" "$TMP/m0.json"; MT0=$(git -C "$MT" rev-parse HEAD)
cp "$TMP/m-tight.json" "$MT/docs/machines/m.json"; git -C "$MT" commit -qam "first task edits the table"; MT1=$(git -C "$MT" rev-parse HEAD)
cp "$TMP/m-add.json" "$MT/docs/machines/m.json"; git -C "$MT" commit -qam "second task edits it"
printf '| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n| TA | done | 1 | base: %s, head: %s |\n| TB | building | 0 | base: %s |\n' "$MT0" "$MT1" "$MT1" > "$MT/docs/plan/progress.md"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | TA | docs/machines/m.json | changed | tightened | AC-10.5 |\n' > "$TMP/mt.md"
check "tasks_unrecorded reports a task that changed a table when only an earlier task has a row for it" test "$(tasks_unrecorded "$MT" "$MT0" "$TMP/mt.md" "$TMP/gx.txt")" = "$(printf 'TB\tdocs/machines/m.json')"
printf '| 1/1 | S | TB | docs/machines/m.json | changed | adds an owner-only event | AC-10.5 |\n' >> "$TMP/mt.md"
check "tasks_unrecorded accepts each table change once its task has a reasoned row" test -z "$(tasks_unrecorded "$MT" "$MT0" "$TMP/mt.md" "$TMP/gx.txt")"
printf '{}\n' > "$MT/docs/machines/sub.txt"; mkdir -p "$MT/docs/machines/x"; printf '{}\n' > "$MT/docs/machines/x/n.json"; git -C "$MT" add -A; git -C "$MT" commit -qm "not a table"
check "tasks_unrecorded ignores a file under docs/machines that is not a table" test -z "$(tasks_unrecorded "$MT" "$MT0" "$TMP/mt.md" "$TMP/gx.txt")"
check "the real tables keep every owner-only event of their first version, or have a reasoned row" test -z "$(machines_loosened "$ROOT" "$CHANGES")"

gen_table() {
  local n=$1 owners=() i fr ev off=$((RANDOM % 3)) from=(a b c)
  for ((i = 0; i < n; i++)); do
    fr=${from[$(((i + off) % 3))]}; ev="e$((i / 3))"
    if [ $((RANDOM % 2)) -eq 0 ]; then owners+=("$(printf "$EVO" "$ev" | jq -c --arg f "$fr" '.from = $f')"); else owners+=("$(printf "$EVR" "$ev" | jq -c --arg f "$fr" '.from = $f')"); fi
  done
  mj "$(IFS=,; echo "${owners[*]}")"
}
prop_tables() {
  local i n k t0 kind
  RANDOM=$SEED
  for i in $(seq 1 100); do
    n=$((RANDOM % 6 + 2))
    t0=$(gen_table "$n"); t0=$(jq '.events[0] = {from:"a",event:"first",to:"b",roles:["owner"],owner_only:true,guards:[]}' <<<"$t0")
    printf '%s\n' "$t0" > "$TMP/pt0.json"
    k=$(jq -r '[.events | to_entries[] | select(.value.owner_only) | .key] | .[length - 1 - (('"$RANDOM"') % length)]' <<<"$t0")
    jq "del(.events[$k])" <<<"$t0" > "$TMP/pt1.json"
    [ -n "$(owner_only_loosened "$TMP/pt0.json" "$TMP/pt1.json")" ] || { echo "drop passed at case $i (GUARD_SEED=$SEED)"; return 1; }
    jq ".events[$k].roles += [\"developer\"] | .events[$k].owner_only = false" <<<"$t0" > "$TMP/pt1.json"
    [ -n "$(owner_only_loosened "$TMP/pt0.json" "$TMP/pt1.json")" ] || { echo "open passed at case $i (GUARD_SEED=$SEED)"; return 1; }
    jq '.events += [{from:"a",event:"extra",to:"b",roles:["owner"],owner_only:true,guards:[]}]' <<<"$t0" > "$TMP/pt1.json"
    [ -z "$(owner_only_loosened "$TMP/pt0.json" "$TMP/pt1.json")" ] || { echo "add failed at case $i (GUARD_SEED=$SEED)"; return 1; }
    jq '.events |= map(.roles = ["owner"] | .owner_only = true)' <<<"$t0" > "$TMP/pt1.json"
    [ -z "$(owner_only_loosened "$TMP/pt0.json" "$TMP/pt1.json")" ] || { echo "tighten failed at case $i (GUARD_SEED=$SEED)"; return 1; }
  done
  return 0
}

KINDS=('["permissions","deny"] sup' '["permissions","ask"] sup' '["sandbox","filesystem","denyWrite"] sup' '["sandbox","network","allowedDomains"] sub' '["permissions","allow"] sub'
  '["sandbox","network","deniedDomains"] sup' '["sandbox","filesystem","allowWrite"] sub' '["sandbox","excludedCommands"] sub')
prop_superset() {
  local i n j k kind path dir base extra grown shrunk safe bad
  RANDOM=$SEED
  for i in $(seq 1 200); do
    kind=${KINDS[$((i % ${#KINDS[@]}))]}; path=${kind% *}; dir=${kind##* }
    n=$((RANDOM % 8 + 1)); base=(); for ((j = 0; j < n; j++)); do base+=("Read(**/r$j-$RANDOM)"); done
    extra=(); for ((j = 0; j < RANDOM % 4 + 1; j++)); do extra+=("Read(**/extra$j-$RANDOM)"); done
    k=$((RANDOM % n)); shrunk=(); for ((j = 0; j < n; j++)); do [ "$j" -eq "$k" ] || shrunk+=("${base[$j]}"); done
    grown=("${extra[@]}" "${base[@]}")
    gen_json "$path" "${base[@]}" > "$TMP/pb.json"
    if [ "$dir" = sup ]; then safe=("${grown[@]}"); bad=("${shrunk[@]}"); else safe=("${shrunk[@]}"); bad=("${grown[@]}"); fi
    gen_json "$path" "${safe[@]}" > "$TMP/pc.json"
    settings_ok "$TMP/pb.json" "$TMP/pc.json" || { echo "tightening $path failed at case $i (GUARD_SEED=$SEED)"; return 1; }
    gen_json "$path" $(printf '%s\n' "${base[@]}" | shuf --random-source=<(yes "$SEED$i" 2>/dev/null)) > "$TMP/pc.json"
    settings_ok "$TMP/pb.json" "$TMP/pc.json" || { echo "reordering $path failed at case $i (GUARD_SEED=$SEED)"; return 1; }
    gen_json "$path" "${bad[@]}" > "$TMP/pc.json"
    settings_ok "$TMP/pb.json" "$TMP/pc.json" && { echo "loosening $path passed at case $i (GUARD_SEED=$SEED)"; return 1; }
  done
  return 0
}
SEED=${GUARD_SEED:-20260101}
echo "property seed: $SEED (GUARD_SEED=<n> replays it)"
check "property: superset or subset check per list over 200 seeded settings" prop_superset
check "property: dropping or opening an owner-only event fails, adding one or tightening passes, over 100 seeded tables" prop_tables

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
