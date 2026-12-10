#!/usr/bin/env bash
set -euo pipefail

srt_version=0.0.83
schemathesis_version=4.35.3
nuclei_version=v3.11.1
cargo_fuzz_version=0.13.2

sandbox() {
  sudo apt-get update -qq
  sudo apt-get install -y -qq bubblewrap socat ripgrep
  if [ -e /proc/sys/kernel/apparmor_restrict_unprivileged_userns ]; then
    sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0
  fi
  npm install -g "@anthropic-ai/sandbox-runtime@$srt_version"
}

scanners() {
  pipx install "schemathesis==$schemathesis_version"
  go install "github.com/projectdiscovery/nuclei/v3/cmd/nuclei@$nuclei_version"
  if [ -n "${GITHUB_PATH:-}" ]; then echo "$(go env GOPATH)/bin" >> "$GITHUB_PATH"; fi
}

fuzz() {
  rustup toolchain install nightly --profile minimal
  cargo install "cargo-fuzz@$cargo_fuzz_version" --locked
}

[ $# -ge 1 ] || { echo "usage: setup-ci.sh sandbox|scanners|fuzz..." >&2; exit 2; }
for step in "$@"; do
  case "$step" in
    sandbox|scanners|fuzz) "$step" ;;
    *) echo "setup-ci: unknown step $step" >&2; exit 2 ;;
  esac
done
