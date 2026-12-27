item_block() { printf '{"decision":"block","reason":"%s Tell the owner and stop."}\n' "$1"; exit 0; }
item_pass() { [ -z "$item_link" ] || item_block "$item_link is a symbolic link, so the item record cannot be trusted."; exit 0; }
item_record() {
  progress="$plan_dir/progress.md"
  if [ "$item_state" != legacy ] && { [ -L "$progress" ] || { [ -e "$progress" ] && [ ! -f "$progress" ]; }; }; then
    item_block "$plan_rel/progress.md is a link or not a regular file."
  fi
  [ -f "$progress" ] || item_pass
}
item_id_valid() { local LC_ALL=C; [[ $1 =~ ^[A-Za-z0-9._-]+$ && $1 != -* && $1 != . && $1 != .. ]]; }
item_first_link() {
  local root=$1 p; shift
  for p; do [ ! -L "$root/$p" ] || { item_link=$p; return 0; }; done
  return 1
}
item_no_link_below() {
  local LC_ALL=C links
  links=$(find "$1" -type l 2>/dev/null) || return 2
  [ -n "$links" ] || return 0
  links=${links%%$'\n'"$1"/*}; item_link=${links//[^[:print:]]/?}
  return 1
}
item_shared_hash() {
  local f files hashes
  files=("$1"/docs/plan/{intent,architecture,security}.md)
  for f in "${files[@]}"; do [ -f "$f" ] && [ ! -L "$f" ] || return 1; done
  hashes=$(git hash-object --no-filters -- "${files[@]}" 2>/dev/null) && [ -n "$hashes" ] || return 1
  printf '%s\n' "$hashes" | git hash-object --stdin 2>/dev/null
}
item_branch_valid() { local LC_ALL=C; [[ $1 =~ ^[[:graph:]]+$ && $1 != *..* ]]; }
item_branch_of() {
  local ref
  ref=$(git -C "$1" symbolic-ref -q HEAD 2>/dev/null) || ref=""
  item_branch=""; [[ $ref != refs/heads/* ]] || item_branch=${ref#refs/heads/}
}
item_named() {
  local d id line4 found="" linked="" count=0
  item_named_id=""; item_named_count=0
  item_branch_valid "$item_branch" || return 0
  for d in "$1"/* "$1"/.[!.]* "$1"/..?*; do
    id=${d##*/}
    { item_id_valid "$id" && [ -f "$d/APPROVED" ] && [ ! -L "$d/APPROVED" ]; } || continue
    line4=""
    { IFS= read -r _; IFS= read -r _; IFS= read -r _; IFS= read -r line4; } 2>/dev/null < "$d/APPROVED"
    [ "${line4%$'\r'}" = "$item_branch" ] || continue
    if [ -L "$d" ]; then linked=$id; else found=$id; count=$((count+1)); fi
  done
  item_named_count=$count
  case $count in 0) item_named_id=$linked ;; 1) item_named_id=$found ;; esac
}
item_resolve() {
  local LC_ALL=C root=$1 id
  item_state=legacy; item_id=""; item_named_count=0; item_link=""; plan_dir="$root/docs/plan"; plan_rel=docs/plan; seen_name=.progress-seen
  item_branch=$(git -C "$root" symbolic-ref --short -q HEAD 2>/dev/null) || item_branch=""
  [ -e "$root/docs/plan/items" ] || [ -L "$root/docs/plan/items" ] || return 0
  item_state=none
  item_branch_of "$root"
  ! item_first_link "$root" docs docs/plan docs/plan/items || return 0
  [ -d "$root/docs/plan/items" ] || return 0
  if [[ $item_branch == item/* ]]; then
    id=${item_branch#item/}
  else
    item_named "$root/docs/plan/items"; id=$item_named_id
  fi
  item_id_valid "$id" || return 0
  ! item_first_link "$root" "docs/plan/items/$id" || return 0
  [ -d "$root/docs/plan/items/$id" ] || return 0
  item_state=item; item_id=$id; plan_dir="$root/docs/plan/items/$id"; plan_rel="docs/plan/items/$id"; seen_name=".progress-seen-$id"
}
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  r=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)} || r=""
  [ -n "$r" ] || { echo "no project root" >&2; exit 1; }
  item_resolve "$r"
  case $item_state in legacy) echo legacy ;; item) echo "item $item_id" ;; *) echo "not an item branch" >&2; exit 1 ;; esac
fi
