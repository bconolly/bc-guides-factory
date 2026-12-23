item_resolve() {
  local LC_ALL=C root=$1 id
  item_state=legacy; item_id=""; plan_dir="$root/docs/plan"; plan_rel=docs/plan; seen_name=.progress-seen
  item_branch=$(git -C "$root" symbolic-ref --short -q HEAD 2>/dev/null) || item_branch=""
  [ -e "$root/docs/plan/items" ] || [ -L "$root/docs/plan/items" ] || return 0
  item_state=none
  { [ ! -L "$root/docs/plan" ] && [ ! -L "$root/docs/plan/items" ] && [ -d "$root/docs/plan/items" ]; } || return 0
  [[ $item_branch =~ ^item/([A-Za-z0-9._-]+)$ ]] || return 0
  id=${BASH_REMATCH[1]}
  [ "$id" != . ] && [ "$id" != .. ] || return 0
  { [ ! -L "$root/docs/plan/items/$id" ] && [ -d "$root/docs/plan/items/$id" ]; } || return 0
  item_state=item; item_id=$id; plan_dir="$root/docs/plan/items/$id"; plan_rel="docs/plan/items/$id"; seen_name=".progress-seen-$id"
}
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  r=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)} || r=""
  [ -n "$r" ] || { echo "no project root" >&2; exit 1; }
  item_resolve "$r"
  case $item_state in legacy) echo legacy ;; item) echo "item $item_id" ;; *) echo "not an item branch" >&2; exit 1 ;; esac
fi
