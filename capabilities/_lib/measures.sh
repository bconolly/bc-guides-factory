#!/usr/bin/env bash
EVAL_TASK_ID='ET-[0-9]+'
EVAL_TASK_RE="^${EVAL_TASK_ID}\$"
EVAL_RUN_DIR_RE="^(${EVAL_TASK_ID})-(before|after)-[0-9]+\$"

measures_last() {
  [ -f "$1" ] && [ ! -L "$1" ] || return 1
  LC_ALL=C awk -F'\t' 'NF == 2 && $1 ~ /^[a-z_]+$/ {v[$1] = $2} END {for (k in v) print k "\t" v[k]}' "$1" 2>/dev/null
}
