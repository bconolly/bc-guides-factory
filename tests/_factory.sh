mkfactory() {
  mkdir -p "$1/capabilities/_lib" "$1/scripts/lib"
  cp "$ROOT/capabilities/cap.sh" "$1/capabilities/"; cp "$ROOT"/capabilities/_lib/*.sh "$1/capabilities/_lib/"
  cp "$ROOT/scripts/lib/frontmatter.sh" "$1/scripts/lib/"
}
mkcap() {
  local n="$1" scope="$2" body="$3"; mkdir -p "$C/$n"
  printf '#!/usr/bin/env bash\necho "$@" >> "%s/%s.calls"\n[ -z "${FAIL_%s:-}" ] || exit 7\n' "$W" "$n" "$(echo "$n" | tr a-z- A-Z_)" > "$C/$n/do.sh"
  printf '%s\n' "$body" | jq --arg n "$n" --arg s "$scope" '{schema:1,name:$n,version:"1.0.0",description:"test capability",scope:$s,requires:["bash"],commands:{},provides:{mcp_servers:[],reviewer_tools:[],project_files:[]},docs:"README.md"} * .' > "$C/$n/capability.json"
}
INST='{"commands":{"install":["do.sh","install","{project}"],"status":["do.sh","status","{project}"],"uninstall":["do.sh","uninstall","{project}"]}}'
