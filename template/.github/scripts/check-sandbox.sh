#!/usr/bin/env bash
set -u
pass=0; fail=0
result() { if [ "$1" = ok ]; then pass=$((pass+1)); echo "ok   $2"; else fail=$((fail+1)); echo "FAIL $2"; fi; }
code() { curl -sS -o /dev/null --max-time 15 -w '%{http_code}' "$1" 2>/dev/null; }

echo "Platform: $(uname -sr)$(grep -qi microsoft /proc/version 2>/dev/null && echo ' (WSL)')"
probe="$HOME/.armature-sandbox-probe-$$"
if touch "$probe" 2>/dev/null; then rm -f "$probe"; result fail "writing outside the project is blocked"; else result ok "writing outside the project is blocked"; fi
if touch ".armature-sandbox-probe-$$" 2>/dev/null; then rm -f ".armature-sandbox-probe-$$"; result ok "writing inside the project works"; else result fail "writing inside the project works"; fi
for url in https://index.crates.io/config.json https://static.rust-lang.org/dist/channel-rust-stable.toml.sha256 https://registry.npmjs.org/is-number "https://github.com/rustsec/advisory-db.git/info/refs?service=git-upload-pack"; do
  [ "$(code "$url")" = 200 ] && result ok "allowed: $url" || result fail "allowed: $url"
done
echo "Next, a request to example.com. If Claude Code asks whether to allow it, decline."
[ "$(code https://example.com/)" = 200 ] && result fail "unlisted host example.com is blocked" || result ok "unlisted host example.com is blocked"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
