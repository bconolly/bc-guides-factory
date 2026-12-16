#!/usr/bin/env bash
SPEND_TARGET_FRACTION=0.7
SPEND_RUN_CAP_USD=5
SPEND_RATE_MIN=1.2
SPEND_RATE_MAX=2.0
SPEND_RUN_ID_RE='^[A-Za-z0-9][A-Za-z0-9._-]*$'
SPEND_NUM_RE='^[0-9]+([.][0-9]+)?$'
SPEND_INT_RE='^[0-9]+$'
SPEND_EPS=0.0000001
SPEND_TOTAL_AUD=""
SPEND_ARMS=""

spend_num() { [[ "$1" =~ $SPEND_NUM_RE ]]; }
spend_int() { [[ "$1" =~ $SPEND_INT_RE ]]; }
SPEND_AWK_SHOW='function show(x,   s) { if (x == "unknown") return x; s = sprintf("%.4f", int(x * 10000 + 0.000001) / 10000); sub(/0+$/, "", s); sub(/\.$/, "", s); return s }'
spend_show() { awk -v x="$1" "$SPEND_AWK_SHOW"' BEGIN{print show(x)}'; }
spend_deny() { echo "refused: $1" >&2; return 2; }
spend_positive() { spend_num "$1" && awk -v x="$1" 'BEGIN{exit !(x>0)}'; }
spend_arm_ok() { [[ "$1" =~ ^(before|after)$ ]]; }
spend_rate_ok() { spend_positive "$1" && awk -v r="$1" -v lo="$SPEND_RATE_MIN" -v hi="$SPEND_RATE_MAX" 'BEGIN{exit !(r >= lo && r <= hi)}'; }
spend_share() { awk -v t="$1" -v n="$2" 'BEGIN{print t/n}'; }
spend_mktemp() { (umask 077; mktemp "$1.XXXXXX"); }
spend_swap() { if [ ! -d "$2" ] && mv -f -- "$1" "$2"; then return 0; fi; rm -f -- "$1"; return 2; }

spend_ledger_ok() {
  if [ ! -f "$1" ] || [ -L "$1" ]; then
    spend_deny "no spend ledger at $1 (create it once with spend_init)"
    return 2
  fi
}

spend_init() {
  if [ -e "$1" ] || [ -L "$1" ]; then
    if [ ! -f "$1" ] || [ -L "$1" ]; then
      spend_deny "$1 exists and is not a regular file"
      return 2
    fi
    return 0
  fi
  if ! (umask 077; set -C; : > "$1") 2>/dev/null; then
    spend_deny "cannot create the ledger $1"
    return 2
  fi
}

spend_row_in() {
  spend_ledger_ok "$1" || return 2
  awk -F'\t' -v r="$2" -v a="$3" -v s="${4:-}" '$1 == r && $2 == a && (s == "" || $3 == s) {f = 1} END {exit !f}' "$1"
}

spend_allowance() {
  if ! { spend_positive "$1" && spend_positive "$2" && spend_int "$3" && [ "$3" -gt 0 ]; }; then
    spend_deny "allowance needs a limit, a rate and a run count above zero"
    return 2
  fi
  awk -v l="$1" -v r="$2" -v n="$3" -v f="$SPEND_TARGET_FRACTION" 'BEGIN{printf "%.10f\n", l*f/r/n}'
}

spend_target() { awk -v l="$1" -v f="$SPEND_TARGET_FRACTION" 'BEGIN{printf "%.10f\n", l*f}'; }

spend_check() {
  if ! { spend_num "$1" && spend_num "$2" && spend_positive "$3" && spend_positive "$4"; }; then
    spend_deny "spend_check needs numbers"
    return 2
  fi
  if awk -v s="$1" -v l="$3" -v e="$SPEND_EPS" 'BEGIN{exit !(s >= l - e)}'; then
    spend_deny "spent A\$$(spend_show "$1") has reached the A\$$(spend_show "$3") ceiling"
    return 2
  fi
  if awk -v s="$1" -v v="$2" -v t="$(spend_target "$3")" -v r="$4" -v e="$SPEND_EPS" 'BEGIN{exit !(s + v*r > t + e)}'; then
    spend_deny "spent A\$$(spend_show "$1") plus this run's reserve US\$$(spend_show "$2") at A\$$4 per US\$ would pass the spend target A\$$(spend_show "$(spend_target "$3")")"
    return 2
  fi
}

spend_limits() {
  local line k v
  if [ ! -f "$1" ] || [ -L "$1" ]; then
    spend_deny "no limits file at $1"
    return 2
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ""|"#"*) continue ;; esac
    if [[ ! "$line" =~ ^(TOTAL_AUD|ARMS)=([0-9]+)$ ]]; then
      spend_deny "limits file has a line that is not TOTAL_AUD= or ARMS= with a whole number"
      return 2
    fi
    k="${BASH_REMATCH[1]}"
    v="${BASH_REMATCH[2]}"
    case "$k" in TOTAL_AUD) SPEND_TOTAL_AUD="$v" ;; ARMS) SPEND_ARMS="$v" ;; esac
  done < "$1"
  if ! { [ "${SPEND_TOTAL_AUD:-0}" -gt 0 ] && [ "${SPEND_ARMS:-0}" -gt 0 ]; }; then
    spend_deny "limits file lacks TOTAL_AUD or ARMS"
    return 2
  fi
}

spend_summary() {
  if ! spend_arm_ok "$2"; then
    spend_deny "arm must be before or after"
    return 2
  fi
  spend_ledger_ok "$1" || return 2
  local out
  if ! out=$(LC_ALL=C awk -F'\t' -v arm="$2" -v idre="$SPEND_RUN_ID_RE" -v numre="$SPEND_NUM_RE" '
    function isnum(x) { return x ~ numre }
    function bad(m) { print "refused: ledger line " NR ": " m > "/dev/stderr"; failed = 1; exit 2 }
    { if (NF != 8) bad("not 8 fields")
      if ($1 !~ idre) bad("odd run id")
      if ($2 != "before" && $2 != "after") bad("arm is not before or after")
      if ($3 != "started" && $3 != "recorded") bad("state is not started or recorded")
      if (!isnum($4) || !isnum($5) || !isnum($8) || $8 + 0 <= 0) bad("caps and rate must be numbers, rate above zero")
      if (($6 != "unknown" && !isnum($6)) || ($7 != "unknown" && !isnum($7))) bad("a cost is neither a number nor unknown")
      if (($1 SUBSEP $2) in seen) bad("run id used twice in one arm")
      seen[$1, $2] = 1; n++
      for (i = 1; i <= 8; i++) f[n, i] = $i }
    END {
      if (failed) exit 2
      ov = 0
      for (i = 1; i <= n; i++) if (f[i, 3] == "recorded") {
        if (f[i, 6] != "unknown" && f[i, 6] - f[i, 4] > ov) ov = f[i, 6] - f[i, 4]
        if (f[i, 7] != "unknown" && f[i, 7] - f[i, 5] > ov) ov = f[i, 7] - f[i, 5]
      }
      for (i = 1; i <= n; i++) {
        b = (f[i, 3] == "recorded" && f[i, 6] != "unknown") ? f[i, 6] : f[i, 4] + ov
        a = (f[i, 3] == "recorded" && f[i, 7] != "unknown") ? f[i, 7] : f[i, 5] + ov
        line = (b + a) * f[i, 8]
        total += line
        if (f[i, 2] == arm) armsum += line
      }
      printf "%.6f %.6f %.6f\n", armsum, total, ov
    }' "$1" 2>&1); then
    echo "$out" >&2
    return 2
  fi
  echo "$out"
}

spend_gate() {
  local ledger="$1" limits="$2" arm="$3" bcap="$4" acap="$5" rate="$6" runs="$7" share allowance spent total ov reserve
  if ! spend_arm_ok "$arm"; then
    spend_deny "arm must be before or after"
    return 2
  fi
  if ! { spend_positive "$bcap" && spend_positive "$acap"; }; then
    spend_deny "caps must be numbers above zero"
    return 2
  fi
  if ! spend_rate_ok "$rate"; then
    spend_deny "rate must be from $SPEND_RATE_MIN to $SPEND_RATE_MAX A\$ per US\$"
    return 2
  fi
  spend_limits "$limits" || return 2
  share=$(spend_share "$SPEND_TOTAL_AUD" "$SPEND_ARMS")
  allowance=$(spend_allowance "$share" "$rate" "$runs") || return 2
  if awk -v c="$bcap" -v u="$SPEND_RUN_CAP_USD" 'BEGIN{exit !(c > u)}'; then
    spend_deny "build cap US\$$bcap is above the US\$$SPEND_RUN_CAP_USD per-run ceiling"
    return 2
  fi
  if awk -v b="$bcap" -v a="$acap" -v m="$allowance" -v e="$SPEND_EPS" 'BEGIN{exit !(b > m + e || a > m + e)}'; then
    spend_deny "a cap is above the allowance of US\$$(spend_show "$allowance") for $runs planned runs"
    return 2
  fi
  read -r spent total ov < <(spend_summary "$ledger" "$arm") || return 2
  reserve=$(awk -v b="$bcap" -v a="$acap" -v o="$ov" 'BEGIN{printf "%.10f", b + a + o}')
  spend_check "$spent" "$reserve" "$share" "$rate" || return 2
  spend_check "$total" "$reserve" "$SPEND_TOTAL_AUD" "$rate"
}

spend_lock() {
  if ! mkdir "$1.lock" 2>/dev/null; then
    spend_deny "locked: $1.lock (another run is in progress, or remove it if none is)"
    return 2
  fi
}
spend_unlock() { rmdir "$1.lock" 2>/dev/null; }

spend_edit() {
  local ledger="$1" tmp; shift
  if ! tmp=$(spend_mktemp "$ledger"); then
    spend_deny "cannot write the ledger"
    return 2
  fi
  if { [ ! -f "$ledger" ] || cat "$ledger"; } > "$tmp" && "$@" "$tmp" && spend_swap "$tmp" "$ledger"; then
    return 0
  fi
  rm -f -- "$tmp"
  return 2
}

spend_add_row() { printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" started "$3" "$4" unknown unknown "$5" >> "$6"; }

spend_set_costs() {
  local out
  out=$(spend_mktemp "$5") || return 2
  if awk -F'\t' -v OFS='\t' -v r="$1" -v a="$2" -v b="$3" -v c="$4" '$1 == r && $2 == a && $3 == "started" {$3 = "recorded"; $6 = b; $7 = c} {print}' "$5" > "$out" && spend_swap "$out" "$5"; then
    return 0
  fi
  rm -f -- "$out"
  return 2
}

spend_start() {
  local ledger="$1" run="$2" arm="$3" bcap="$4" acap="$5" rate="$6"
  spend_ledger_ok "$ledger" || return 2
  if ! { [[ "$run" =~ $SPEND_RUN_ID_RE ]] && spend_arm_ok "$arm" && spend_positive "$bcap" && spend_positive "$acap" && spend_rate_ok "$rate"; }; then
    spend_deny "start needs a plain run id, an arm, caps and a rate in range"
    return 2
  fi
  if spend_row_in "$ledger" "$run" "$arm"; then
    spend_deny "run $run is already in the ledger for arm $arm"
    return 2
  fi
  spend_edit "$ledger" spend_add_row "$run" "$arm" "$bcap" "$acap" "$rate"
}

spend_record() {
  local ledger="$1" run="$2" arm="$3" bc="$4" ac="$5" v
  for v in "$bc" "$ac"; do
    if ! { spend_num "$v" || [ "$v" = unknown ]; }; then
      spend_deny "costs must be a number or unknown"
      return 2
    fi
  done
  if ! spend_row_in "$ledger" "$run" "$arm" started; then
    spend_deny "no started row for run $run in arm $arm"
    return 2
  fi
  spend_edit "$ledger" spend_set_costs "$run" "$arm" "$bc" "$ac"
}
