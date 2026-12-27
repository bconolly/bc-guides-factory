#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MAIN_CHANGES=docs/harness-changes.md
CHANGES="$ROOT/$MAIN_CHANGES"
GATES="$ROOT/tests/fixtures/gate-tests.txt"
SETTINGS=(template/.claude/settings.json capabilities/autonomous/settings.unattended.json)
LOCK_LIST=template/.github/scripts/lock-files.txt
PATTERNS=template/.github/scripts/check-patterns.sh
CUTOFF=f797c6528b28ac37e5678a1cf6ccfee4a5e9f33b
readonly CUTOFF
PER_TASK=("$LOCK_LIST" template/.github/scripts/check.sh template/.github/workflows/check.yml .github/scripts/check-commit-size.sh template/.github/scripts/check-commit-size.sh "$PATTERNS")
HARNESS_PATHS=(template/.claude template/CLAUDE.md capabilities/autonomous tests/fixtures/gate-tests.txt tests/harness_guard_test.sh tests/run-all.sh tests/_lib.sh tests/_seed.sh "${PER_TASK[@]}")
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
  rows "$1" | IT="$2" TASK="${4:-}" awk -F'\t' -v kinds="${3:-}" '
    BEGIN { it = ENVIRON["IT"]; task = ENVIRON["TASK"] }
    ($4 == it || $4 == "check: " it) && (task == "" || $3 == task) && (kinds == "" || (tolower($5) ~ "^(" kinds ")" && $6 != "")) { found = 1 }
    END { exit !found }'
}

check_lines() {
  P="check \"$1\"" K="${2:-}" awk '{ k = ENVIRON["K"] == "" ? "" : substr($0, 1, index($0, ":")); s = substr($0, length(k) + 1)
    t = s; sub(/^[ \t]+/, "", t); if (index(t, ENVIRON["P"]) == 1) print k s }'
}

sole_line() { local l; l=$(cat); [ -n "$l" ] && [ "$(printf '%s\n' "$l" | wc -l)" -eq 1 ] && printf '%s\n' "$l"; }

blobs_at() { P="$3" awk '{ print $1 ":" ENVIRON["P"] }' <<<"$2" | git -C "$1" cat-file --batch-check='%(objecttype) %(objectname)'; }

first_version_line() {
  local graph blobs ids found first rc=0
  graph=$(git -C "$GATE_ROOT" rev-list --topo-order --reverse --parents HEAD) || return 2
  blobs=$(blobs_at "$GATE_ROOT" "$graph" "tests/$1") || return 2
  ids=$(awk '$1 == "blob" && !seen[$2]++ { print $2 }' <<<"$blobs")
  [ -n "$ids" ] || return 1
  found=$(git -C "$GATE_ROOT" grep --no-color --no-line-number --no-column -a -F -e "check \"$2\"" $ids) || rc=$?
  [ "$rc" -le 1 ] || return 2
  first=$(awk 'FILENAME == ARGV[1] { b = substr($0, 1, index($0, ":") - 1); n[b]++; line[b] = substr($0, length(b) + 2); next }
    FILENAME == ARGV[2] { blob[FNR] = $1 == "blob" ? $2 : ""; next }
    { has = n[blob[FNR]] == 1; below = 0; for (i = 2; i <= NF; i++) if (holds[$i]) below = 1
      holds[$1] = has || below; if (has && !below) print line[blob[FNR]] }' \
    <(check_lines "$2" keyed <<<"$found") <(printf '%s\n' "$blobs") <(printf '%s\n' "$graph")) || return 2
  first=$(LC_ALL=C sort -u <<<"$first") || return 2
  [ -n "$first" ] || return 1
  [[ $first != *$'\n'* ]] || return 3
  printf '%s\n' "$first"
}

cutoff_of() { sed -n 's/^CUTOFF=\([0-9a-f]\{40\}\)$/\1/p'; }

cutoff_values() {
  local revs blobs b text all=''
  revs=$(git -C "$1" rev-list HEAD) || return 1
  blobs=$(blobs_at "$1" "$revs" "$2") || return 1
  for b in $(printf '%s\n' "$blobs" | awk '$1 == "blob" { print $2 }' | sort -u); do
    text=$(git -C "$1" cat-file blob "$b") || return 1
    all+=$(printf '%s\n' "$text" | cutoff_of)$'\n'
  done
  printf '%s' "$all" | sed '/^$/d' | sort -u
}

cutoff_pinned() {
  local v; v=$(cutoff_values "$1" "$2") && [ -n "$v" ] && [ "$v" = "$3" ]
}

baseline_line() {
  local kinds text
  kinds=$(printf '%s^{commit}\n%s:tests/%s\n' "$GATE_BASE" "$GATE_BASE" "$1" |
    git -C "$GATE_ROOT" cat-file --batch-check='%(objecttype)') || return 2
  [[ $kinds == commit$'\n'* ]] || return 2
  if [ "$kinds" = $'commit\nblob' ]; then
    text=$(git -C "$GATE_ROOT" cat-file blob "$GATE_BASE:tests/$1") || return 2
    printf '%s\n' "$text" | check_lines "$2" | sole_line && return 0
  fi
  first_version_line "$1" "$2"
}

gate_unmet() {
  local f n cur old rc
  while IFS=$'\t' read -r f n; do
    case "$f" in ''|'#'*) continue ;; esac
    cur=$(check_lines "$n" < "$2/$f" 2>/dev/null | sole_line)
    if [ -z "$cur" ]; then row_has "$3" "$n" 'removed|changed' || printf '%s\n' "$n"; continue; fi
    [ -n "${GATE_BASE:-}" ] || continue
    rc=0; old=$(baseline_line "$f" "$n") || rc=$?
    [ "$rc" -ne 1 ] || continue
    [ "$rc" -ne 0 ] || [ "$old" != "$cur" ] || continue
    [ "$rc" -eq 2 ] || ! row_has "$3" "$n" 'removed|changed' || continue
    printf '%s\n' "$n"
  done < "$1"
}

gates_unmet() {
  local tests=$1 changes=$2 l; shift 2
  for l in "$@"; do gate_unmet "$l" "$tests" "$changes"; done | sort -u
}

paths_unrecorded() {
  local root=$1 base=$2 changes=$3 p kinds gate_files; shift 3
  mapfile -t gate_files < <(awk -F'\t' '!/^#/ && NF { print "tests/" $1 }' "$@" | sort -u)
  { git -C "$root" diff --name-only -z --no-renames "$base" -- "${HARNESS_PATHS[@]}" "${gate_files[@]}"
    git -C "$root" ls-files -z --others --exclude-standard -- "${HARNESS_PATHS[@]}"; } | sort -zu \
    | while IFS= read -r -d '' p; do
        kinds=''; ! printf '%s\n' "${gate_files[@]}" | grep -qxF -- "$p" || kinds='changed|added'
        row_has "$changes" "$p" "$kinds" || printf '%s\n' "$p"
      done
}

ID_CELL='^| *\([A-Za-z0-9][A-Za-z0-9._-]*\) *|'
TASK_HEADING='^| *Task *|'
BASE_AT='base: \([0-9a-f]\{40\}\)'
id_rows() { LC_ALL=C sed -n "/$TASK_HEADING/d; /$ID_CELL/p" "$1" 2>/dev/null | LC_ALL=C awk 1; }
progress_bases() { id_rows "$1" | LC_ALL=C sed -n "s/$ID_CELL.*$BASE_AT\(, head: \([0-9a-f]\{7,40\}\)\)\{0,1\}.*/\1\t\2\t\4/p"; }

row_bases() { cut -f3 <<<"$1"; }

record_files() {
  ( cd "$1" && {
    find docs/plan/progress.md -maxdepth 0 -type f -print0
    find docs/plan/items -mindepth 2 -maxdepth 2 -name progress.md -type f -print0
    find docs/plan/archive -name progress.md -type f -print0; } ) 2>/dev/null
}

links_in() {
  ( cd "$1" && {
    find "${@:3:$2}" -maxdepth 0 -type l
    find "${@:3+$2}" -type l; } ) 2>/dev/null
}

linked_records() { links_in "$1" 3 docs docs/plan docs/plan/progress.md docs/plan/items docs/plan/archive; }

ITEM_CHANGES=docs/harness-changes
TABLE_HEADER='| Date | Slice | Task | Item | Change | Reason | AC |'

linked_changes() { links_in "$1" 2 docs "$MAIN_CHANGES" "$ITEM_CHANGES"; }

item_files() { ( cd "$1" && find "$ITEM_CHANGES" -mindepth 1 -maxdepth 1 -name '*.md' -type f -print0 ) 2>/dev/null; }

change_files() { printf '%s\0' "$MAIN_CHANGES"; item_files "$1"; }

join_changes() {
  local f
  while IFS= read -r -d '' f; do
    LC_ALL=C awk '{ sub(/\r$/, ""); print }' "$1/$f"
  done < <(change_files "$1")
}

stray_changes() {
  local p n LC_ALL=C
  while IFS= read -r -d '' p; do
    if [ "$p" = "$ITEM_CHANGES" ]; then [ -d "$1/$p" ] && continue
    else
      n=${p#"$ITEM_CHANGES/"}
      [[ -f $1/$p && $n =~ ^[A-Za-z0-9._-]+\.md$ && $n != .md && $n != ..md && $n != ...md ]] && continue
    fi
    printf '%s\n' "$p"
  done < <(cd "$1" && find "$ITEM_CHANGES" -print0 2>/dev/null)
}

labelled() { F="$1" LC_ALL=C awk '{ print ENVIRON["F"] ": " $0 }'; }

item_faults() {
  local f
  while IFS= read -r -d '' f; do
    LC_ALL=C sed 's/\r$//' "$1/$f" | grep -qxF -- "$TABLE_HEADER" || echo "has no table header" | labelled "$f"
    ! LC_ALL=C grep -aq '^[^|]*Baseline:' "$1/$f" || echo "holds a Baseline line" | labelled "$f"
  done < <(item_files "$1")
}

UNREAD='[[:cntrl:]]|\xef\xbb\xbf|^[^|].*\||^\|[^|]*\|.*\| *[0-9]{1,2}\/[0-9]{1,2}(\/[0-9]{2,4})? *\|'
line_faults() {
  local f
  while IFS= read -r -d '' f; do
    LC_ALL=C sed -nE "s/\r\$//; /$UNREAD/p" "$1/$f" | labelled "$f"
  done < <(change_files "$1")
}

doubled_ids() {
  local f
  while IFS= read -r -d '' f; do
    id_rows "$1/$f" | LC_ALL=C sed "s/$ID_CELL.*/\1/" | sort -u
  done < <(record_files "$1") | sort | uniq -d
}

unnamed_rows() {
  local f
  while IFS= read -r -d '' f; do
    LC_ALL=C sed -n "/\x00/{p;d;}; /|.*$BASE_AT/{ /$TASK_HEADING/{p;d;}; /[^A-Za-z]base:.*$BASE_AT/{p;d;}; /\r.*$BASE_AT/{p;d;}; /$ID_CELL/!p; }" "$1/$f" | labelled "$f"
  done < <(record_files "$1")
}

record_bases() {
  local f i=0
  while IFS= read -r -d '' f; do
    i=$((i+1)); progress_bases "$1/$f" | sed "s/^/$i\t/"
  done < <(record_files "$1")
}

head_holds() {
  local rc=0 out type _
  git -C "$1" merge-base --is-ancestor "$2" "$3" 2>/dev/null || rc=$?
  [ "$rc" -gt 1 ] || return "$rc"
  out=$(printf '%s^{commit}\n' "$4" | git -C "$1" cat-file --batch-check 2>/dev/null) && read -r _ type _ <<<"$out" &&
    [[ $type == missing || $type == ambiguous ]] && return 1
  return 3
}

head_rank() {
  local rc=1
  [ -n "$3" ] || return 1
  [ "$2" = HEAD ] || { head_holds "$1" "$2" "$3" "$3"; rc=$?; }
  [ "$rc" -ne 0 ] || return 2
  [ "$rc" -eq 1 ] || return "$rc"
  head_holds "$1" "$3" HEAD "$3"
}

resolve_bases() {
  local root=$1 b n out p type _ i=0 new=(); shift
  local -A asked=()
  for b; do
    [ -z "$b" ] || [ -n "${base_commit[$b]+x}${asked[$b]+x}" ] || { new+=("$b"); asked[$b]=1; }
  done
  [ "${#new[@]}" -gt 0 ] || return 0
  out=$(printf '%s^{commit}\n' "${new[@]}" | git -C "$root" cat-file --batch-check 2>/dev/null) || return 1
  while read -r p type _; do
    b=${new[i++]}
    if [ "$type" = commit ]; then n=$(git -C "$root" rev-list --count "$b") || return 1; base_count[$b]=$n; else p=''; fi
    base_commit[$b]=$p
  done <<<"$out"
}

ancestor_counts() {
  local root=$1 c=$2 self list b p; shift 2
  [ "${resolved_for-}" = "$root" ] || { local -A base_commit=() base_count=(); }
  local -A above=()
  self=$(git -C "$root" rev-parse --verify -q "$c") && list=$(git -C "$root" rev-list "$c" 2>/dev/null) && resolve_bases "$root" "$@" || return 1
  for p in $list; do above[$p]=1; done
  for b; do
    [ -n "$b" ] && p=${base_commit[$b]-} && [ -n "$p" ] && [ -n "${above[$p]-}" ] || continue
    [ "$c" != HEAD ] && [ "$b" = "$self" ] || printf '%s %s\n' "$b" "${base_count[$b]}"
  done
}

task_of() {
  local r id b h n row rank best="" bestrank=0 newest=-1 tied=() seen=' ' rows found LC_ALL=C
  local -A counts=()
  rows=${ROWS_READ-$(record_bases "$1")}
  found=$(ancestor_counts "$1" "$2" $(row_bases "$rows"))
  while read -r b n; do [ -z "$b" ] || counts[$b]=$n; done <<<"$found"
  while IFS=$'\t' read -r r id b h; do
    [ -n "$b" ] && n=${counts[$b]-} && [ -n "$n" ] || continue
    [ "$n" -le "$newest" ] || { newest=$n; tied=(); }
    [ "$n" -lt "$newest" ] || tied+=("$r"$'\t'"$id"$'\t'"$h")
  done <<<"$rows"
  for row in "${tied[@]}"; do
    IFS=$'\t' read -r r id h <<<"$row"
    head_rank "$1" "$2" "$h"; rank=$?
    [ "$rank" -ne 3 ] || { best=''; break; }
    if [ "$rank" -gt "$bestrank" ]; then best=$id; bestrank=$rank; seen=" $r "
    elif [ "$rank" -gt 0 ] && [ "$rank" -eq "$bestrank" ] && [[ $seen != *" $r "* ]]; then
      seen+="$r "; [[ ! $id < $best ]] || best=$id
    fi
  done
  printf '%s\n' "$best"
}

gate_named() {
  local f=$1; shift
  F="$f" awk -F'\t' '!/^#/ && NF && $1 == ENVIRON["F"] { found = 1 } END { exit !found }' "$@"
}

per_task_path() { local p; for p in "${PER_TASK[@]}"; do [ "$p" = "$1" ] && return 0; done; return 1; }

change_unrecorded() {
  local root=$1 changes=$2 c=$3 f item t; shift 3
  t=$(task_of "$root" "$c")
  for f; do
    item=$f; per_task_path "$f" || item=tests/$f
    [ -n "$t" ] && row_has "$changes" "$item" 'changed|added' "$t" || printf '%s\t%s\n' "${t:-no task}" "$f"
  done
}

entry_of() { git -C "$1" ls-tree "$2" -- "$3"; }

two_parents() {
  local line; line=$(git -C "$1" rev-list --parents -n1 "$2") || return 1
  [[ $line =~ ^[0-9a-f]+\ ([0-9a-f]+)\ ([0-9a-f]+)$ ]] || return 1
  p1=${BASH_REMATCH[1]} p2=${BASH_REMATCH[2]}
}

three_way() {
  local root=$1 e mode oid i modes=() oids=(); shift
  for e in "$@"; do
    read -r mode _ oid _ <<<"$e"; [[ $mode == 100* ]] || return 1
    modes+=("$mode") oids+=("$oid")
  done
  [ "${modes[0]}" != "${modes[1]}" ] && mode=${modes[0]} || mode=${modes[2]}
  [ "${modes[3]}" = "$mode" ] || return 1
  for i in 0 1 2; do git -C "$root" cat-file blob "${oids[i]}" > "$TMP/mm$i" || return 1; done
  git merge-file -p -q -L ours -L base -L theirs "$TMP/mm0" "$TMP/mm1" "$TMP/mm2" > "$TMP/mm3" 2>/dev/null || return 1
  [ "$(git -C "$root" hash-object --no-filters "$TMP/mm3")" = "${oids[3]}" ]
}

clean_merge() {
  local root=$1 c=$2 f=$3 p1 p2 bases base e1 e2 eb ec
  [ "$c" != HEAD ] && two_parents "$root" "$c" && bases=$(git -C "$root" merge-base --all "$p1" "$p2") || return 1
  e1=$(entry_of "$root" "$p1" "$f") && e2=$(entry_of "$root" "$p2" "$f") && ec=$(entry_of "$root" "$c" "$f") || return 1
  for base in $bases; do
    eb=$(entry_of "$root" "$base" "$f") || return 1
    if [ "$e1" = "$e2" ]; then [ "$ec" = "$e1" ]
    elif [ "$e1" = "$eb" ]; then [ "$ec" = "$e2" ]
    elif [ "$e2" = "$eb" ]; then [ "$ec" = "$e1" ]
    else three_way "$root" "$e1" "$eb" "$e2" "$ec"
    fi || return 1
  done
}

commit_names() {
  local show=(show --cc --format= "$2")
  [ "$2" != HEAD ] || show=(diff HEAD)
  [ -z "${3:-}" ] || show=(diff-tree -m -r --no-commit-id "$2")
  git -C "$1" "${show[@]}" -z --no-renames --name-only -- tests "${PER_TASK[@]}"
}

tasks_unrecorded() {
  local root=$1 base=$2 cutoff=$3 changes=$4 c f list full later after since n need ROWS_READ; shift 4
  local -A base_commit=() base_count=(); local resolved_for=$root
  ROWS_READ=$(record_bases "$root")
  resolve_bases "$root" $(row_bases "$ROWS_READ")
  { git -C "$root" merge-base --is-ancestor "$cutoff" HEAD || printf 'unreadable\tcutoff %s\n' "$cutoff"
    list=$(git -C "$root" log --format=%H "$base..HEAD" -- tests "${PER_TASK[@]}") || printf 'unreadable\t%s\n' "$base..HEAD"
    full=$(git -C "$root" log --full-history --format=%H "$cutoff..HEAD" -- tests "${PER_TASK[@]}") || printf 'unreadable\t%s\n' "$cutoff..HEAD"
    later=$(git -C "$root" rev-list --full-history --merges "$cutoff..HEAD") || printf 'unreadable\t%s\n' "$cutoff..HEAD"
    for c in $(printf '%s\n' $list $full $later | sort -u) HEAD; do
      after='' since=''
      [[ $'\n'$later$'\n' != *$'\n'$c$'\n'* ]] || after=1
      [[ $c != HEAD && -z $after && $'\n'$full$'\n' != *$'\n'$c$'\n'* ]] || since=1
      commit_names "$root" "$c" "$after" > "$TMP/names" || printf 'unreadable\t%s\n' "$c"
      need=()
      while IFS= read -r -d '' f <&3; do
        per_task_path "$f" || [[ $f == tests/*_test.sh && $f != tests/*/* ]] || continue
        [ "$f" != "$PATTERNS" ] || [ -n "$since" ] || continue
        n=${f#tests/}
        clean_merge "$root" "$c" "$f" || { ! per_task_path "$n" && ! gate_named "$n" "$@"; } || need+=("$n")
      done 3< "$TMP/names"
      [ "${#need[@]}" -eq 0 ] || change_unrecorded "$root" "$changes" "$c" "${need[@]}"
    done; } | sort -u
}

lib_check_ok() {
  local out
  out=$( unset -f check; pass=0; fail=0; . "$1" >/dev/null 2>&1 10>&- || exit 1
    declare -F check >/dev/null || exit 1
    check x false >/dev/null 2>&1; [ "$fail" -eq 1 ] && [ "$pass" -eq 0 ] || exit 1
    check x true >/dev/null 2>&1; [ "$pass" -eq 1 ] && [ "$fail" -eq 1 ] && echo LIB_OK ) && [ "$out" = LIB_OK ]
}

unset ROWS_READ
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
exec 9>&2 2>"$TMP/stderr"; trap 'cat "$TMP/stderr" >&9; rm -rf "$TMP"' EXIT
BASE=$(first_baseline "$ROOT" docs/harness-changes.md)
check "the Baseline line is the one first committed" baseline_pinned "$ROOT" docs/harness-changes.md
check "the cutoff is the only one ever committed" cutoff_pinned "$ROOT" tests/harness_guard_test.sh "$CUTOFF"
check "the Baseline commit is present in this clone" baseline_present "$ROOT" "${BASE:-HEAD}"
check "harness-changes.md has a Baseline line naming a commit" sh -c "[ -n '$BASE' ] && git -C '$ROOT' cat-file -e '$BASE^{commit}'"
check "the Baseline is an ancestor of HEAD" git -C "$ROOT" merge-base --is-ancestor "${BASE:-HEAD}" HEAD
check "harness-changes.md has the table header" grep -qxF -- "$TABLE_HEADER" "$CHANGES"
join_changes "$ROOT" > "$TMP/changes.md"; CHANGES="$TMP/changes.md"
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
check "every task that changed a gate test file, the lock-files list or a commit-size script since the Baseline has its own reasoned row for it" test -z "$(tasks_unrecorded "$ROOT" "$BASE" "$CUTOFF" "$CHANGES" "$TMP/gates0.txt" "$GATES")"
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
check "row_has takes a name with a backslash as written, not as an escape" sh -c "$(declare -f rows row_has); ! row_has '$TMP/c2.md' 'docs\\057x.md.bak' && ! row_has '$TMP/c2.md' docs/x.md.bak '' '\\124'"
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
check "tasks_unrecorded reports a task that changed a gate file when only an earlier task has a row for it" test "$(tasks_unrecorded "$T" "$T0" "$T0" "$TMP/tc.md" "$TMP/gx.txt")" = "$(printf 'TB\ta_test.sh')"
printf '| 1/1 | S | TB | tests/a_test.sh | changed |  | AC-3 |\n' >> "$TMP/tc.md"
check "tasks_unrecorded still reports it when the row for that task has no reason" test "$(tasks_unrecorded "$T" "$T0" "$T0" "$TMP/tc.md" "$TMP/gx.txt")" = "$(printf 'TB\ta_test.sh')"
printf '| 1/1 | S | TB | tests/a_test.sh | changed | second reason | AC-3 |\n' >> "$TMP/tc.md"
check "tasks_unrecorded accepts each task once it has its own reasoned row" test -z "$(tasks_unrecorded "$T" "$T0" "$T0" "$TMP/tc.md" "$TMP/gx.txt")"
rm "$T/docs/plan/progress.md"
check "tasks_unrecorded fails closed when no progress row owns the change" test "$(tasks_unrecorded "$T" "$T0" "$T0" "$TMP/tc.md" "$TMP/gx.txt" | cut -f1 | sort -u | tr '\n' ' ')" = "no task "
printf '| TA | done | 1 | base: %s, head: %s |\n' "$T0" "$T1" > "$T/docs/plan/progress.md"
printf 'x=1\n' > "$T/tests/b_test.sh"; git -C "$T" add tests/b_test.sh; git -C "$T" commit -qm "a file the gate list does not name"
printf '| TB | building | 0 | base: %s |\n' "$T1" >> "$T/docs/plan/progress.md"
check "tasks_unrecorded ignores a test file the gate list does not name" test -z "$(tasks_unrecorded "$T" "$T0" "$T0" "$TMP/tc.md" "$TMP/gx.txt")"
printf '| TC | building | 0 | base: %s |\n' "$(git -C "$T" rev-parse HEAD)" >> "$T/docs/plan/progress.md"; printf 'check "x" true\n# three\n' > "$T/tests/a_test.sh"
check "tasks_unrecorded counts an uncommitted edit to a gate file for the newest task" test "$(tasks_unrecorded "$T" "$T0" "$T0" "$TMP/tc.md" "$TMP/gx.txt")" = "$(printf 'TC\ta_test.sh')"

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
check "tasks_unrecorded accepts a commit at the task's own head" test -z "$(tasks_unrecorded "$D" "$D0" "$D0" "$TMP/dc.md" "$TMP/gx.txt")"
printf 'check "x" true\n# two\n' > "$D/tests/a_test.sh"; git -C "$D" commit -qam "after the task's head, no row yet"
check "tasks_unrecorded gives a commit after a done task's head to no task, not to that task" test "$(tasks_unrecorded "$D" "$D0" "$D0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'no task\ta_test.sh')"
printf '| TA | done | 1 | base: %s, head: %s, code: PASS |\n' "$D0" "$(printf %s "$D1" | cut -c1-7)" > "$D/docs/plan/progress.md"
check "tasks_unrecorded reads a short head sha the same way" test "$(tasks_unrecorded "$D" "$D0" "$D0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'no task\ta_test.sh')"
printf '| TZ | done | 1 | base: %s, head: %s |\n' "$D0" "$(printf 'f%.0s' $(seq 40))" > "$D/docs/plan/progress.md"
check "tasks_unrecorded ignores a recorded head that is not in this history (a rewritten branch), so the task still owns the commit" test "$(tasks_unrecorded "$D" "$D0" "$D0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'TZ\ta_test.sh')"

E="$TMP/de"; newrepo "$E"; mkdir -p "$E/docs/plan" "$E/tests/fixtures"; printf 'check "x" bash -c "grep -q real f"\n' > "$E/tests/a_test.sh"; printf 'a_test.sh\tx\n' > "$E/tests/fixtures/gate-tests.txt"
git -C "$E" add -A; git -C "$E" commit -qm base; E0=$(git -C "$E" rev-parse HEAD)
: > "$E/tests/fixtures/gate-tests.txt"; git -C "$E" commit -qam "drop it from the list"
printf 'check "x" true\n' > "$E/tests/a_test.sh"; git -C "$E" commit -qam "weaken it"
printf 'a_test.sh\tx\n' > "$E/tests/fixtures/gate-tests.txt"; git -C "$E" commit -qam "restore the list"
printf '| TE | building | 1 | base: %s |\n' "$E0" > "$E/docs/plan/progress.md"
check "tasks_unrecorded still reports a gate file weakened while it was off the per-commit list, then the list restored" test "$(tasks_unrecorded "$E" "$E0" "$E0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'TE\ta_test.sh')"

M="$TMP/dm"; newrepo "$M"; mkdir -p "$M/docs/plan"; printf 'check "x" true\n' > "$M/tests/a_test.sh"
git -C "$M" add -A; git -C "$M" commit -qm base; M0=$(git -C "$M" rev-parse HEAD); MAIN=$(git -C "$M" branch --show-current)
git -C "$M" checkout -qb side; echo s > "$M/side.txt"; git -C "$M" add side.txt; git -C "$M" commit -qm side
git -C "$M" checkout -q "$MAIN"; echo m > "$M/main.txt"; git -C "$M" add main.txt; git -C "$M" commit -qm main
git -C "$M" merge -q --no-ff --no-commit side; printf 'check "x" true\n# in the merge\n' > "$M/tests/a_test.sh"; git -C "$M" add tests/a_test.sh; git -C "$M" commit -qm merge
printf '| TM | building | 1 | base: %s |\n' "$M0" > "$M/docs/plan/progress.md"
check "tasks_unrecorded counts what a merge changes against all its parents (a conflict resolution)" test "$(tasks_unrecorded "$M" "$M0" "$M0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'TM\ta_test.sh')"

N="$TMP/dn"; newrepo "$N"; mkdir -p "$N/docs/plan"; printf 'check "x" true\n' > "$N/tests/a_test.sh"
git -C "$N" add -A; git -C "$N" commit -qm base; N0=$(git -C "$N" rev-parse HEAD); NMAIN=$(git -C "$N" branch --show-current)
git -C "$N" checkout -qb side; printf 'check "x" true\n# side\n' > "$N/tests/a_test.sh"; git -C "$N" commit -qam "side change"; N1=$(git -C "$N" rev-parse HEAD)
git -C "$N" checkout -q "$NMAIN"; echo m > "$N/main.txt"; git -C "$N" add main.txt; git -C "$N" commit -qm main
git -C "$N" merge -q --no-ff side -m merge
printf '| TN | done | 1 | base: %s, head: %s |\n' "$N0" "$N1" > "$N/docs/plan/progress.md"
check "tasks_unrecorded does not count a merge that keeps one parent's version unchanged, and counts the side commit on its own" test "$(tasks_unrecorded "$N" "$N0" "$N0" "$TMP/dc.md" "$TMP/gx.txt")" = "$(printf 'TN\ta_test.sh')"
W="$TMP/dw"; newrepo "$W"; mkdir -p "$W/docs/plan"; printf 'check "x" true\nk\nk\nk\nk\nk\nk\ncheck "y" true\n' > "$W/tests/a_test.sh"
git -C "$W" add -A; git -C "$W" commit -qm base; W0=$(git -C "$W" rev-parse HEAD); WMAIN=$(git -C "$W" branch --show-current)
git -C "$W" checkout -qb side; sed -i '1s/.*/check "x" true || a/' "$W/tests/a_test.sh"; git -C "$W" commit -qam "task A edits the top"; WA=$(git -C "$W" rev-parse HEAD)
git -C "$W" checkout -q "$WMAIN"; sed -i '$s/.*/check "y" true || b/' "$W/tests/a_test.sh"; git -C "$W" commit -qam "task B edits the bottom"; WB=$(git -C "$W" rev-parse HEAD)
git -C "$W" merge -q --no-ff side -m "clean merge"; WM=$(git -C "$W" rev-parse HEAD)
printf '| TA | done | 1 | base: %s, head: %s |\n| TB | done | 1 | base: %s, head: %s |\n' "$W0" "$WA" "$W0" "$WB" > "$W/docs/plan/progress.md"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | TA | tests/a_test.sh | changed | top | AC-3 |\n| 1/1 | S | TB | tests/a_test.sh | changed | bottom | AC-3 |\n' > "$TMP/wc.md"
check "tasks_unrecorded accepts a clean merge of two tasks that each changed a gate file when both have a reasoned row" test -z "$(tasks_unrecorded "$W" "$W0" "$W0" "$TMP/wc.md" "$TMP/gx.txt")"
grep -v '| TB |.*bottom' "$TMP/wc.md" > "$TMP/wc1.md"
check "tasks_unrecorded still reports the merged task that has no row, so a clean merge hides nothing" test "$(tasks_unrecorded "$W" "$W0" "$W0" "$TMP/wc1.md" "$TMP/gx.txt")" = "$(printf 'TB\ta_test.sh')"
git -C "$W" reset -q --hard "$WB"; git -C "$W" merge -q --no-ff --no-commit "$WA"; printf 'evil=1\n' >> "$W/tests/a_test.sh"; git -C "$W" commit -qam "evil merge"
check "tasks_unrecorded counts a merge that adds content no parent changed (an evil merge) even when both tasks have rows" test -n "$(tasks_unrecorded "$W" "$W0" "$W0" "$TMP/wc.md" "$TMP/gx.txt")"
printf '| TA | done | 1 | base: %s, head: %s |\n' "$D0" "$(printf %s "$D1" | cut -c1-4)" > "$D/docs/plan/progress.md"
check "tasks_unrecorded ignores a head shorter than 7 hex chars, so the task still owns the later commit and its row covers it" test -z "$(tasks_unrecorded "$D" "$D0" "$D0" "$TMP/dc.md" "$TMP/gx.txt")"

mk_commit() {
  local r=$1 mode=$2 name=a_test.sh blob sub tree p parents=(); [ "$mode" != - ] || { mode=100644; name=other; }
  blob=$(printf '%s' "$3" | git -C "$r" hash-object -w --stdin)
  sub=$(printf '%s blob %s\t%s\n' "$mode" "$blob" "$name" | git -C "$r" mktree)
  tree=$(printf '040000 tree %s\ttests\n' "$sub" | git -C "$r" mktree)
  for p in "${@:5}"; do parents+=(-p "$p"); done
  git -C "$r" commit-tree "$tree" "${parents[@]}" -m "$4"
}
is_commit() {
  local r=$1 c; shift
  for c; do git -C "$r" cat-file -e "$c^{commit}" 2>/dev/null || { echo "no commit '$c'"; return 1; }; done
}
slots() { printf 'check "x" %s\nk\nk\nk\n%s\nk\nk\nk\n%s\n' "$@"; }
merge_unmet() {
  is_commit "$1" "$2" "$3" "$4" || return 1
  git -C "$1" reset -q --hard "$4"; mkdir -p "$1/docs/plan"
  printf '| TS | building | 0 | base: %s |\n| TM | building | 0 | base: %s |\n' "$2" "$3" > "$1/docs/plan/progress.md"
  tasks_unrecorded "$1" "$2" "${5:-$2}" "$TMP/ts.md" "$TMP/gx.txt"
}
printf '| 1/1 | S | TS | tests/a_test.sh | changed | sides | AC-87 |\n' > "$TMP/ts.md"
counted() { is_commit "$1" "$2" && ! clean_merge "$1" "$2" tests/a_test.sh; }
TM_ONLY=$(printf 'TM\ta_test.sh')
X="$TMP/px"; newrepo "$X"
B=$(mk_commit "$X" 100644 "$(slots v v v)" b); O1=$(mk_commit "$X" 100644 "$(slots v v v)" o1 "$B")
P1=$(mk_commit "$X" 100644 "$(slots a v v)" p1 "$B"); P2=$(mk_commit "$X" 100644 "$(slots v b v)" p2 "$B"); P3=$(mk_commit "$X" 100644 "$(slots v v c)" p3 "$B")
MG=$(mk_commit "$X" 100644 "$(slots a b v)" m "$P1" "$P2")
check "a merge that equals the clean merge in bytes and mode is skipped" test -z "$(merge_unmet "$X" "$B" "$P1" "$MG")"
MG=$(mk_commit "$X" 100755 "$(slots a b v)" m "$P1" "$P2")
check "tasks_unrecorded counts a merge that changes only the mode of the clean merge" test "$(merge_unmet "$X" "$B" "$P1" "$MG")" = "$TM_ONLY"
MG=$(mk_commit "$X" 100644 "$(slots a b v)" m "$P1" "$P2" "$P3")
check "clean_merge counts a three-parent merge, even one equal to two parents merged" counted "$X" "$MG"
C1=$(mk_commit "$X" 100644 "$(slots a v v)" c1 "$B"); C2=$(mk_commit "$X" 100644 "$(slots b v v)" c2 "$B")
MG=$(git -C "$X" commit-tree "$(git -C "$X" merge-tree --write-tree --no-messages "$C1" "$C2" | head -n1)" -p "$C1" -p "$C2" -m m)
check "tasks_unrecorded counts a merge that stores the conflicted blob git writes" test "$(merge_unmet "$X" "$B" "$C1" "$MG")" = "$TM_ONLY"
NB=$(mk_commit "$X" - x b); N1=$(mk_commit "$X" - y p1 "$NB"); N2=$(mk_commit "$X" 100644 "$(slots v v v)" p2 "$NB")
MG=$(mk_commit "$X" 100644 "$(slots a v v)" m "$N1" "$N2")
check "clean_merge counts a file the base and one parent do not have when the merge changes the other's copy" counted "$X" "$MG"
Y1=$(mk_commit "$X" 100644 "$(slots v v v)" y1 "$B"); Y2=$(mk_commit "$X" 100644 "$(slots v v v)" y2 "$B")
Z1=$(mk_commit "$X" 100644 "$(slots v v v)" z1 "$Y1" "$Y2"); Z2=$(mk_commit "$X" 100644 "$(slots v v v)" z2 "$Y2" "$Y1")
MG=$(mk_commit "$X" 100644 "$(slots v v v)" m "$Z1" "$Z2")
check "clean_merge skips a merge with two merge bases that every parent and base agree on" clean_merge "$X" "$MG" tests/a_test.sh
TB1=$(mk_commit "$X" 100644 "$(slots a b v)" tb1 "$(mk_commit "$X" 100644 "$(slots a v v)" tm1 "$P1" "$O1")")
TB2=$(mk_commit "$X" 100644 "$(slots a v c)" tm2 "$(mk_commit "$X" 100644 "$(slots a v v)" tm2 "$O1" "$P1")")
MG=$(mk_commit "$X" 100644 "$(slots a b c)" m "$TB1" "$TB2")
check "the two-base fixture really has two merge bases" test "$(git -C "$X" merge-base --all "$TB1" "$TB2" | wc -l)" -eq 2
check "tasks_unrecorded skips, before the cutoff too, a merge that is the clean merge against both its merge bases" test -z "$(merge_unmet "$X" "$B" "$TB1" "$MG" "$MG")"
MG=$(mk_commit "$X" 100644 "$(slots a b d)" m "$TB1" "$TB2")
check "clean_merge counts a merge with two merge bases that is not the clean merge" counted "$X" "$MG"

LB=$(mk_commit "$X" 120000 "$(slots v v v)" b)
MG=$(mk_commit "$X" 120000 "$(slots a b v)" m "$(mk_commit "$X" 120000 "$(slots a v v)" p1 "$LB")" "$(mk_commit "$X" 120000 "$(slots v b v)" p2 "$LB")")
check "clean_merge counts a path changed on both sides that is not a regular file" counted "$X" "$MG"

DROP="$(mk_commit "$X" 100644 "$(slots b v v)" q1 "$B")"
MG=$(mk_commit "$X" 100644 "$(slots a v v)" m "$P1" "$DROP")
check "tasks_unrecorded counts a conflict resolved to the first parent's side" test "$(merge_unmet "$X" "$B" "$P1" "$MG")" = "$TM_ONLY"
MG=$(mk_commit "$X" 100644 "$(slots b v v)" m "$P1" "$DROP")
check "tasks_unrecorded counts a conflict resolved to the second parent's side" test "$(merge_unmet "$X" "$B" "$P1" "$MG")" = "$TM_ONLY"
MG=$(mk_commit "$X" 100644 "$(slots v v v)" m "$O1" "$P2")
check "tasks_unrecorded counts a merge that drops a change only the other side made" test "$(merge_unmet "$X" "$B" "$O1" "$MG")" = "$TM_ONLY"
check "tasks_unrecorded keeps the earlier rules for that merge at the cutoff" test -z "$(merge_unmet "$X" "$B" "$O1" "$MG" "$MG")"
AFTER=$(mk_commit "$X" 100644 "$(slots v v v)" after "$MG")
check "tasks_unrecorded keeps the earlier rules for that merge before the cutoff" test -z "$(merge_unmet "$X" "$B" "$O1" "$AFTER" "$AFTER")"
MG=$(mk_commit "$X" 100644 "$(slots v b v)" m "$O1" "$P2")
check "tasks_unrecorded accepts a merge that takes the one side that changed the file" test -z "$(merge_unmet "$X" "$B" "$O1" "$MG")"
MX=$(mk_commit "$X" 100755 "$(slots v v v)" x1 "$B")
MG=$(mk_commit "$X" 100644 "$(slots v v v)" m "$O1" "$MX")
check "tasks_unrecorded counts a merge that drops a mode change" test "$(merge_unmet "$X" "$B" "$O1" "$MG")" = "$TM_ONLY"
GB0=$(mk_commit "$X" - x b); G1=$(mk_commit "$X" - x g1 "$GB0"); G2=$(mk_commit "$X" 100644 "$(slots v v v)" g2 "$GB0")
MG=$(mk_commit "$X" - x m "$G1" "$G2")
check "tasks_unrecorded counts a merge that drops a new gate file" test "$(merge_unmet "$X" "$GB0" "$G1" "$MG")" = "$TM_ONLY"
MG=$(mk_commit "$X" 100644 "$(slots v v v)" m "$G1" "$G2")
check "tasks_unrecorded accepts a merge that takes a gate file only the second side added" test -z "$(merge_unmet "$X" "$GB0" "$G1" "$MG")"
MG=$(mk_commit "$X" 100644 "$(slots v v v)" m "$G2" "$G1")
check "tasks_unrecorded accepts a merge that takes a gate file only the first side added" test -z "$(merge_unmet "$X" "$GB0" "$G2" "$MG")"
GD=$(mk_commit "$X" - x gd "$B"); MG=$(mk_commit "$X" - x m "$O1" "$GD")
check "tasks_unrecorded accepts a merge that takes the one side's deletion" test -z "$(merge_unmet "$X" "$B" "$O1" "$MG")"
Y3=$(mk_commit "$X" 100644 "$(slots a v v)" y3 "$B"); Z3=$(mk_commit "$X" 100644 "$(slots v v v)" z3 "$Y1" "$Y3"); Z4=$(mk_commit "$X" 100644 "$(slots a v v)" z4 "$Y3" "$Y1")
MG=$(mk_commit "$X" 100644 "$(slots a v v)" m "$Z3" "$Z4")
check "tasks_unrecorded counts a merge that is clean against only one of two merge bases" test "$(merge_unmet "$X" "$B" "$Z3" "$MG")" = "$TM_ONLY"
check "clean_merge counts a merge clean against only the other of those two bases" counted "$X" "$(mk_commit "$X" 100644 "$(slots v v v)" m "$Z3" "$Z4")"
MG=$(mk_commit "$X" 100644 "$(slots a b v)" m "$P1" "$P2"); git -C "$X" reset -q --hard "$MG"
check "tasks_unrecorded fails closed when the cutoff is not in the clone" test "$(tasks_unrecorded "$X" "$B" "$MISSING" "$TMP/ts.md" "$TMP/gx.txt" 2>/dev/null | grep cutoff)" = "$(printf 'unreadable\tcutoff %s' "$MISSING")"
check "tasks_unrecorded fails closed when the cutoff is not an ancestor of HEAD" test "$(tasks_unrecorded "$X" "$B" "$P3" "$TMP/ts.md" "$TMP/gx.txt" | grep cutoff)" = "$(printf 'unreadable\tcutoff %s' "$P3")"
unread_one() {
  eval "real_$(declare -f commit_names)"
  commit_names() { [ "$2" != "$BAD" ] && real_commit_names "$@"; }
  tasks_unrecorded "$@"
}
check "tasks_unrecorded reports a commit whose names cannot be read" test "$(BAD=$P1; unread_one "$X" "$B" "$B" "$TMP/ts.md" "$TMP/gx.txt" | grep -c "^unreadable.$P1\$")" = 1

HARD=$(mk_commit "$X" 100644 "$(slots a v v)" hard "$B"); BACK=$(mk_commit "$X" 100644 "$(slots v v v)" back "$HARD")
MG=$(mk_commit "$X" 100644 "$(slots v v v)" m "$B" "$BACK")
check "tasks_unrecorded reports a later commit that a merge hides from the simplified history" test "$(merge_unmet "$X" "$B" "$HARD" "$MG")" = "$TM_ONLY"
check "tasks_unrecorded keeps the earlier listing for that history at the cutoff" test -z "$(merge_unmet "$X" "$B" "$HARD" "$MG" "$MG")"
SIDE=$(mk_commit "$X" 100644 "$(slots v v v)" side "$B"); MG=$(mk_commit "$X" 100644 "$(slots v v v)" m "$B" "$BACK" "$SIDE")
check "tasks_unrecorded reports a later commit that an octopus merge hides from the simplified history" test "$(merge_unmet "$X" "$B" "$HARD" "$MG")" = "$TM_ONLY"
unlisted() {
  git() { [[ " $* " != *" log --full-history "* ]] && command git "$@"; }
  tasks_unrecorded "$@"
}
check "tasks_unrecorded reports a full history it cannot list" test "$(unlisted "$X" "$B" "$B" "$TMP/ts.md" "$TMP/gx.txt" | grep -c "^unreadable.$B\.\.HEAD\$")" = 1
git -C "$W" reset -q --hard "$WM"; printf '# uncommitted\n' >> "$W/tests/a_test.sh"
check "clean_merge never takes HEAD for the merge it points at" counted "$W" HEAD
check "tasks_unrecorded counts an uncommitted edit made on top of a clean merge" test "$(tasks_unrecorded "$W" "$W0" "$W0" "$TMP/wc.md" "$TMP/gx.txt")" = "$(printf 'no task\ta_test.sh')"

O="$TMP/po"; newrepo "$O"; slots v v v > "$O/tests/old.sh"; git -C "$O" add -A; git -C "$O" commit -qm base; O0=$(git -C "$O" rev-parse HEAD); OMAIN=$(git -C "$O" branch --show-current)
git -C "$O" checkout -qb side; slots a v v > "$O/tests/old.sh"; git -C "$O" commit -qam "edit a file that is not a gate file"
git -C "$O" checkout -q "$OMAIN"; git -C "$O" mv tests/old.sh tests/a_test.sh; git -C "$O" commit -qm "rename it to a gate file"; O1=$(git -C "$O" rev-parse HEAD)
git -C "$O" merge -q --no-ff side -m merge
check "tasks_unrecorded counts a clean merge that moves an edit into a gate file through a rename" test "$(merge_unmet "$O" "$O0" "$O1" "$(git -C "$O" rev-parse HEAD)")" = "$TM_ONLY"

S="$TMP/ps"; newrepo "$S"; mkdir -p "$S/docs/plan"; ODD='é "q" \n_test.sh'; printf '%s\tx\n' "$ODD" a_test.sh > "$TMP/godd.txt"
printf 'check "x" true\n' > "$S/tests/$ODD"; printf 'check "x" true\n' > "$S/tests/a_test.sh"; git -C "$S" add -A; git -C "$S" commit -qm base; S0=$(git -C "$S" rev-parse HEAD)
printf '| TA | building | 0 | base: %s |\n' "$S0" > "$S/docs/plan/progress.md"
mkdir -p "$S/tests/"$'x\ntests'; echo x > "$S/tests/"$'x\ntests/a_test.sh'; echo x > "$S/tests/"$'n\ta_test.sh'; git -C "$S" add tests; git -C "$S" commit -qm "names holding a newline and a tab"
check "tasks_unrecorded does not split a name holding a newline or tab into another record" test -z "$(tasks_unrecorded "$S" "$S0" "$S0" "$TMP/nr.md" "$TMP/godd.txt")"
printf '# one\n' >> "$S/tests/$ODD"; git -C "$S" commit -qam "edit the oddly named gate file"
check "tasks_unrecorded reports a gate file whose name has special characters" test "$(tasks_unrecorded "$S" "$S0" "$S0" "$TMP/nr.md" "$TMP/godd.txt")" = "$(printf 'TA\t%s' "$ODD")"
git -C "$S" mv tests/a_test.sh tests/moved.sh; git -C "$S" commit -qm "rename a gate file"
check "tasks_unrecorded reports a renamed gate test file under its old name" test "$(tasks_unrecorded "$S" "$(git -C "$S" rev-parse HEAD~1)" "$(git -C "$S" rev-parse HEAD~1)" "$TMP/nr.md" "$TMP/godd.txt")" = "$(printf 'TA\ta_test.sh')"
check "tasks_unrecorded reports a history it cannot read, rather than passing" test -n "$(tasks_unrecorded "$S" "$MISSING" "$MISSING" "$TMP/nr.md" "$TMP/godd.txt" 2>/dev/null)"

L="$TMP/lk"; newrepo "$L"; mkdir -p "$L/tests/fixtures" "$L/docs/plan" "$L/template/.github/scripts"; printf 'x\n' > "$L/tests/fixtures/gate-tests.txt"; echo Cargo.lock > "$L/$LOCK_LIST"
git -C "$L" add -A; git -C "$L" commit -qm base; L0=$(git -C "$L" rev-parse HEAD)
echo yarn.lock >> "$L/$LOCK_LIST"; git -C "$L" commit -qam "first task adds a name"; L1=$(git -C "$L" rev-parse HEAD)
echo bun.lock >> "$L/$LOCK_LIST"; git -C "$L" commit -qam "second task adds a name"
printf '| TA | done | 1 | base: %s, head: %s |\n| TB | building | 0 | base: %s |\n' "$L0" "$L1" "$L1" > "$L/docs/plan/progress.md"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | TA | %s | changed | adds yarn.lock | AC-18 |\n' "$LOCK_LIST" > "$TMP/lc.md"
check "tasks_unrecorded reports a task that changed lock-files.txt when only an earlier task has a row for it" test "$(tasks_unrecorded "$L" "$L0" "$L0" "$TMP/lc.md" "$TMP/gx.txt")" = "$(printf 'TB\t%s' "$LOCK_LIST")"
printf '| 1/1 | S | TB | %s | changed |  | AC-18 |\n' "$LOCK_LIST" >> "$TMP/lc.md"
check "tasks_unrecorded reports a lock-files.txt row that has no reason" test "$(tasks_unrecorded "$L" "$L0" "$L0" "$TMP/lc.md" "$TMP/gx.txt")" = "$(printf 'TB\t%s' "$LOCK_LIST")"
printf '| 1/1 | S | TB | %s | changed | adds bun.lock | AC-18 |\n' "$LOCK_LIST" >> "$TMP/lc.md"
check "tasks_unrecorded accepts lock-files.txt once each task has its own reasoned row" test -z "$(tasks_unrecorded "$L" "$L0" "$L0" "$TMP/lc.md" "$TMP/gx.txt")"
for CS in .github/scripts/check-commit-size.sh template/.github/scripts/check-commit-size.sh; do
  K="$TMP/cs"; rm -rf "$K"; newrepo "$K"; mkdir -p "$K/tests/fixtures" "$K/docs/plan" "$K/${CS%/*}"; printf 'x\n' > "$K/tests/fixtures/gate-tests.txt"; echo ': 0' > "$K/$CS"
  git -C "$K" add -A; git -C "$K" commit -qm base; K0=$(git -C "$K" rev-parse HEAD)
  echo ': 1' > "$K/$CS"; git -C "$K" commit -qam "first task edits the script"; K1=$(git -C "$K" rev-parse HEAD)
  echo ': 2' > "$K/$CS"; git -C "$K" commit -qam "second task edits it"
  printf '| TA | done | 1 | base: %s, head: %s |\n| TB | building | 0 | base: %s |\n' "$K0" "$K1" "$K1" > "$K/docs/plan/progress.md"
  printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | TA | %s | changed | first edit | AC-41 |\n' "$CS" > "$TMP/kc.md"
  check "tasks_unrecorded reports a task that changed $CS when only an earlier task has a row for it" test "$(tasks_unrecorded "$K" "$K0" "$K0" "$TMP/kc.md" "$TMP/gx.txt")" = "$(printf 'TB\t%s' "$CS")"
  printf '| 1/1 | S | TB | %s | changed |  | AC-41 |\n' "$CS" >> "$TMP/kc.md"
  check "tasks_unrecorded reports a $CS row that has no reason" test "$(tasks_unrecorded "$K" "$K0" "$K0" "$TMP/kc.md" "$TMP/gx.txt")" = "$(printf 'TB\t%s' "$CS")"
  printf '| 1/1 | S | TB | %s | changed | second edit | AC-41 |\n' "$CS" >> "$TMP/kc.md"
  check "tasks_unrecorded accepts $CS once each task has its own reasoned row" test -z "$(tasks_unrecorded "$K" "$K0" "$K0" "$TMP/kc.md" "$TMP/gx.txt")"
  echo ': 3' > "$K/$CS"; printf '| TC | building | 0 | base: %s |\n' "$(git -C "$K" rev-parse HEAD)" >> "$K/docs/plan/progress.md"
  check "tasks_unrecorded counts an uncommitted edit to $CS for the newest task" test "$(tasks_unrecorded "$K" "$K0" "$K0" "$TMP/kc.md" "$TMP/gx.txt")" = "$(printf 'TC\t%s' "$CS")"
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
check "property: superset or subset check per list over 200 seeded settings" prop_superset

MODES=(100644 100755)
prop_merges() {
  local judge=$1 X="$TMP/pp-$1" i j e1 e2 eb ec conflict vb=(v v v) v1 v2 vc mb m1 m2 mm mode lack content t1 t2 tc c0 c1 c2 mg want got out skips=0 counts=0 force
  newrepo "$X"; RANDOM=$SEED
  for i in $(seq 1 80); do
    conflict=0
    for j in 0 1 2; do
      v1[j]=v; [ $((RANDOM % 2)) -eq 0 ] || v1[j]=a
      case $((RANDOM % 4)) in 0) v2[j]=b ;; 1) v2[j]=a ;; *) v2[j]=v ;; esac
      if [ "${v1[j]}" = v ]; then vc[j]=${v2[j]}; else
        vc[j]=${v1[j]}; [ "${v2[j]}" = v ] || [ "${v2[j]}" = "${v1[j]}" ] || conflict=1; fi
    done
    mb=${MODES[RANDOM % 2]} m1=${MODES[RANDOM % 2]} m2=${MODES[RANDOM % 2]}
    [ "$m1" != "$mb" ] && mm=$m1 || mm=$m2
    lack=$((RANDOM % 12)); force=''
    [ $((15 - skips)) -lt $((81 - i)) ] || force=skip
    [ $((15 - counts)) -lt $((81 - i)) ] || force=count
    [ -z "$force" ] || { v1=(a v v) v2=(v b v) vc=(a b v) conflict=0 lack=3; }
    content=$(slots "${vb[@]}"); t1=$(slots "${v1[@]}"); t2=$(slots "${v2[@]}"); tc=$(slots "${vc[@]}")
    if [ "$conflict" -eq 1 ]; then
      printf %s "$t1" > "$TMP/o1"; printf %s "$content" > "$TMP/o0"; printf %s "$t2" > "$TMP/o2"
      tc=$(git merge-file -p -q -L ours -L base -L theirs "$TMP/o1" "$TMP/o0" "$TMP/o2")
    fi
    c0=$(mk_commit "$X" "$([ $lack -eq 0 ] && echo - || echo "$mb")" "$content" b)
    c1=$(mk_commit "$X" "$([ $lack -eq 1 ] && echo - || echo "$m1")" "$t1" p1 "$c0")
    c2=$(mk_commit "$X" "$([ $lack -eq 2 ] && echo - || echo "$m2")" "$t2" p2 "$c0")
    case $((RANDOM % 6)) in 0) content=$t1 ;; 1) content=$t2 ;; 2) content="$tc"$'\nevil=1' ;; *) content=$tc ;; esac
    mode=$mm; [ $((RANDOM % 4)) -ne 0 ] || mode=$([ "$mm" = 100644 ] && echo 100755 || echo 100644)
    case $force in skip) content=$tc mode=$mm ;; count) content="$tc"$'\nevil=1' ;; esac
    mg=$(mk_commit "$X" "$mode" "$content" m "$c1" "$c2")
    want=1; [ "$lack" -le 2 ] || [ "$conflict" -eq 1 ] || [ "$content" != "$tc" ] || [ "$mode" != "$mm" ] || want=0
    eb="$mb $(slots "${vb[@]}")" e1="$m1 $t1" e2="$m2 $t2" ec="$mode $content"
    case $lack in 0) eb='' ;; 1) e1='' ;; 2) e2='' ;; esac
    if [ "$e1" = "$e2" ]; then [ "$ec" = "$e1" ] && want=0 || want=1
    elif [ "$e1" = "$eb" ]; then [ "$ec" = "$e2" ] && want=0 || want=1
    elif [ "$e2" = "$eb" ]; then [ "$ec" = "$e1" ] && want=0 || want=1
    fi
    if [ "$judge" = direct ]; then clean_merge "$X" "$mg" tests/a_test.sh; got=$?
    else
      out=$(merge_unmet "$X" "$c0" "$c1" "$mg")
      case $out in '') got=0 ;; "$TM_ONLY") got=1 ;; *) got=$out ;; esac
    fi
    [ "$got" = "$want" ] || { echo "$judge case $i gave $got, not $want (GUARD_SEED=$SEED)"; return 1; }
    if [ "$want" -eq 0 ]; then skips=$((skips+1)); else counts=$((counts+1)); fi
  done
  [ "$skips" -ge 15 ] && [ "$counts" -ge 15 ] || { echo "$judge: too few of one kind: $skips skipped, $counts counted (GUARD_SEED=$SEED)"; return 1; }
}
echo "merge property seed: GUARD_SEED=$SEED"
check "property: over 80 seeded two-parent merges a merge is skipped only when its mode and bytes equal the clean merge of that one path" prop_merges direct
check "property: over the same merges tasks_unrecorded, past the cutoff, reports exactly those where a parent's change to the path is not the three-way result" prop_merges listed

based_row() { printf '| %s | building | 0 | base: %s%s |' "$1" "$2" "${3:+, head: $3}"; }
rows_on() {
  local base=$1 i=0 h; shift
  for h in "$@"; do i=$((i+1)); based_row "R$i" "$base" "$h"; echo; done
}
owner_of() { rows_on "$2" "${@:4}" > "$1/docs/plan/progress.md"; task_of "$1" "$3"; }
I="$TMP/ti"; newrepo "$I"; mkdir -p "$I/docs/plan"; git -C "$I" commit -qm base --allow-empty; I0=$(git -C "$I" rev-parse HEAD)
git -C "$I" commit -qm one --allow-empty; I1=$(git -C "$I" rev-parse HEAD)
git -C "$I" commit -qm two --allow-empty; I2=$(git -C "$I" rev-parse HEAD); git -C "$I" reset -q --hard "$I1"
check "task_of prefers a head that holds the commit to no head, listed first" test "$(owner_of "$I" "$I0" "$I1" "$I1" '')" = R1
check "task_of prefers a head that holds the commit to no head, listed second" test "$(owner_of "$I" "$I0" "$I1" '' "$I1")" = R2
check "task_of prefers a head that holds the commit to one that excludes it, listed first" test "$(owner_of "$I" "$I0" "$I1" "$I1" "$I0")" = R1
check "task_of prefers a head that holds the commit to one that excludes it, listed second" test "$(owner_of "$I" "$I0" "$I1" "$I0" "$I1")" = R2
check "task_of prefers no head to one that excludes the commit, listed first" test "$(owner_of "$I" "$I0" "$I1" '' "$I0")" = R1
check "task_of prefers no head to one that excludes the commit, listed second" test "$(owner_of "$I" "$I0" "$I1" "$I0" '')" = R2
check "task_of keeps the first row when both heads hold the commit" test "$(owner_of "$I" "$I0" "$I1" "$I1" "$I1")" = R1
check "task_of gives no owner when every head on the newest base excludes the commit" test -z "$(owner_of "$I" "$I0" "$I1" "$I0" "$I0")"
check "task_of gives an uncommitted edit to no task when every row on the newest base has finished" test -z "$(owner_of "$I" "$I0" HEAD "$I1" "$I0")"
check "task_of gives an uncommitted edit to the row still building, not to one that finished at HEAD" test "$(owner_of "$I" "$I0" HEAD "$I1" '')" = R2

check "task_of ignores a row on an older base, even one listed later whose head holds the commit" test "$({ rows_on "$I1" ''; printf '| OLD | done | 1 | base: %s, head: %s |\n' "$I0" "$I2"; } > "$I/docs/plan/progress.md"; task_of "$I" "$I2")" = R1

H="$TMP/oh"; newrepo "$H"; mkdir -p "$H/docs/plan"; printf 'check "x" true\n' > "$H/tests/a_test.sh"; git -C "$H" add -A; git -C "$H" commit -qm base; H0=$(git -C "$H" rev-parse HEAD)
printf 'check "x" true\n# one\n' > "$H/tests/a_test.sh"; git -C "$H" commit -qam "the finished task's commit"; HC=$(git -C "$H" rev-parse HEAD)
HH=$(git -C "$H" commit-tree "$HC^{tree}" -p "$HC" -m "its head, on another branch"); git -C "$H" commit -qm later --allow-empty
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | TB | tests/a_test.sh | changed | reason | AC-88 |\n' > "$TMP/hc.md"
TA_ROW="| TA | done | 1 | base: $H0, head: $HH |" TB_ROW="| TB | building | 0 | base: $H0 |"
printf '%s\n' "$TA_ROW" "$TB_ROW" > "$H/docs/plan/progress.md"
check "tasks_unrecorded gives a commit to the task whose head holds it from outside this history, listed first" test "$(tasks_unrecorded "$H" "$H0" "$H0" "$TMP/hc.md" "$TMP/gx.txt")" = "$(printf 'TA\ta_test.sh')"
printf '%s\n' "$TB_ROW" "$TA_ROW" > "$H/docs/plan/progress.md"
check "tasks_unrecorded gives a commit to the task whose head holds it from outside this history, listed second" test "$(tasks_unrecorded "$H" "$H0" "$H0" "$TMP/hc.md" "$TMP/gx.txt")" = "$(printf 'TA\ta_test.sh')"

K="$TMP/cp"; newrepo "$K"; mkdir -p "$K/docs/plan" "$K/${PATTERNS%/*}"; echo ': 0' > "$K/$PATTERNS"
git -C "$K" add -A; git -C "$K" commit -qm base; K0=$(git -C "$K" rev-parse HEAD)
echo ': 1' > "$K/$PATTERNS"; git -C "$K" commit -qam "first task edits the patterns"; K1=$(git -C "$K" rev-parse HEAD)
echo ': 2' > "$K/$PATTERNS"; git -C "$K" commit -qam "second task edits them"; K2=$(git -C "$K" rev-parse HEAD)
printf '| TA | done | 1 | base: %s, head: %s |\n| TB | building | 0 | base: %s |\n' "$K0" "$K1" "$K1" > "$K/docs/plan/progress.md"
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n| 1/1 | S | TA | %s | changed | first edit | AC-88 |\n' "$PATTERNS" > "$TMP/cpc.md"
check "tasks_unrecorded reports a task that changed check-patterns.sh after the cutoff with no row of its own" test "$(tasks_unrecorded "$K" "$K0" "$K0" "$TMP/cpc.md" "$TMP/gx.txt")" = "$(printf 'TB\t%s' "$PATTERNS")"
check "tasks_unrecorded judges only the check-patterns.sh changes after the cutoff" test "$(tasks_unrecorded "$K" "$K0" "$K1" "$TMP/nr.md" "$TMP/gx.txt")" = "$(printf 'TB\t%s' "$PATTERNS")"
check "tasks_unrecorded accepts check-patterns.sh changes up to the cutoff with no row" test -z "$(tasks_unrecorded "$K" "$K0" "$K2" "$TMP/nr.md" "$TMP/gx.txt")"
echo ': 3' > "$K/$PATTERNS"; printf '| TC | building | 0 | base: %s |\n' "$K2" >> "$K/docs/plan/progress.md"
check "tasks_unrecorded counts an uncommitted edit to check-patterns.sh for the newest task" test "$(tasks_unrecorded "$K" "$K0" "$K2" "$TMP/cpc.md" "$TMP/gx.txt")" = "$(printf 'TC\t%s' "$PATTERNS")"

J="$TMP/cpm"; newrepo "$J"; mkdir -p "$J/docs/plan" "$J/${PATTERNS%/*}"; echo ': 0' > "$J/$PATTERNS"
git -C "$J" add -A; git -C "$J" commit -qm base; J0=$(git -C "$J" rev-parse HEAD); JMAIN=$(git -C "$J" branch --show-current)
git -C "$J" checkout -qb side; echo ': 1' > "$J/$PATTERNS"; git -C "$J" commit -qam "an old edit of the patterns"; JOLD=$(git -C "$J" rev-parse HEAD)
echo ': 0' > "$J/$PATTERNS"; git -C "$J" commit -qam "put back, the cutoff"; J1=$(git -C "$J" rev-parse HEAD)
git -C "$J" checkout -q "$JMAIN"; git -C "$J" commit -qm main --allow-empty; J2=$(git -C "$J" rev-parse HEAD)
git -C "$J" merge -q --no-ff -s ours "$JOLD" -m "drop the old edit"; git -C "$J" merge -q --no-ff -s ours side -m "join the cutoff"
printf '| TM | building | 0 | base: %s |\n' "$J2" > "$J/docs/plan/progress.md"
check "tasks_unrecorded reports a merge after the cutoff that drops one side's check-patterns.sh change" test "$(tasks_unrecorded "$J" "$J0" "$J1" "$TMP/cpc.md" "$TMP/gx.txt")" = "$(printf 'TM\t%s' "$PATTERNS")"

C="$TMP/cu"; newrepo "$C"; printf 'x=1\n' > "$C/g.sh"; git -C "$C" add -A; git -C "$C" commit -qm "no cutoff yet"
A40=$(printf 'a%.0s' $(seq 40)); B40=$(printf 'b%.0s' $(seq 40))
refuses() { ! cutoff_pinned "$@"; }
pin() { printf 'CUTOFF=%s\n' "$2" > "$1/g.sh"; git -C "$1" commit -qam "pin $2"; }
check "cutoff_pinned fails while no cutoff is committed" refuses "$C" g.sh "$A40"
check "cutoff_pinned fails on an empty result, even against an empty cutoff" refuses "$C" g.sh ''
pin "$C" "$A40"
check "cutoff_pinned accepts the only committed cutoff" cutoff_pinned "$C" g.sh "$A40"
printf 'CUTOFF=%s\n  CUTOFF=%s\n# CUTOFF=%s\nCUTOFF=%s; x\n' "$A40" "$B40" "$B40" "$B40" > "$C/g.sh"; git -C "$C" commit -qam "text that only mentions a cutoff"
check "cutoff_pinned reads only a whole line that assigns the cutoff" cutoff_pinned "$C" g.sh "$A40"
pin "$C" "$B40"
check "cutoff_pinned fails for a moved cutoff" refuses "$C" g.sh "$B40"
pin "$C" "$A40"
check "cutoff_pinned fails once a second value was ever committed, even after it is moved back" refuses "$C" g.sh "$A40"

two_sides() {
  local r=$1; newrepo "$r"; printf 'x=1\n' > "$r/g.sh"; git -C "$r" add -A; git -C "$r" commit -qm base
  git -C "$r" branch side; pin "$r" "$A40"; git -C "$r" checkout -q side; GIT_COMMITTER_DATE="$2" pin "$r" "$B40"
  git -C "$r" checkout -q -; git -C "$r" merge -q --no-ff --no-commit -s ours side >/dev/null 2>&1
}
MS="$TMP/cum"; two_sides "$MS" "2030-01-01T00:00:00Z"; git -C "$MS" checkout -q side -- g.sh; git -C "$MS" commit -qm "keep the side copy"
check "cutoff_pinned fails when a merge keeps a side branch's copy and hides the first cutoff" refuses "$MS" g.sh "$B40"
BD="$TMP/cub"; two_sides "$BD" "2001-01-01T00:00:00Z"; printf 'CUTOFF=%s\ny=1\n' "$B40" > "$BD/g.sh"; git -C "$BD" commit -qam "a third copy"
check "cutoff_pinned fails for a side commit with an old committer date" refuses "$BD" g.sh "$B40"
git_failing() {
  local word=$1; shift
  git() { local rc=0; command git "$@" || rc=$?; [[ " $* " != *" $word "* ]] && return "$rc"; return "${GIT_FAILS_WITH:-1}"; }
  "$@"
}
G1="$TMP/cug"; newrepo "$G1"; printf 'x=1\n' > "$G1/g.sh"; git -C "$G1" add -A; git -C "$G1" commit -qm base; pin "$G1" "$A40"
for word in rev-list --batch-check=%\(objecttype\)\ %\(objectname\) blob; do
  check "cutoff_pinned fails when git ${word%%=*} fails, even with output" test "$(git_failing "$word" cutoff_pinned "$G1" g.sh "$A40" && echo passed)" = ''
done

late_repo() { newrepo "$1"; printf 'check "other" true\n' > "$1/tests/a_test.sh"; git -C "$1" add -A; git -C "$1" commit -qm base; }
late_file() { printf 'check "other" true\ncheck "kept one" %s\n' "$1"; }
commit_all() { git -C "$1" add -A; git -C "$1" commit -qm "$2" || echo "fatal: fixture commit '$2' failed" >&2; }
adds() { late_file "$2" > "$1/tests/a_test.sh"; commit_all "$1" "kept one is $2"; }
late_unmet() { GATE_ROOT=$1 GATE_BASE=$(git -C "$1" rev-list --max-parents=0 HEAD) gates_unmet "$1/tests" "${2:-$TMP/none.md}" "$TMP/gk.txt"; }
printf '| Date | Slice | Task | Item | Change | Reason | AC |\n|---|---|---|---|---|---|---|\n' > "$TMP/none.md"
{ cat "$TMP/none.md"; echo '| 1/1 | S | T | check: kept one | changed | reason | AC-196 |'; } > "$TMP/kept.md"
STRONG='grep -q real file' WEAK=true
FH="$TMP/fvh"; late_repo "$FH"; git -C "$FH" checkout -qb side; adds "$FH" "$STRONG"; git -C "$FH" checkout -q -; git -C "$FH" commit -qm main --allow-empty
git -C "$FH" merge -q --no-ff -s ours side -m "drop the side"; adds "$FH" "$WEAK"
check "gates_unmet compares with a first version that a merge drops from the simplified history" test "$(late_unmet "$FH")" = "kept one"
two_adds() {
  late_repo "$1"; git -C "$1" checkout -qb side; GIT_COMMITTER_DATE=2001-01-01T00:00:00Z adds "$1" "$2"
  git -C "$1" checkout -q -; adds "$1" "$3"
  git -C "$1" merge -q --no-ff --no-commit -s ours side >/dev/null 2>&1; { late_file "$2"; echo x=1; } > "$1/tests/a_test.sh"; commit_all "$1" merge
}
FD="$TMP/fvd"; two_adds "$FD" "$WEAK" "$STRONG"
check "gates_unmet reports a check whose two unrelated first versions differ, whatever their dates" test "$(late_unmet "$FD")" = "kept one"
check "gates_unmet accepts that once a reasoned changed row exists" test -z "$(late_unmet "$FD" "$TMP/kept.md")"
FD2="$TMP/fvd2"; two_adds "$FD2" "$STRONG" "$WEAK"
check "gates_unmet reports it too when the current line is the other of the two first versions" test "$(late_unmet "$FD2")" = "kept one"
FS="$TMP/fvs"; two_adds "$FS" "$STRONG" "$STRONG"
check "gates_unmet accepts two unrelated first versions that are the same" test -z "$(late_unmet "$FS")"
FM="$TMP/fvm"; late_repo "$FM"; git -C "$FM" checkout -qb side; git -C "$FM" commit -qm side --allow-empty; git -C "$FM" checkout -q -; git -C "$FM" commit -qm main --allow-empty
git -C "$FM" merge -q --no-ff --no-commit side; late_file "$STRONG" > "$FM/tests/a_test.sh"; git -C "$FM" commit -qam "a merge adds it"; adds "$FM" "$WEAK"
check "gates_unmet finds a first version that a merge itself added" test "$(late_unmet "$FM")" = "kept one"
FG="$TMP/fvg"; late_repo "$FG"; adds "$FG" "$STRONG"
check "gates_unmet accepts an unchanged late check when git answers" test -z "$(late_unmet "$FG")"
FB="$TMP/fvb"; newrepo "$FB"; late_file "$STRONG" > "$FB/tests/a_test.sh"; git -C "$FB" add -A; git -C "$FB" commit -qm base
for word in rev-list cat-file '--batch-check=%(objecttype) %(objectname)' grep; do
  check "gates_unmet reports a late check when git $word fails, even with a row" test "$(GIT_FAILS_WITH=128 git_failing "$word" late_unmet "$FG" "$TMP/kept.md" 2>/dev/null)" = "kept one"
done
for word in cat-file '--batch-check=%(objecttype)' blob; do
  check "gates_unmet reports a Baseline check when a git call with $word fails, even with a row" test "$(GATE_ROOT=$FB GATE_BASE=$(git -C "$FB" rev-parse HEAD) GIT_FAILS_WITH=128 git_failing "$word" gates_unmet "$FB/tests" "$TMP/kept.md" "$TMP/gk.txt")" = "kept one"
done

gone() { printf 'check "other" true\n' > "$1/tests/a_test.sh"; commit_all "$1" removed; }
FR="$TMP/fvr"; late_repo "$FR"; adds "$FR" "$STRONG"; adds "$FR" "$WEAK"; adds "$FR" "$STRONG"
check "gates_unmet accepts a late check changed and then restored" test -z "$(late_unmet "$FR")"
FA="$TMP/fva"; late_repo "$FA"; adds "$FA" "$STRONG"; gone "$FA"; adds "$FA" "$WEAK"
check "gates_unmet reports a late check removed and added again weaker" test "$(late_unmet "$FA")" = "kept one"
adds "$FA" "$STRONG"
check "gates_unmet accepts it once the first version is back, though a weaker one followed the removal" test -z "$(late_unmet "$FA")"
F2="$TMP/fv2"; late_repo "$F2"; { late_file "$STRONG"; late_file "$WEAK" | tail -1; } > "$F2/tests/a_test.sh"; commit_all "$F2" twice
adds "$F2" "$STRONG"; adds "$F2" "$WEAK"
check "gates_unmet takes no first version from a commit with the name on two lines" test "$(late_unmet "$F2")" = "kept one"

first_graph() {
  local g=$1 i j p1 p2 state date anc=() st=() n=$((RANDOM % 6 + 1)) kind=$(($1 % 4)) lines=''
  [ "$kind" -ne 1 ] || [ "$n" -ge 3 ] || n=3
  for ((i = 0; i < n; i++)); do
    p1='' p2='' state=$((RANDOM % 5)) date=$((1000000000 + RANDOM * 20000))
    if [ "$i" -gt 0 ] && [ $((RANDOM % 6)) -ne 0 ]; then
      p1=$((RANDOM % i))
      [ "$i" -lt 2 ] || [ $((RANDOM % 3)) -ne 0 ] || { p2=$((RANDOM % i)); [ "$p2" != "$p1" ] || p2=''; }
    fi
    [ "$kind" -ne 0 ] || state=$((RANDOM % 3 + 2))
    if [ "$kind" -eq 1 ]; then
      case $i in 0) state=0 ;; 1) state=1 p1='' p2='' ;; 2) p1=0 p2=1 ;; *) p1=$((i - 1)) ;; esac
    fi
    st[i]=$state; anc[i]=" ${p1:+$p1 ${anc[p1]}} ${p2:+$p2 ${anc[p2]}} "
    [ -n "$p1" ] || echo "reset refs/heads/g$g"
    printf 'commit refs/heads/g%s\nmark :%s\ncommitter t <t@example.invalid> %s +0000\ndata 0\n' "$g" $((g * 10 + i + 1)) "$date"
    [ -z "$p1" ] || echo "from :$((g * 10 + p1 + 1))"
    [ -z "$p2" ] || echo "merge :$((g * 10 + p2 + 1))"
    echo deleteall
    [ "$state" -eq 4 ] || { printf 'M 100644 inline tests/a_test.sh\ndata <<E\ncheck "other" true\n'
      case $state in 0) echo "check \"kept one\" $STRONG" ;; 1) echo "check \"kept one\" $WEAK" ;;
        2) printf 'check "kept one" %s\n' "$STRONG" "$WEAK" ;; esac
      echo E; }
    echo
  done
  printf 'reset refs/heads/g%s\nfrom :%s\n\n' "$g" $((g * 10 + n))
  for i in $((n - 1)) ${anc[n-1]}; do
    [ "${st[i]}" -lt 2 ] || continue
    for j in ${anc[i]}; do [ "${st[j]}" -ge 2 ] || continue 2; done
    lines+=" ${st[i]}"
  done
  case "$lines" in
    '') echo 1: >&3 ;; *0*1*|*1*0*) echo 3: >&3 ;;
    *0*) echo "0:check \"kept one\" $STRONG" >&3 ;; *) echo "0:check \"kept one\" $WEAK" >&3 ;;
  esac
}
prop_first() {
  local P="$TMP/fvp" g got rc want seen=(0 0 0 0)
  newrepo "$P"; RANDOM=$SEED
  for g in $(seq 0 39); do first_graph "$g"; done > "$TMP/graphs" 3> "$TMP/wants"
  git -C "$P" fast-import --quiet < "$TMP/graphs" || return 1
  g=0
  while IFS= read -r want; do
    git -C "$P" symbolic-ref HEAD "refs/heads/g$g"
    rc=0; got=$(GATE_ROOT=$P first_version_line a_test.sh "kept one") || rc=$?
    [ "$rc:$got" = "$want" ] || { echo "graph $g gave '$rc:$got', not '$want' (GUARD_SEED=$SEED)"; return 1; }
    seen[rc]=$((seen[rc] + 1)); g=$((g+1))
  done < "$TMP/wants"
  [ "$g" -eq 40 ] && [ "${seen[0]}" -ge 5 ] && [ "${seen[1]}" -ge 5 ] && [ "${seen[3]}" -ge 5 ] ||
    { echo "too few of one kind: ${seen[0]} one, ${seen[1]} none, ${seen[3]} two (GUARD_SEED=$SEED)"; return 1; }
}
echo "first version property seed: GUARD_SEED=$SEED"
check "property: over 40 seeded histories the first version is the one line of the commits with no holder among their ancestors, none or two said so" prop_first

prop_owner() {
  local P="$TMP/po-rank" i j n q kind best bestr r hs=() want got b c1 c2 side away seen=()
  newrepo "$P"; mkdir -p "$P/docs/plan"
  git -C "$P" commit -qm base --allow-empty; b=$(git -C "$P" rev-parse HEAD)
  git -C "$P" commit -qm one --allow-empty; c1=$(git -C "$P" rev-parse HEAD)
  git -C "$P" commit -qm two --allow-empty; c2=$(git -C "$P" rev-parse HEAD)
  side=$(git -C "$P" commit-tree "$c2^{tree}" -p "$c2" -m side)
  away=$(git -C "$P" commit-tree "$b^{tree}" -p "$b" -m away)
  RANDOM=$SEED
  for i in $(seq 1 60); do
    q=$c1; [ $((RANDOM % 2)) -eq 0 ] || q=HEAD
    n=$((RANDOM % 4 + 1)); hs=(); best=''; bestr=0
    for ((j = 1; j <= n; j++)); do
      r=1
      case $((RANDOM % 8)) in
        0) kind='' ;;
        1) kind=$(printf %s "$c1" | cut -c1-4) ;;
        2) kind=$side; [ "$q" = HEAD ] || r=2 ;;
        7) kind=$away ;;
        3) kind=$b; r=0 ;;
        4) kind=$c1; r=2 ;;
        5) kind=$c2; r=2 ;;
        *) kind=$(printf %s "$c2" | cut -c1-7); r=2 ;;
      esac
      [ "$q" != HEAD ] || [ "$r" != 2 ] || r=0
      hs+=("$kind"); [ "$r" -le "$bestr" ] || { best=R$j; bestr=$r; }
    done
    got=$(owner_of "$P" "$b" "$q" "${hs[@]}")
    [ "$got" = "$best" ] || { echo "case $i: owner of $q was '$got', not '$best' (GUARD_SEED=$SEED)"; return 1; }
    seen[bestr]=1
  done
  [ "${#seen[@]}" -eq 3 ] || { echo "not every rank won a case (GUARD_SEED=$SEED)"; return 1; }
}
echo "owner property seed: GUARD_SEED=$SEED"
check "property: over 60 seeded sets of rows on one base the first best-ranked row wins, and an uncommitted edit never goes to a head in history" prop_owner

R="$TMP/rec"; newrepo "$R"; git -C "$R" commit -qm base --allow-empty; R0=$(git -C "$R" rev-parse HEAD)
git -C "$R" commit -qm one --allow-empty; R1=$(git -C "$R" rev-parse HEAD); git -C "$R" commit -qm two --allow-empty; R2=$(git -C "$R" rev-parse HEAD)
ITEM=docs/plan/items/FEAT-close/progress.md OTHER=docs/plan/items/.b/progress.md OLD=docs/plan/archive/root-20261224/progress.md
record() { local f="$R/$1"; shift; mkdir -p "${f%/*}"; printf '| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n' > "$f"; while [ $# -gt 0 ]; do based_row "$1" "$2"; echo; shift 2; done >> "$f"; }
clear_records() { rm -rf "$R/docs"; }
record "$ITEM" FEAT-close-T5 "$R0"
check "task_of finds a task in an item's record" test "$(task_of "$R" "$R1")" = FEAT-close-T5
clear_records; record "$OLD" BUG-9-fix1 "$R0"
check "task_of finds a task in an archived record" test "$(task_of "$R" "$R1")" = BUG-9-fix1
clear_records; record docs/plan/archive/items/FEAT-x/progress.md FEAT-x-T1 "$R0"
check "task_of finds a task in an archived item's record" test "$(task_of "$R" "$R1")" = FEAT-x-T1
record "$OTHER" LATER-T1 "$R1"
check "task_of takes the newest base across records" test "$(task_of "$R" "$R2")" = LATER-T1
clear_records; record docs/plan/progress.md TZ "$R0"; record "$ITEM" TB "$R0"
check "task_of breaks a tie between records by the lowest task id" test "$(task_of "$R" "$R1")" = TB
record docs/plan/progress.md TB "$R0"; record "$ITEM" TZ "$R0"
check "task_of breaks that tie the same way once the two records swap places" test "$(task_of "$R" "$R1")" = TB
record docs/plan/progress.md TZ "$R0" TA "$R0"; record "$ITEM" TM "$R0"
check "task_of counts only the first tied row of each record against the other records" test "$(task_of "$R" "$R1")" = TM
record docs/plan/progress.md TM "$R0"; record "$ITEM" TZ "$R0" TA "$R0"
check "task_of does so whichever record holds which rows" test "$(task_of "$R" "$R1")" = TM

clear_records; record docs/plan/progress.md TA "$R0" TA "$R0" TY "$R0"; record "$ITEM" TB "$R0"; record "$OLD"
printf '| slice S1 | accepted | 24/12/2026 |\n' | tee -a "$R/docs/plan/progress.md" >> "$R/$ITEM"
check "doubled_ids accepts records that share only headings and slice rows, and an id repeated inside one record" test -z "$(doubled_ids "$R")"
for twice in "$ITEM" "$OLD"; do
  record "$twice" TA "$R0"
  check "doubled_ids names a task id that is also in $twice" test "$(doubled_ids "$R")" = TA
  record "$twice"
done
printf '| TA | planned |\n' >> "$R/$ITEM"
check "doubled_ids names a task id whose second row has no base" test "$(doubled_ids "$R")" = TA

check "linked_records accepts plain records" test -z "$(linked_records "$R")"
for link in docs docs/plan docs/plan/progress.md docs/plan/items docs/plan/items/FEAT-close "$ITEM" docs/plan/archive docs/plan/archive/root-20261224 "$OLD"; do
  clear_records; record docs/plan/progress.md TA "$R0"; record "$ITEM" TB "$R0"; record "$OLD" TC "$R0"
  rm -rf "$TMP/away"; mv "$R/$link" "$TMP/away"; ln -s "$TMP/away" "$R/$link"
  check "linked_records names a link at $link" test "$(linked_records "$R")" = "$link"
done
check "every progress record here is a plain file in plain folders, with no link" test -z "$(linked_records "$ROOT")"
check "no task id is in two progress records here" test -z "$(doubled_ids "$ROOT")"

clear_records; mkdir -p "$R/tests"; printf 'check "x" true\n' > "$R/tests/a_test.sh"; git -C "$R" add -A; git -C "$R" commit -qm gate; R3=$(git -C "$R" rev-parse HEAD)
printf '# one\n' >> "$R/tests/a_test.sh"; git -C "$R" commit -qam "an item task edits it"
record docs/plan/progress.md TA "$R0"; record "$ITEM" FEAT-close-T5 "$R3"
printf '| 1/1 | S | FEAT-close-T5 | tests/a_test.sh | changed | reason | AC-176 |\n' > "$TMP/rc.md"
check "tasks_unrecorded takes the owning task from an item's record" test -z "$(tasks_unrecorded "$R" "$R3" "$R3" "$TMP/rc.md" "$TMP/gx.txt")"

N="$TMP/pn"; newrepo "$N"; mkdir -p "$N/template/.claude"; printf 'a b_test.sh\tx\n' > "$TMP/gsp.txt"; printf 'x\n' > "$N/tests/a b_test.sh"; git -C "$N" add -A; git -C "$N" commit -qm base
printf 'y\n' >> "$N/tests/a b_test.sh"; : > "$N/template/.claude/é \"q\".md"
check "paths_unrecorded names files with spaces, quotes and non-ASCII letters as they are" test "$(paths_unrecorded "$N" HEAD "$TMP/nr.md" "$TMP/gsp.txt")" = "$(printf '%s\n' 'template/.claude/é "q".md' 'tests/a b_test.sh')"
printf '| 1/1 | S | T | %s | added | reason | AC-1 |\n| 1/1 | S | T | %s | changed | reason | AC-1 |\n' 'template/.claude/é "q".md' 'tests/a b_test.sh' > "$TMP/nm.md"
check "paths_unrecorded accepts them once each has its row" test -z "$(paths_unrecorded "$N" HEAD "$TMP/nm.md" "$TMP/gsp.txt")"

TABBED=$'\t'
for bad in "${TABBED}TA" "TA$TABBED" "T${TABBED}A" - :- :--: Task 'slice TA' .TA _TA 'é1' ''; do
  clear_records; record docs/plan/progress.md TA "$R0"; record "$ITEM" "$bad" "$R1"
  check "a based row in a second record with the id '${bad//$TABBED/<tab>}' owns no commit" test "$(task_of "$R" "$R2")" = TA
  check "unnamed_rows reports the based row with the id '${bad//$TABBED/<tab>}'" test "$(unnamed_rows "$R")" = "$ITEM: | $bad | building | 0 | base: $R1 |"
done
clear_records; record docs/plan/progress.md TB "$R0"; record "$ITEM" - "$R0"
check "a row whose id is a dash does not win a tie with a task" test "$(task_of "$R" "$R1")" = TB
printf '|base: %s\n' "$R1" >> "$R/$ITEM"
check "unnamed_rows reports a based line with no id cell" test "$(unnamed_rows "$R" | tail -1)" = "$ITEM: |base: $R1"
clear_records; record docs/plan/progress.md TA "$R0"; printf '| slice S8 | accepted | 24/12/2026 |\n' >> "$R/docs/plan/progress.md"
check "unnamed_rows accepts headings and a slice row with no base" test -z "$(unnamed_rows "$R")"
printf '| TA2 | database: kept | base: %s |\n' "$R0" >> "$R/docs/plan/progress.md"
check "unnamed_rows accepts a word ending in base: before the base" test -z "$(unnamed_rows "$R")"
unended() { local f="$R/$1"; shift; mkdir -p "${f%/*}"; printf "$@" > "$f"; }
clear_records; unended docs/plan/progress.md %s "$(based_row TA "$R0")"; record "$ITEM" TB "$R1"
check "a record with no final newline does not swallow the next record's first row" test "$(task_of "$R" "$R2")" = TB
unended "$ITEM" %s "$(based_row TB "$R1")"; unended "$OTHER" ''; unended "$OLD" %s "$(based_row TC "$R1")"
check "no row is lost across empty records and records that all lack a final newline" test "$(record_bases "$R" | cut -f2 | sort | tr '\n' ' ')" = "TA TB TC "
unended "$ITEM" %s "$(based_row TA "$R1")"
check "doubled_ids reads records with no final newline" test "$(doubled_ids "$R")" = TA
unended docs/plan/progress.md %s "$(based_row - "$R0")"; unended "$ITEM" %s "$(based_row - "$R1")"
check "unnamed_rows keeps its reports apart for records with no final newline" test "$(unnamed_rows "$R" | grep -c .)" = 2

clear_records; record docs/plan/progress.md TA "$R0"; unended "$ITEM" '| Task | Status |\r\n%s\r\n' "$(based_row TB "$R1")"
check "a record with CRLF line ends is read like any other" test "$(task_of "$R" "$R2")$(unnamed_rows "$R")" = TB
while IFS='|' read -r what text; do
  unended "$ITEM" "${text//SHA/$R1}\n"
  check "unnamed_rows reports $what" test "$(unnamed_rows "$R" | grep -ac .)" = 1
done <<'ROWS'
an indented based row|  \x7c TB \x7c building \x7c base: SHA \x7c
a quoted based row|> \x7c TB \x7c building \x7c base: SHA \x7c
a based row behind a byte order mark|\xef\xbb\xbf\x7c TB \x7c building \x7c base: SHA \x7c
a based row with no leading pipe|TB \x7c building \x7c base: SHA \x7c
two based rows joined on one line|\x7c TB \x7c base: SHA \x7c\x7c TC \x7c base: SHA \x7c
a based row behind a lone carriage return|\x7c TB \x7c planned \x7c\r\x7c TC \x7c base: SHA \x7c
a line holding a NUL byte, as UTF-16 does|\x7c\0T\0B\0 \0\x7c\0
ROWS
check "every progress row with a base names a task here" test -z "$(unnamed_rows "$ROOT")"

printf '| TA | planned \377 |\n' > "$TMP/byte"; clear_records; record docs/plan/progress.md TA "$R0"; record "$ITEM"; cat "$TMP/byte" >> "$R/$ITEM"
check "doubled_ids reads a row holding a byte that is not UTF-8" test "$(LC_ALL=C.UTF-8; export LC_ALL; doubled_ids "$R")" = TA
printf '| TZ | \377 | base: %s | \377\n' "$R1" >> "$R/$ITEM"
check "progress_bases reads a based row holding a byte that is not UTF-8" test "$(LC_ALL=C.UTF-8; export LC_ALL; progress_bases "$R/$ITEM" | cut -f1)" = TZ

clear_records; record docs/plan/progress.md TA "$R0"; record "$ITEM" TB "$R0"
record docs/plan/items/progress.md TC "$R0"; record docs/plan/items/FEAT-close/notes/progress.md TD "$R0"
check "record_files reads an item's record only directly inside its folder" test "$(record_files "$R" | tr '\0' ' ')" = "docs/plan/progress.md $ITEM "
check "the guard drops an inherited row cache before it reads any record" test "$(ROWS_READ=x bash -c "$(sed -n '1,/^TMP=\$(mktemp -d)/p' "$ROOT/tests/harness_guard_test.sh")"$'\necho "end:${ROWS_READ-}"')" = end:

prop_ids() {
  local i j n id cell ok row got want LC_ALL=C named=0 refused=0
  local chars=(a Z 7 . _ - : ' ' "$TABBED" $'\r' $'\377' é Task)
  RANDOM=$SEED
  for i in $(seq 1 60); do
    id=''; n=$((RANDOM % 4)); [ $((RANDOM % 2)) -eq 0 ] || id=T
    for ((j = 0; j < n; j++)); do id+=${chars[RANDOM % ${#chars[@]}]}; done
    cell=${id#"${id%%[! ]*}"}; cell=${cell%"${cell##*[! ]}"}
    ok=0; [[ $cell =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && $cell != Task ]] && ok=1
    clear_records; record docs/plan/progress.md "$id" "$R0"; record "$ITEM" "$id" "$R0"
    got="$(task_of "$R" "$R1")|$(doubled_ids "$R")|$(unnamed_rows "$R" | grep -ac .)"
    want='||2'; [ "$ok" -eq 0 ] || want="$cell|$cell|0"
    [ "$got" = "$want" ] || { printf 'case %s: id %q gave %q, not %q (GUARD_SEED=%s)\n' "$i" "$id" "$got" "$want" "$SEED"; return 1; }
    if [ "$ok" -eq 1 ]; then named=$((named+1)); else refused=$((refused+1)); fi
  done
  [ "$named" -ge 10 ] && [ "$refused" -ge 10 ] || { echo "too few of one kind: $named named, $refused refused (GUARD_SEED=$SEED)"; return 1; }
}
echo "task id property seed: GUARD_SEED=$SEED"
check "property: over 60 seeded ids, both readers see the same id or neither does, and a based row without one is reported" prop_ids

shuffled() { local a=("$@") i j t; for ((i = ${#a[@]} - 1; i > 0; i--)); do j=$((RANDOM % (i + 1))); t=${a[i]}; a[i]=${a[j]}; a[j]=$t; done; SHUFFLED=("${a[@]}"); }
write_record() { local f="$1/$2"; shift 2; mkdir -p "${f%/*}"; printf '%s\n' "$@" > "$f"; [ $((RANDOM % 2)) -eq 0 ] || printf %s "$(cat "$f")" > "$f"; }
SPOTS=(docs/plan/progress.md docs/plan/items/FEAT-a/progress.md docs/plan/items/BUG-2/progress.md docs/plan/archive/root-20261224/progress.md docs/plan/archive/items/FEAT-z/progress.md)
deal() { local k=$1 row; shift; PARTS=(); for row; do PARTS[RANDOM % k]+="$row"$'\n'; done; }
place() {
  local dir=$1 p j=0; shift
  rm -rf "$dir/docs"; shuffled "${SPOTS[@]}"
  for p; do write_record "$dir" "${SHUFFLED[j]}" "${p%$'\n'}"; j=$((j+1)); done
}
owners() { local q out=''; for q in "${QUERIES[@]}"; do out+="$(task_of "$P" "$q"),"; done; printf '%s' "$out"; }
prop_split() {
  local P="$TMP/ps-split" i j n k b b0 b1 c1 c2 side away rows ids bases heads PARTS one two each sorted fwd rev got QUERIES tied=0 clear=0
  newrepo "$P"; git -C "$P" commit -qm b0 --allow-empty; b0=$(git -C "$P" rev-parse HEAD)
  git -C "$P" commit -qm b1 --allow-empty; b1=$(git -C "$P" rev-parse HEAD)
  git -C "$P" commit -qm c1 --allow-empty; c1=$(git -C "$P" rev-parse HEAD)
  git -C "$P" commit -qm c2 --allow-empty; c2=$(git -C "$P" rev-parse HEAD)
  side=$(git -C "$P" commit-tree "$c2^{tree}" -p "$c2" -m side); away=$(git -C "$P" commit-tree "$b1^{tree}" -p "$b1" -m away)
  bases=("$b0" "$b1" "$b1"); heads=('' "$c1" "$c2" "$side" "$away" "$(printf %s "$c2" | cut -c1-7)")
  QUERIES=("$c1" "$c2" HEAD)
  RANDOM=$SEED
  for i in $(seq 1 30); do
    n=$((RANDOM % 4 + 2)); shuffled T9 T10 FEAT-close-T5 BUG-9-fix1 S1.2 a-T1; ids=("${SHUFFLED[@]:0:n}"); rows=()
    for ((j = 0; j < n; j++)); do
      k=${heads[RANDOM % ${#heads[@]}]}; b=${bases[RANDOM % 3]}; rows+=("$(based_row "${ids[j]}" "$b" "$k")")
    done
    rm -rf "$P/docs"; write_record "$P" docs/plan/progress.md "${rows[@]}"; fwd=$(owners)
    write_record "$P" docs/plan/progress.md "$(printf '%s\n' "${rows[@]}" | tac)"; rev=$(owners)
    write_record "$P" docs/plan/progress.md "$(printf '%s\n' "${rows[@]}" | LC_ALL=C sort -t'|' -k2,2)"; sorted=$(owners)
    deal $((RANDOM % 4 + 2)) "${rows[@]}"
    for got in one two; do
      place "$P" "${PARTS[@]}"
      printf -v "$got" %s "$(owners)"
    done
    rm -rf "$P/docs"; for ((j = 0; j < n; j++)); do write_record "$P" "docs/plan/items/i$j/progress.md" "${rows[j]}"; done; each=$(owners)
    [ "$one" = "$two" ] || { echo "case $i: moving the parts changed $one to $two (GUARD_SEED=$SEED)"; return 1; }
    [ "$each" = "$sorted" ] || { echo "case $i: a row a folder gave $each, one record in id order $sorted (GUARD_SEED=$SEED)"; return 1; }
    if [ "$fwd" = "$rev" ]; then
      clear=$((clear+1))
      [ "$one" = "$fwd" ] && [ "$each" = "$fwd" ] || { echo "case $i: no tie, yet splitting changed $fwd to $one, $each (GUARD_SEED=$SEED)"; return 1; }
    else tied=$((tied+1)); fi
  done
  [ "$clear" -ge 5 ] && [ "$tied" -ge 5 ] || { echo "too few of one kind: $clear untied, $tied tied (GUARD_SEED=$SEED)"; return 1; }
}
echo "record split property seed: GUARD_SEED=$SEED"
check "property: over 30 seeded records, splitting one across folders keeps every commit's task unless two rows tie, and then the lowest id wins wherever the parts lie" prop_split

change_row() { printf '| 1/12 | S | %s | %s | %s | %s | AC-1 |' "${1:-TA}" "${2:-docs/a.md}" "${3:-changed}" "${4-why}"; }
put() { local f="$R/$1"; shift; mkdir -p "${f%/*}"; printf '%b\n' "$@" > "$f"; }
table() { local f=$1; shift; put "$f" "$TABLE_HEADER" '|---|---|---|---|---|---|---|' "$@"; }
ITEM_T=docs/harness-changes/FEAT-a.md
fresh_changes() { rm -rf "$R/docs"; table "$MAIN_CHANGES"; }
faults() { stray_changes "$1"; item_faults "$1"; line_faults "$1"; linked_changes "$1"; }
R="$TMP/hc"; fresh_changes
check "the harness-changes checks accept a repo with no item folder" test -z "$(faults "$R")"
table "$ITEM_T" "$(change_row)"; table docs/harness-changes/.b.md; table docs/harness-changes/BUG-2.x_1.md '# rows for BUG-2' '' "$(change_row TB docs/b.md added '')"
sed -i 's/$/\r/' "$R/docs/harness-changes/BUG-2.x_1.md"; table "$MAIN_CHANGES" "$(change_row TA 'docs/é.md' changed 'a `x \\| y` | pipe and a back\\\\slash')"
check "the harness-changes checks accept valid item files, CRLF, non-ASCII text and a pipe inside a reason" test -z "$(faults "$R")"

for link in docs "$MAIN_CHANGES" docs/harness-changes "$ITEM_T"; do
  fresh_changes; table "$ITEM_T" "$(change_row)"
  rm -rf "$TMP/away"; mv "$R/$link" "$TMP/away"; ln -s "$TMP/away" "$R/$link"
  check "linked_changes names a link at $link" test "$(linked_changes "$R")" = "$link"
done
for bad in 'a b.md' ..md ...md .md é.md notes.txt FEAT-a FEAT-a.MD 'x\ny.md' sub/FEAT-a.md; do
  fresh_changes; table "docs/harness-changes/$(printf '%b' "$bad")" "$(change_row)"
  check "stray_changes reports $bad" test -n "$(stray_changes "$R")"
done
fresh_changes; mkdir -p "$R/docs/harness-changes/FEAT-b.md"
check "stray_changes reports a folder named like an item file" test "$(stray_changes "$R")" = docs/harness-changes/FEAT-b.md
fresh_changes; table docs/harness-changes "$(change_row)"
check "stray_changes reports a file where the item folder should be" test "$(stray_changes "$R")" = docs/harness-changes

for text in "Baseline: $MISSING" "  Baseline: $MISSING" "\xef\xbb\xbfBaseline: $MISSING" 'Baseline: x'; do
  fresh_changes; table "$ITEM_T" "$text"
  check "item_faults reports the item file line '${text/$MISSING/<sha>}'" test "$(item_faults "$R")" = "$ITEM_T: holds a Baseline line"
done
fresh_changes; put "$ITEM_T" "$(change_row)"
check "item_faults reports an item file with no table header" test "$(item_faults "$R")" = "$ITEM_T: has no table header"
: > "$R/$ITEM_T"
check "item_faults reports an empty item file" test "$(item_faults "$R")" = "$ITEM_T: has no table header"

ROW=$(change_row)
while IFS='~' read -r what text; do
  for f in "$MAIN_CHANGES" "$ITEM_T"; do
    fresh_changes; table "$f" "${text//ROW/$ROW}"
    check "line_faults reports $what in $f" test "$(line_faults "$R" | grep -ac .)" = 1
  done
done <<'BAD'
a tab inside a cell~| 1/12\t| S | TA | docs/a.md | changed | why | AC-1 |
a row behind a tab~\tROW
a lone carriage return~ROW\rROW
a NUL byte~| 1/12 | S | TA | docs/a\x00.md | changed | why | AC-1 |
a byte order mark~\xef\xbb\xbfROW
a byte order mark inside a cell~| 1/12 | S | TA | \xef\xbb\xbfdocs/a.md | changed | why | AC-1 |
an indented row~  ROW
a quoted row~> ROW
a row with no leading pipe~1/12 | S | TA | docs/a.md | changed | why | AC-1 |
two rows joined on one line~ROWROW
a row joined to a row with no closing pipe~| 1/12 | S | TA | x | changed | why | AC-1| 2/12/2026 | S |
BAD

fresh_changes; printf '%s' "$(cat "$R/$MAIN_CHANGES")"$'\n'"$(change_row TA docs/main.md)" > "$R/$MAIN_CHANGES"
table "$ITEM_T"; printf '%s' "$(change_row TB docs/item.md)" > "$R/$ITEM_T"
table docs/harness-changes/BUG-2.md "$(change_row TB docs/two.md)"; join_changes "$R" > "$TMP/joined.md"
for p in main item two; do
  check "a file with no final newline does not swallow the next file's row (docs/$p.md)" row_has "$TMP/joined.md" "docs/$p.md" changed
done
fresh_changes; table "$ITEM_T" '| 1/12 | S | TA | docs/a.md | changed |\r'; join_changes "$R" > "$TMP/joined.md"
check "a carriage return at a line's end is not read as a reason" test -z "$(row_has "$TMP/joined.md" docs/a.md changed && echo found)"

check "no harness-changes file or folder here is a link" test -z "$(linked_changes "$ROOT")"
check "everything in docs/harness-changes here is a file named <id>.md" test -z "$(stray_changes "$ROOT")"
check "every item file here has the table header and no Baseline line" test -z "$(item_faults "$ROOT")"
check "every line of the harness-changes files here is read as written" test -z "$(line_faults "$ROOT")"

answers() {
  local item task
  join_changes "$1" > "$TMP/joined.md"
  for item in docs/a.md docs/b.md 'gone one'; do
    for task in '' TA TB; do row_has "$TMP/joined.md" "$item" 'changed|added' "$task" && printf 1 || printf 0; done
    row_has "$TMP/joined.md" "$item" && printf 1 || printf 0
  done
  printf ' %s' "$(faults "$1" | grep -ac .)"
}
prop_rows() {
  local R="$TMP/hcp" i j n row whole split f spots rows part ok=0 bad=0
  local items=(docs/a.md docs/b.md 'check: gone one') changes=(changed added removed) tasks=(TA TB)
  spots=("$MAIN_CHANGES" docs/harness-changes/FEAT-a.md docs/harness-changes/BUG-2.md docs/harness-changes/S9.md)
  RANDOM=$SEED
  for i in $(seq 1 30); do
    n=$((RANDOM % 4 + 1)); rows=()
    for ((j = 0; j < n; j++)); do
      row=$(change_row "${tasks[RANDOM % 2]}" "${items[RANDOM % 3]}" "${changes[RANDOM % 3]}" "$([ $((RANDOM % 3)) -eq 0 ] || echo why)")
      case $((RANDOM % 16)) in
        0) row="\t$row" ;; 1) row="  $row" ;; 2) row="\xef\xbb\xbf$row" ;; 3) row="$row$row" ;;
        4) row=${row/ S / S\\r } ;; 5) row=${row/ S / S\\t } ;; 6) row=${row/ S / S\\x00 } ;;
      esac
      rows+=("$row")
    done
    fresh_changes; table "$MAIN_CHANGES" "${rows[@]}"; whole=$(answers "$R")
    fresh_changes; part=(); for ((j = 0; j < n; j++)); do part[RANDOM % 4]+="${rows[j]}"$'\n'; done
    for j in "${!part[@]}"; do
      f=${spots[j]}; mapfile -t split < <(printf %s "${part[j]}"); table "$f" "${split[@]}"
      [ $((RANDOM % 2)) -eq 0 ] || sed -i 's/$/\r/' "$R/$f"
      [ $((RANDOM % 2)) -eq 0 ] || truncate -s -1 "$R/$f"
    done
    [ $((RANDOM % 2)) -eq 0 ] || sed -i 's/\r$//' "$R/$MAIN_CHANGES"
    split=$(answers "$R")
    [ "$split" = "$whole" ] || { echo "case $i: one table gave $whole, split files $split (GUARD_SEED=$SEED)"; return 1; }
    if [ "${whole##* }" = 0 ]; then ok=$((ok+1)); else bad=$((bad+1)); fi
  done
  [ "$ok" -ge 5 ] && [ "$bad" -ge 5 ] || { echo "too few of one kind: $ok clean, $bad faulty (GUARD_SEED=$SEED)"; return 1; }
}
echo "row split property seed: GUARD_SEED=$SEED"
check "property: over 30 seeded tables, rows split across files are accepted and found exactly as in one table" prop_rows
slow_ancestor_counts() {
  local root=$1 c=$2 b; shift 2
  for b; do
    { [ "$c" = HEAD ] || [ "$b" != "$(git -C "$root" rev-parse "$c")" ]; } && git -C "$root" merge-base --is-ancestor "$b" "$c" 2>/dev/null &&
      printf '%s %s\n' "$b" "$(git -C "$root" rev-list --count "$b")"
  done
  return 0
}
slowly() { ( ancestor_counts() { slow_ancestor_counts "$@"; }; "$@" ); }
prop_lookup() {
  local P h s i j n q b kind commits parents odd pool bases rows got want tag tree PARTS QUERIES first moved seen=()
  RANDOM=$SEED
  for h in 1 2; do
    P="$TMP/pl$h"; newrepo "$P"; mkdir -p "$P/docs/plan"; commits=()
    for i in 0 1 2 3 4 5 6 7 8; do
      parents=()
      [ "$i" -eq 0 ] || parents=("${commits[RANDOM % i]}")
      [ "$i" -lt 2 ] || [ $((RANDOM % 3)) -ne 0 ] || { b=${commits[RANDOM % i]}; [ "$b" = "${parents[0]}" ] || parents+=("$b"); }
      commits+=("$(mk_commit "$P" 100644 "$h $i" "c$i" "${parents[@]}")")
    done
    git -C "$P" reset -q --hard "${commits[8]}"; mkdir -p "$P/docs/plan"
    git -C "$P" tag -a t -m t "${commits[RANDOM % 8]}"; tag=$(git -C "$P" rev-parse t); tree=$(git -C "$P" rev-parse 'HEAD^{tree}')
    odd=("$tag" "$MISSING" "$tree"); pool=("${commits[@]}" "${commits[@]}" "${odd[@]}")
    for s in 1 2 3 4 5; do
      n=$((RANDOM % 6 + 2)); bases=(); rows=(); b=${odd[s-1]-${pool[RANDOM % ${#pool[@]}]}}
      for ((j = 1; j <= n; j++)); do
        [ "$j" -eq 1 ] || [ $((RANDOM % 2)) -eq 0 ] || b=${pool[RANDOM % ${#pool[@]}]}
        q=${commits[RANDOM % 9]}
        case $((RANDOM % 6)) in
          0) kind='' ;;
          1) kind=${q:0:4} ;;
          2) kind=${q:0:7} ;;
          3) kind=$MISSING ;;
          *) kind=$q ;;
        esac
        i=R$j; [ $((RANDOM % 12)) -ne 0 ] || i=''
        bases+=("$b"); rows+=("$(based_row "$i" "$b" "$kind")")
      done
      deal 3 "${rows[@]}"; place "$P" "${PARTS[@]}"
      QUERIES=("${commits[@]}" HEAD); first=$(owners)
      for q in "${QUERIES[@]}"; do
        want=$(slow_ancestor_counts "$P" "$q" "${bases[@]}"); got=$(ancestor_counts "$P" "$q" "${bases[@]}")
        [ "$got" = "$want" ] || { echo "history $h set $s: counts for $q differ (GUARD_SEED=$SEED)"; return 1; }
        want=$(slowly task_of "$P" "$q"); got=$(task_of "$P" "$q")
        [ "$got" = "$want" ] || { echo "history $h set $s: owner of $q was '$got', not '$want' (GUARD_SEED=$SEED)"; return 1; }
        seen[${#want}>0]=1
        moved=$(GIT_FAILS_WITH=128 git_failing merge-base task_of "$P" "$q")
        [ -z "$moved" ] || [ "$moved" = "$got" ] || { echo "history $h set $s: a failing merge-base named '$moved' for $q, not '$got' (GUARD_SEED=$SEED)"; return 1; }
      done
      want=$(slowly tasks_unrecorded "$P" "${commits[0]}" "${commits[0]}" "$TMP/nr.md" "$TMP/gx.txt")
      got=$(tasks_unrecorded "$P" "${commits[0]}" "${commits[0]}" "$TMP/nr.md" "$TMP/gx.txt")
      [ -n "$want" ] && [ "$got" = "$want" ] || { echo "history $h set $s: tasks_unrecorded differs (GUARD_SEED=$SEED)"; return 1; }
      place "$P" "${PARTS[@]}"
      [ "$(owners)" = "$first" ] || { echo "history $h set $s: moving the records changed an owner (GUARD_SEED=$SEED)"; return 1; }
    done
  done
  [ "${#seen[@]}" -eq 2 ] || { echo "no case with an owner, or none without (GUARD_SEED=$SEED)"; return 1; }
}
echo "lookup property seed: GUARD_SEED=$SEED"
check "property: over seeded histories and rows the lookup and the owner of each commit and HEAD equal those from asking git about one base at a time" prop_lookup

git_calls() {
  : > "$TMP/calls"
  ( git() { printf '%s\n' "$*" >> "$TMP/calls"; command git "$@"; }; "$@" >/dev/null )
  wc -l < "$TMP/calls"
}
Y="$TMP/gc"; newrepo "$Y"; mkdir -p "$Y/docs/plan"; YC=()
for n in 0 1 2 3 4; do
  printf '%s\n' "$n" > "$Y/tests/a_test.sh"; printf '%s\n' "$n" > "$Y/tests/b_test.sh"; git -C "$Y" add -A; git -C "$Y" commit -qm "c$n"; YC+=("$(git -C "$Y" rev-parse HEAD)")
done
printf 'a_test.sh\tx\nb_test.sh\tx\n' > "$TMP/gy.txt"
y_calls() {
  local n
  for ((n = 0; n < $1; n++)); do rows_on "${YC[0]}" ''; rows_on "${YC[1]}" ''; rows_on "${YC[2]}" ''; done > "$Y/docs/plan/progress.md"
  git_calls tasks_unrecorded "$Y" "${YC[0]}" "${YC[0]}" "$TMP/nr.md" "$TMP/gy.txt"
}
YONE=$(y_calls 1)
check "tasks_unrecorded runs no more git commands for ten times the rows" test "$(y_calls 10)" = "$YONE"
check "tasks_unrecorded counts each distinct base once, whatever the number of commits" test "$(grep -c 'rev-list --count' "$TMP/calls")" = 3
check "tasks_unrecorded looks a commit up once, whatever the number of files it changed" test "$(grep -c "rev-list ${YC[3]}\$" "$TMP/calls")" = 1
check "tasks_unrecorded reports every gate file one commit changed" test "$(tasks_unrecorded "$Y" "${YC[0]}" "${YC[0]}" "$TMP/nr.md" "$TMP/gy.txt" | cut -f2 | sort -u | tr '\n' ' ')" = "a_test.sh b_test.sh "
printf 'other_test.sh\tx\n' > "$TMP/gn.txt"
git_calls tasks_unrecorded "$Y" "${YC[0]}" "${YC[0]}" "$TMP/nr.md" "$TMP/gn.txt" >/dev/null
check "tasks_unrecorded looks no commit up when none of its files needs an owner" test "$(grep -c "rev-list ${YC[3]}\$" "$TMP/calls")" = 0
rows_on "$I0" '' > "$I/docs/plan/progress.md"
check "task_of gives no owner when git cannot list the commit's ancestors, though it counts the bases" test -z "$(git_failing "rev-list $I1" task_of "$I" "$I1")"
check "task_of names the row when git answers" test "$(task_of "$I" "$I1")" = R1
for word in rev-parse rev-list cat-file; do
  check "task_of gives no owner when git $word fails, even with output" test -z "$(git_failing "$word" task_of "$I" "$I1")"
done
{ rows_on "$I0" ''; rows_on "$I1" ''; } > "$I/docs/plan/progress.md"
check "task_of gives no owner, not an older base's, when one base cannot be counted" test -z "$(git_failing "$I1" task_of "$I" "$I2")"
other_repo() { local -A base_commit=([$I0]=$MISSING) base_count=([$I0]=9); local resolved_for=elsewhere; ancestor_counts "$I" "$I1" "$I0"; }
check "the lookup reuses nothing resolved for another repository" test "$(other_repo)" = "$I0 1"
rows_on "$I0" "$I0" "$I1" > "$I/docs/plan/progress.md"
for word in merge-base HEAD "--is-ancestor $I1"; do
  check "task_of gives no owner, not the next best row, when a git call with ${word//$I1/<commit>} fails with 128" test -z "$(GIT_FAILS_WITH=128 git_failing "$word" task_of "$I" "$I1")"
done
rows_on "$I0" '' "$I1" > "$I/docs/plan/progress.md"
check "task_of gives no owner when only the first merge-base call on a head fails, though the second answers" test -z "$(GIT_FAILS_WITH=128 git_failing "$I1 $I1" task_of "$I" "$I1")"
for kind in "$MISSING" "$(git -C "$I" rev-parse "$I1^{tree}")"; do
  rows_on "$I0" "$kind" > "$I/docs/plan/progress.md"
  check "task_of reads a head that git says is no commit here as no head, also when merge-base fails on it (${kind:0:7})" test "$(GIT_FAILS_WITH=128 git_failing merge-base task_of "$I" "$I1")" = R1
  check "task_of prefers that head to one that excludes the commit (${kind:0:7})" test "$(owner_of "$I" "$I0" "$I1" "$I0" "$kind")" = R2
done
unsure() ( git_failing cat-file head_rank "$I" "$I1" "$MISSING"; [ $? -eq 3 ] )
check "head_rank cannot tell when merge-base fails and git does not answer what the head is" unsure
ambiguous() {
  git() { case " $* " in *" merge-base "*) return 128 ;; *" cat-file "*) echo "x ambiguous" ;; *) command git "$@" ;; esac; }
  head_rank "$I" "$I1" "${I1:0:7}"; [ $? -eq 1 ]
}
check "head_rank reads a head that git calls ambiguous as no head" eval '(ambiguous)'
lock_owner() { rows_on "$I0" "$2" "$3" > "$I/docs/plan/progress.md"; change_unrecorded "$I" "$TMP/nr.md" "$1" "$LOCK_LIST"; }
two_lookups() { lock_owner "$I1" "$I1" ''; lock_owner "$I1" "$I0" "$I1"; }
check "change_unrecorded keeps no owner from an earlier call, so a changed progress.md is read again" test "$(two_lookups)" = "$(printf 'R1\t%s\nR2\t%s' "$LOCK_LIST" "$LOCK_LIST")"
check "task_of gives no owner for a commit that cannot be read" test -z "$(task_of "$I" "$MISSING")"
: > "$I/docs/plan/progress.md"
check "task_of gives no owner for an empty progress.md" test -z "$(task_of "$I" "$I1")"
rm "$I/docs/plan/progress.md"
check "task_of gives no owner without a progress.md" test -z "$(task_of "$I" "$I1")"

no_errors() { ! grep -aE '^(fatal|error):|: line [0-9]+: ' "$1"; }
check "no step reported an error: a failed fixture commit or an unset variable can leave a check passing on nothing" no_errors "$TMP/stderr"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
