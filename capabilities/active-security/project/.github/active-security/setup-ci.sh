#!/usr/bin/env bash
set -euo pipefail

srt_version=0.0.83
srt_sha256=1be860bd2617d21bf67585dd10f92f781b2af5f5f27299f49badf63fe9848c85
srt_published=2026-11-13
schemathesis_version=4.35.3
nuclei_version=3.11.1
nuclei_linux_amd64_sha256=ea63d4ae232808cd7c6bc00d0142428e231fab59dae01042246097d195835ab6
cargo_fuzz_version=0.13.2

sandbox() {
  sudo apt-get update -qq
  sudo apt-get install -y -qq bubblewrap socat ripgrep
  if [ -e /proc/sys/kernel/apparmor_restrict_unprivileged_userns ]; then
    sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0
  fi
  local dir tgz
  dir="$(mktemp -d)"
  tgz="$dir/$(npm pack "@anthropic-ai/sandbox-runtime@$srt_version" --pack-destination "$dir" --silent)"
  echo "$srt_sha256  $tgz" | sha256sum -c -
  npm install -g --ignore-scripts --before "$srt_published" "$tgz"
  rm -rf "$dir"
}

scanners() {
  pipx install "schemathesis==$schemathesis_version"
  local dir
  dir="$(mktemp -d)"
  curl -fsSL -o "$dir/nuclei.zip" \
    "https://github.com/projectdiscovery/nuclei/releases/download/v$nuclei_version/nuclei_${nuclei_version}_linux_amd64.zip"
  echo "$nuclei_linux_amd64_sha256  $dir/nuclei.zip" | sha256sum -c -
  unzip -q -o "$dir/nuclei.zip" nuclei -d "$dir"
  sudo install -m 0755 "$dir/nuclei" /usr/local/bin/nuclei
  rm -rf "$dir"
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
