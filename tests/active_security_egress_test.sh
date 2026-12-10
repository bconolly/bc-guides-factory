#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PT="$ROOT/capabilities/active-security/project/.github/active-security/pentest"
pass=0; fail=0
check() { if "${@:2}"; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }
if [ "$(id -u)" != 0 ] || ! command -v nft >/dev/null 2>&1 || ! command -v ip >/dev/null 2>&1; then
  echo "skip: needs root, nft and ip"; [ "${ARMATURE_E2E_REQUIRED:-}" != 1 ]; exit $?
fi
g="armg$$"; o="armo$$"; W=$(mktemp -d); chmod 0777 "$W"
cleanup() { for ns in "$o" "$g"; do ip netns pids "$ns" 2>/dev/null | xargs -r kill; ip netns del "$ns" 2>/dev/null; done; rm -rf "$W"; }
trap cleanup EXIT
ip netns add "$g"; ip netns add "$o"
ip link add "vg$$" netns "$g" type veth peer name "vo$$" netns "$o"
ip -n "$g" link set lo up; ip -n "$o" link set lo up
ip -n "$g" addr add 198.51.100.2/24 dev "vg$$"; ip -n "$g" addr add 192.168.77.2/24 dev "vg$$"; ip -n "$g" link set "vg$$" up
ip -n "$o" addr add 198.51.100.1/24 dev "vo$$"; ip -n "$o" addr add 192.168.77.1/24 dev "vo$$"; ip -n "$o" link set "vo$$" up
mkdir -p "$W/site"; echo hello > "$W/site/index.html"
for port in 8080 8081; do ip netns exec "$o" python3 -m http.server -b 0.0.0.0 -d "$W/site" "$port" >/dev/null 2>&1 & done
sed -e 's/@DNS@/198.51.100.1/' -e 's/"armproxy"/"nobody"/' "$PT/guest/egress.nft" | ip netns exec "$g" nft -f - || { echo "FAIL rules did not load"; exit 1; }
cp "$PT/guest/egress_proxy.py" "$W/"; chmod 0644 "$W/egress_proxy.py"
ip netns exec "$g" runuser -u nobody -- python3 "$W/egress_proxy.py" --listen 127.0.0.1:3128 \
  --allow 198.51.100.1:8080 --allow 192.168.77.1:8080 --log "$W/egress.jsonl" >"$W/proxy.err" 2>&1 &
for _ in $(seq 50); do
  grep -qs '"started"' "$W/egress.jsonl" && ip netns exec "$o" bash -c 'exec 3<>/dev/tcp/127.0.0.1/8080 && exec 4<>/dev/tcp/127.0.0.1/8081' 2>/dev/null && break
  sleep 0.1
done
[ -s "$W/egress.jsonl" ] || { echo "proxy did not start:"; cat "$W/proxy.err"; }
in_g() { ip netns exec "$g" env -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY -u no_proxy -u NO_PROXY "$@"; }
code() { in_g curl -s --max-time 5 -o /dev/null -w '%{http_code}' "$@"; }

check "a direct request from the guest is dropped" [ "$(code http://198.51.100.1:8080/)" = 000 ]
check "an allowed host:port works through the proxy" [ "$(code -x http://127.0.0.1:3128 http://198.51.100.1:8080/)" = 200 ]
check "an unlisted port is refused by the proxy" [ "$(code -x http://127.0.0.1:3128 http://198.51.100.1:8081/)" = 403 ]
check "the proxy user cannot reach private addresses even when listed" [ "$(code -x http://127.0.0.1:3128 http://192.168.77.1:8080/)" = 502 ]
check "the proxy user cannot reach other ports directly either" [ "$(in_g runuser -u nobody -- curl -s --max-time 5 -o /dev/null -w '%{http_code}' http://192.168.77.1:8081/)" = 000 ]
check "forwarded (container) traffic is dropped" bash -c "ip netns exec '$g' nft list chain inet armature forward | grep -q 'policy drop'"
check "the egress log records allowed and refused requests" bash -c "jq -e -s 'map(.event) | index(\"allowed\") and index(\"refused\") and index(\"upstream_failed\")' '$W/egress.jsonl' >/dev/null"

echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
