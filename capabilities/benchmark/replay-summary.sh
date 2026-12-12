#!/usr/bin/env bash
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/../_lib/spend.sh"

usage() { echo "usage: replay-summary.sh <runs root> [--task ET-n]" >&2; exit 2; }
RUN_DIR_RE='^(ET-[0-9]+)-(before|after)-[0-9]+$'
TASK_RE='^ET-[0-9]+$'

emit_rows() {
  local root="$1" task="$2" d name f
  for d in "$root"/*/; do
    d="${d%/}"; name="${d##*/}"
    [ ! -L "$d" ] && [[ "$name" =~ $RUN_DIR_RE ]] || continue
    [ -z "$task" ] || [ "${BASH_REMATCH[1]}" = "$task" ] || continue
    f="$d/measures.tsv"
    if [ -f "$f" ] && [ ! -L "$f" ]; then
      LC_ALL=C awk -F'\t' -v id="$name" -v re="$SPEND_NUM_RE" 'BEGIN{print id "\t-\t-"} NF == 2 && $1 ~ /^[a-z_]+$/ {print id "\t" $1 "\t" ($2 ~ re ? $2 : "unknown")}' "$f"
    else
      printf '%s\t-\t-\n' "$name"
    fi
  done
}

aggregate() {
  LC_ALL=C awk -F'\t' '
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
      return sprintf("%.4f", int(x * 10000 + 0.000001) / 10000)
    }
    function tidy(s) { if (s == "unknown") return s; sub(/0+$/, "", s); sub(/\.$/, "", s); return s }
    { if (!($1 in seen)) { seen[$1] = 1; match($1, /^ET-[0-9]+-(before|after)/); g = substr($1, 1, RLENGTH); if (!(g in ng)) { ng[g] = 1; groups[++gn] = g }; run[g, ++nr[g]] = $1 }
      if ($2 != "-") v[$1, $2] = $3 }
    END {
      for (i = 1; i <= gn; i++) {
        g = groups[i]; split(g, p, "-")
        printf "%09d %d | ET-%s | %s | %d | %s | %s | %s | %s | %s | %s | %s | %s | %s |\n", p[2], (p[3] == "before" ? 0 : 1), p[2], p[3], nr[g],
          tidy(stat(g, "build_cost_usd+auditor_cost_usd", "median")), tidy(stat(g, "wall_secs", "median")), tidy(stat(g, "rounds", "mean")),
          tidy(stat(g, "inharness_findings", "mean")), tidy(stat(g, "auditor_cr+auditor_sr", "mean")), tidy(stat(g, "auditor_simplify", "mean")),
          tidy(stat(g, "dup_blocks", "mean")), tidy(stat(g, "checks_passed", "sum")), tidy(stat(g, "checks_run", "sum"))
      }
    }'
}

main() {
  local root="" task=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --task) [ $# -ge 2 ] && [[ "$2" =~ $TASK_RE ]] || usage; task="$2"; shift 2 ;;
      -*) usage ;;
      *) [ -z "$root" ] || usage; root="$1"; shift ;;
    esac
  done
  [ -n "$root" ] && [ -d "$root" ] || usage
  emit_rows "$root" "$task" | LC_ALL=C sort | aggregate | LC_ALL=C sort | sed 's/^[0-9]* [01] //'
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then main "$@"; fi
