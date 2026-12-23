check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
absent() { grep -q "$@"; [ $? -eq 1 ]; }
actions_pinned() {
  local uses; uses=$(grep -E "uses[\"']?[[:space:]]*:" "$1") && absent -vE "@[0-9a-f]{40}${2:-[[:space:]]*\$}" <<<"$uses"
}
no_ctrl() { ! LC_ALL=C grep -q $'[\x01-\x08\x0b-\x1f\x7f]'; }
export -f absent actions_pinned no_ctrl
