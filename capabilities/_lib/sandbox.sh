#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "usage: sandbox.sh [--write DIR]... [--protect PATH]... [--hide PATH]... [--allow-read PATH]... net SCOPE_JSON WORKDIR -- COMMAND..." >&2
  echo "       sandbox.sh [--write DIR]... [--protect PATH]... [--hide PATH]... [--allow-read PATH]... offline WORKDIR -- COMMAND..." >&2
  exit 2
}

die() { echo "sandbox: $*" >&2; exit 2; }

writes=(); protects=(); hides=(); reads=()
while [ $# -gt 0 ]; do
  case "$1" in
    --write) [ $# -ge 2 ] || usage; writes+=("$2"); shift 2 ;;
    --protect) [ $# -ge 2 ] || usage; protects+=("$2"); shift 2 ;;
    --hide) [ $# -ge 2 ] || usage; hides+=("$2"); shift 2 ;;
    --allow-read) [ $# -ge 2 ] || usage; reads+=("$2"); shift 2 ;;
    *) break ;;
  esac
done

kind="${ARMATURE_SANDBOX:-srt}"
case "$kind" in srt|none) ;; *) die "ARMATURE_SANDBOX must be srt or none" ;; esac
command -v jq >/dev/null 2>&1 || die "jq not found"

[ $# -ge 1 ] || usage
mode="$1"; shift
case "$mode" in
  net)
    [ $# -ge 1 ] || usage
    [ -f "$1" ] || die "scope JSON not found: $1"
    domains="$(jq -c '[.targets[].allow] | unique' "$1")"
    shift
    ;;
  offline) domains='[]' ;;
  *) usage ;;
esac
[ $# -ge 3 ] && [ "$2" = "--" ] || usage
[ -d "$1" ] || die "work folder not found: $1"
workdir="$(cd "$1" && pwd -P)"
shift 2

if [ "$kind" = none ]; then
  echo "sandbox: WARNING running without a sandbox (ARMATURE_SANDBOX=none). Network and file limits are not enforced." >&2
  exec "$@"
fi

srt="${ARMATURE_SRT:-srt}"
command -v "$srt" >/dev/null 2>&1 || die "sandbox-runtime (srt) not found. Install it (see setup-ci.sh for the pinned version), or set ARMATURE_SANDBOX=none to run unsandboxed. If srt is installed but will not start, do not use none to get around it: fix why srt does not start, or run this on a machine where it does."
case "$(uname -s)" in
  Linux)
    command -v bwrap >/dev/null 2>&1 || die "bubblewrap (bwrap) not found. Install it, for example: sudo apt-get install -y bubblewrap socat ripgrep"
    command -v socat >/dev/null 2>&1 || die "socat not found. Install it, for example: sudo apt-get install -y bubblewrap socat ripgrep"
    command -v rg >/dev/null 2>&1 || die "ripgrep (rg) not found. Install it, for example: sudo apt-get install -y bubblewrap socat ripgrep"
    ;;
  Darwin) command -v sandbox-exec >/dev/null 2>&1 || die "sandbox-exec not found" ;;
  *) die "unsupported platform $(uname -s). On Windows, run this inside WSL." ;;
esac

state="$(mktemp -d "${workdir}/.sandbox.XXXXXX")"
trap 'rm -rf "$state"' EXIT
mkdir -p "$state/tmp" "$state/home/.config" "$state/home/.cache"

jq -n \
  --argjson domains "$domains" \
  --arg workdir "$workdir" \
  --arg state "$state" \
  --args '{
    network: { allowedDomains: $domains, deniedDomains: [] },
    filesystem: {
      denyRead: (["~/.ssh", "~/.aws", "~/.gnupg", "~/.config/gh", "~/.config/gcloud", "~/.azure", "~/.kube",
                 "~/.docker", "~/.netrc", "~/.git-credentials", "~/.npmrc", "~/.cargo/credentials.toml",
                 "~/.cargo/credentials", "~/.claude", "~/.claude.json"]
                + [$ARGS.positional[] | select(startswith("h:")) | .[2:]]),
      allowRead: [$ARGS.positional[] | select(startswith("r:")) | .[2:]],
      allowWrite: ([$workdir, $state] + [$ARGS.positional[] | select(startswith("w:")) | .[2:]]),
      denyWrite: ([($workdir + "/.git"), ($workdir + "/.github"), ($workdir + "/docs/plan/scope.toml")]
                  + [$ARGS.positional[] | select(startswith("p:")) | .[2:]])
    }
  }' ${writes[@]+"${writes[@]/#/w:}"} ${protects[@]+"${protects[@]/#/p:}"} ${hides[@]+"${hides[@]/#/h:}"} ${reads[@]+"${reads[@]/#/r:}"} > "$state/settings.json"

"$srt" --settings "$state/settings.json" -- env -u no_proxy -u NO_PROXY \
  TMPDIR="$state/tmp" HOME="$state/home" XDG_CONFIG_HOME="$state/home/.config" XDG_CACHE_HOME="$state/home/.cache" \
  CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}" RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}" \
  PYTHONUSERBASE="${PYTHONUSERBASE:-$HOME/.local}" "$@"
