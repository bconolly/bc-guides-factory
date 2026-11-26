#!/usr/bin/env bash
# Install the auto re-ingest git hook into this clone (one-off, per clone).
#   scripts/install-hooks.sh            # install
#   scripts/install-hooks.sh --remove   # remove
. "$(dirname "$0")/_common.sh"
need git "Install git."
gitdir="$(git -C "$ROOT" rev-parse --path-format=absolute --git-path hooks)"
dest="$gitdir/post-merge"
mark="# rag auto re-ingest"
if [ "${1:-}" = "--remove" ]; then
  if [ -f "$dest" ] && grep -q "auto re-ingest" "$dest"; then rm "$dest"; say "Removed $dest"; else say "Nothing to remove"; fi
  exit 0
fi
if [ -f "$dest" ] && ! grep -q "auto re-ingest" "$dest"; then
  die "$dest already exists and is not ours. Add a call to $ROOT/scripts/hooks/post-merge to it by hand."
fi
mkdir -p "$gitdir"
printf '#!/usr/bin/env bash\n%s\nexec "%s/scripts/hooks/post-merge" "$@"\n' "$mark" "$ROOT" > "$dest"
chmod +x "$dest" "$ROOT/scripts/hooks/post-merge"
say "Installed $dest. After a pull that changes library/, it re-ingests in the background (log: .ingest-hook.log)."
