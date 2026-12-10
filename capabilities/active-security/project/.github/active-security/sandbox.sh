#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "usage: sandbox.sh net SCOPE_JSON WORKDIR -- COMMAND..." >&2
  echo "       sandbox.sh offline WORKDIR -- COMMAND..." >&2
  exit 2
}

die() { echo "sandbox: $*" >&2; exit 2; }

[ $# -ge 1 ] || usage
mode="$1"; shift
scope_json=""
case "$mode" in
  net) [ $# -ge 2 ] || usage; scope_json="$1"; shift ;;
  offline) ;;
  *) usage ;;
esac
[ $# -ge 2 ] || usage
workdir="$1"; shift
[ "$1" = "--" ] || usage
shift
[ $# -ge 1 ] || usage
[ -d "$workdir" ] || die "work folder not found: $workdir"
workdir="$(cd "$workdir" && pwd -P)"
if [ "$mode" = net ]; then
  [ -f "$scope_json" ] || die "scope JSON not found: $scope_json"
fi

if [ "${ARMATURE_SANDBOX:-srt}" = none ]; then
  echo "sandbox: WARNING running without a sandbox (ARMATURE_SANDBOX=none). Network and file limits are not enforced." >&2
  exec "$@"
fi
[ "${ARMATURE_SANDBOX:-srt}" = srt ] || die "ARMATURE_SANDBOX must be srt or none"

srt="${ARMATURE_SRT:-srt}"
command -v "$srt" >/dev/null 2>&1 || die "sandbox-runtime (srt) not found. Install it: npm i -g @anthropic-ai/sandbox-runtime@0.0.83, or set ARMATURE_SANDBOX=none to run unsandboxed."
command -v jq >/dev/null 2>&1 || die "jq not found"
case "$(uname -s)" in
  Linux)
    command -v bwrap >/dev/null 2>&1 || die "bubblewrap (bwrap) not found. Install it, for example: sudo apt-get install -y bubblewrap socat"
    command -v socat >/dev/null 2>&1 || die "socat not found. Install it, for example: sudo apt-get install -y bubblewrap socat"
    ;;
  Darwin) command -v sandbox-exec >/dev/null 2>&1 || die "sandbox-exec not found" ;;
  *) die "unsupported platform $(uname -s). On Windows, run this inside WSL." ;;
esac

state="$(mktemp -d "${workdir}/.sandbox.XXXXXX")"
trap 'rm -rf "$state"' EXIT
mkdir -p "$state/tmp"

if [ "$mode" = net ]; then
  domains="$(jq -c '[.targets[].allow] | unique' "$scope_json")"
else
  domains='[]'
fi
extra="${ARMATURE_SANDBOX_WRITE:-}"

jq -n \
  --argjson domains "$domains" \
  --arg workdir "$workdir" \
  --arg tmp "$state/tmp" \
  --arg extra "$extra" \
  '{
    network: { allowedDomains: $domains, deniedDomains: [] },
    filesystem: {
      denyRead: ["~/.ssh", "~/.aws", "~/.gnupg", "~/.config/gh", "~/.config/gcloud", "~/.azure", "~/.kube",
                 "~/.docker", "~/.netrc", "~/.git-credentials", "~/.npmrc", "~/.cargo/credentials.toml",
                 "~/.cargo/credentials", "~/.claude", "~/.claude.json"],
      allowWrite: ([$workdir, $tmp] + ($extra | split(":") | map(select(length > 0)))),
      denyWrite: [($workdir + "/.git"), ($workdir + "/.github"), ($workdir + "/docs/plan/scope.toml")]
    }
  }' > "$state/settings.json"

set +e
"$srt" --settings "$state/settings.json" -- env -u no_proxy -u NO_PROXY TMPDIR="$state/tmp" "$@"
rc=$?
set -e
exit "$rc"
