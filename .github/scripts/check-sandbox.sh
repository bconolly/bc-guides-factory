#!/usr/bin/env bash
set -u
pass=0; fail=0
result() { if [ "$1" -eq 0 ]; then pass=$((pass+1)); echo "ok   $2"; else fail=$((fail+1)); echo "FAIL $2"; fi; }
code() { curl -sS -o /dev/null --max-time 15 -w '%{http_code}' "$1" 2>/dev/null; }
writable() { touch "$1" 2>/dev/null && rm -f "$1"; }

echo "Platform: $(uname -sr)$(grep -qi microsoft /proc/version 2>/dev/null && echo ' (WSL)')"
! writable "$HOME/.armature-sandbox-probe-$$"; result $? "writing outside the project is blocked"
writable ".armature-sandbox-probe-$$"; result $? "writing inside the project works"
for url in https://index.crates.io/config.json https://static.rust-lang.org/dist/channel-rust-stable.toml.sha256 https://registry.npmjs.org/is-number "https://github.com/rustsec/advisory-db.git/info/refs?service=git-upload-pack"; do
  [ "$(code "$url")" = 200 ]; result $? "allowed: $url"
done
echo "Next, a request to example.com. If Claude Code asks whether to allow it, decline."
! [ "$(code https://example.com/)" = 200 ]; result $? "unlisted host example.com is blocked"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
