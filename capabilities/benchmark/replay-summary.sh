#!/usr/bin/env bash
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/../_lib/spend.sh"
source "$HERE/../_lib/measures.sh"

usage() { echo "usage: replay-summary.sh <runs root> [--task ET-n]" >&2; exit 2; }

emit_rows() {
  local root="$1" task="$2" d name f
  for d in "$root"/*/; do
    d="${d%/}"; name="${d##*/}"
    [ ! -L "$d" ] && [[ "$name" =~ $EVAL_RUN_DIR_RE ]] || continue
    [ -z "$task" ] || [ "${BASH_REMATCH[1]}" = "$task" ] || continue
    f="$d/measures.tsv"
    if [ -f "$f" ] && [ ! -L "$f" ]; then
      { printf '%s\t-\t-\n' "$name"; measures_last "$f" | LC_ALL=C awk -F'\t' -v id="$name" -v re="$SPEND_NUM_RE" '{print id "\t" $1 "\t" ($2 ~ re ? $2 : "unknown")}'; }
    else
      printf '%s\t-\t-\n' "$name"
    fi
  done
}

aggregate() {
  LC_ALL=C awk -F'\t' -v gre="^${EVAL_TASK_ID}-(before|after)" "$SPEND_AWK_SHOW"'
    function val(r, spec,   n, parts, i, t) {
      n = split(spec, parts, "+"); t = 0
      for (i = 1; i <= n; i++) { if (!((r, parts[i]) in v) || v[r, parts[i]] == "unknown") return "unknown"; t += v[r, parts[i]] }
      return t
    }
    function stat(g, spec, mode,   i, k, n, x, a, j, t) {
      n = 0
      for (i = 1; i <= nr[g]; i++) { x = val(run[g, i], spec); if (x == "unknown") return "unknown"; a[++n] = x + 0 }
      for (i = 2; i <= n; i++) { t = a[i]; for (j = i - 1; j >= 1 && a[j] > t; j--) a[j + 1] = a[j]; a[j + 1] = t }
      if (mode == "median") x = (n % 2) ? a[(n + 1) / 2] : (a[n / 2] + a[n / 2 + 1]) / 2
      else { x = 0; for (i = 1; i <= n; i++) x += a[i]; if (mode == "mean") x /= n }
      return show(x)
    }
    { if (!($1 in seen)) { seen[$1] = 1; match($1, gre); g = substr($1, 1, RLENGTH); if (!(g in ng)) { ng[g] = 1; groups[++gn] = g }; run[g, ++nr[g]] = $1 }
      if ($2 != "-") v[$1, $2] = $3 }
    END {
      for (i = 1; i <= gn; i++) {
        g = groups[i]; split(g, p, "-")
        printf "%09d %d | %s-%s | %s | %d | %s | %s | %s | %s | %s | %s | %s | %s | %s |\n", p[2], (p[3] == "before" ? 0 : 1), p[1], p[2], p[3], nr[g],
          stat(g, "build_cost_usd+auditor_cost_usd", "median"), stat(g, "wall_secs", "median"), stat(g, "rounds", "mean"),
          stat(g, "inharness_findings", "mean"), stat(g, "auditor_cr+auditor_sr", "mean"), stat(g, "auditor_simplify", "mean"),
          stat(g, "dup_blocks", "mean"), stat(g, "checks_passed", "sum"), stat(g, "checks_run", "sum")
      }
    }'
}

main() {
  local root="" task=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --task) [ $# -ge 2 ] && [[ "$2" =~ $EVAL_TASK_RE ]] || usage; task="$2"; shift 2 ;;
      -*) usage ;;
      *) [ -z "$root" ] || usage; root="$1"; shift ;;
    esac
  done
  [ -n "$root" ] && [ -d "$root" ] || usage
  echo "| Task | Arm | Runs | Median cost USD | Median wall secs | Mean rounds | Inharness findings | Auditor findings | Simplify findings | Dup blocks | Checks passed | Checks run |"
  echo "|---|---|---|---|---|---|---|---|---|---|---|---|"
  emit_rows "$root" "$task" | LC_ALL=C sort | aggregate | LC_ALL=C sort | sed 's/^[0-9]* [01] //'
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then main "$@"; fi
