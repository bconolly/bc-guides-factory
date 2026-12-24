check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
absent() { grep -q "$@"; [ $? -eq 1 ]; }
actions_pinned() {
  local uses; uses=$(grep -E "uses[\"']?[[:space:]]*:" "$1") && absent -vE "@[0-9a-f]{40}${2:-[[:space:]]*\$}" <<<"$uses"
}
no_ctrl() { ! LC_ALL=C grep -q $'[\x01-\x08\x0b-\x1f\x7f]'; }
export -f absent actions_pinned no_ctrl
UNPRIV=(); [ "$(id -u)" != 0 ] || UNPRIV=(setpriv --reuid=65534 --regid=65534 --clear-groups)
permissions_bind() {
  chmod 755 "$1" && : > "$1/locked" && chmod 000 "$1/locked" &&
    ${UNPRIV[@]+"${UNPRIV[@]}"} test -x "$1" -a ! -r "$1/locked"
}
hand_over() { [ "${#UNPRIV[@]}" = 0 ] || chown -R 65534:65534 "$1"; }
take_back() { [ "${#UNPRIV[@]}" = 0 ] || chown -R "$(id -u):$(id -g)" "$1"; }
drop_scratch() { chmod -R u+rwX "$1" 2>/dev/null; rm -rf "$1"; }
tree_of() { (cd "$1" && find . -type f -exec sha256sum {} + | LC_ALL=C sort && find . | LC_ALL=C sort); }
