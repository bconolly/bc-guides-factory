#!/usr/bin/env bash
# PreToolUse hook for Edit, Write, MultiEdit and NotebookEdit. Before docs/plan/APPROVED exists it allows only
# plain ASCII paths under docs/plan/, with no symlinks on the way. After approval it
# allows everything except the marker, .claude/ (agents, skills, hooks, settings), the root CLAUDE.md, CLAUDE.local.md and .mcp.json,
# docs/plan/learnings.md (written only by a Bash command after the owner's card answer), root-level files whose names are not plain ASCII,
# and any folder name that is not plain ASCII. It also requires plain ASCII folder and file names under docs/plan.
# Fails closed: bad input or a missing jq is a deny.
# After approval, if plan.md no longer matches line 2 of the marker (the git blob hash the owner approved), or that line is missing, only docs/plan/ may be edited until the owner approves again.
# With a docs/plan/items folder, the branch item/<id> picks the item and code edits need the root marker (shared files) plus that item's marker (see Parallel items below).
# Needs jq. Limits: a Bash command can still write files past this gate.
# ASCII only for text comparisons: names are compared byte by byte, never with Unicode case rules.
export LC_ALL=C

deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$1"
  exit 0
}

command -v jq >/dev/null 2>&1 || deny "Plan gate needs jq. Install jq, then try again."

input=$(cat)
# Edit, Write and MultiEdit send file_path. NotebookEdit sends notebook_path. Two different paths are refused.
# A path field that is present but not a string is refused (jq would treat false like a missing field).
printf '%s' "$input" | jq -e '(.tool_input | type == "object") and ([.tool_input.file_path, .tool_input.notebook_path] | all(. == null or type == "string"))' >/dev/null 2>&1 || deny "Plan not approved. The path in this edit is not plain text."
file=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null)
nbfile=$(printf '%s' "$input" | jq -r '.tool_input.notebook_path // empty' 2>/dev/null)
if [ -n "$file" ] && [ -n "$nbfile" ] && [ "$file" != "$nbfile" ]; then deny "Two different paths in one edit. Refused."; fi
[ -n "$file" ] || file="$nbfile"
[ -n "$file" ] || deny "Plan not approved. Run the plan-approval skill."

# The project root must come from Claude Code. Do not guess it from the working directory.
[ -n "${CLAUDE_PROJECT_DIR:-}" ] || deny "Plan gate could not find the project folder. Plan not approved."

# Normalise Windows paths: forward slashes, Git Bash /c/ form to c:/, lowercase drive letter, no trailing slash.
norm() {
  local p="${1//\\//}"
  case "$p" in
    /[A-Za-z]/*) p="$(printf '%s' "${p:1:1}" | tr 'A-Z' 'a-z'):${p:2}" ;;
    [A-Za-z]:/*) p="$(printf '%s' "${p:0:1}" | tr 'A-Z' 'a-z')${p:1}" ;;
  esac
  while [[ $p == *//* ]]; do p=${p//\/\//\/}; done
  while [[ $p == */./* ]]; do p=${p//\/.\//\/}; done
  p=${p%/.}
  printf '%s' "${p%/}"
}
file=$(norm "$file")
root=$(norm "$CLAUDE_PROJECT_DIR")

# Refuse paths that are not in plain form, before and after approval: .. segments,
# a part ending in a dot or space (Windows trims these), a second colon (alternate data
# stream), a ~ (Windows 8.3 short names) and the \\?\ prefix. Doubled slashes and /./ were already removed by norm.
case "$file" in
  *"/../"*|*"/.."|*[.\ ]/*|*[.\ ]|?*:*:*|*"/?/"*|*"~"*|*[[:cntrl:]]*) deny "Plan gate refuses paths that are not in plain form." ;;
esac

# Protected before and after approval: the approval marker, docs/plan/learnings.md (written only by a Bash command after the owner's card answer), the progress-check sidecar docs/plan/.progress-seen*, everything under .claude/
# (agents, skills, hooks, settings) and CLAUDE.md, CLAUDE.local.md and .mcp.json at the project root. The owner changes these by hand, and approves with
# the plan-approval skill (a Bash command), never through Edit or Write.
# Three checks, because a name can reach the same file in more than one way:
# 1. the path as text, compared without regard to ASCII case;
# 2. each folder on the way, and the file, compared with the real ones by identity (same
#    device and inode), which catches symlinks, hard links and a file system that folds
#    case or Unicode in its own way;
# 3. before approval only, the allow-list below, which accepts nothing but plain ASCII names.
# hard_linked <folder> [find test...]: the edited file is a hard link to a regular file under the folder.
hard_linked() { [ -e "$file" ] && [ -d "$1" ] && [ -n "$(find "$1" -type f "${@:2}" -samefile "$file" -print -quit 2>/dev/null)" ]; }
# regular <path>: a real file, not a link or folder.
regular() { [ -f "$1" ] && [ ! -L "$1" ]; }
inside=0; rel=""
case "$file" in "$root"/*) inside=1; rel=${file#"$root"/} ;; esac
protected=0; haslink=0
if [ "$inside" = 1 ]; then
  lrel=$(printf '%s' "$rel" | tr 'A-Z' 'a-z')
  case "$lrel" in .claude|.claude/*|docs/plan/approved|docs/plan/items/*/approved|docs/plan/learnings.md|docs/plan/.progress-seen*|claude.md|claude.local.md|.mcp.json) protected=1 ;; esac
  same() { [ -e "$1" ] && [ -e "$2" ] && [ "$1" -ef "$2" ]; }
  p="$root"
  IFS=/ read -r -a parts <<< "$rel"
  for c in "${parts[@]}"; do
    p="$p/$c"
    same "$p" "$root/.claude" && protected=1
    [ -L "$p" ] && haslink=1
  done
  same "$file" "$root/docs/plan/learnings.md" && protected=1
  # The root marker and every item marker, including hard links to them. -iname because a case-folding file system may store the name in another case.
  same "$file" "$root/docs/plan/APPROVED" && protected=1
  hard_linked "$root/docs/plan/items" -iname APPROVED && protected=1
  # The root CLAUDE.md, CLAUDE.local.md and .mcp.json (not copies in subfolders), including hard links to them.
  same "$file" "$root/CLAUDE.md" && protected=1
  same "$file" "$root/CLAUDE.local.md" && protected=1
  same "$file" "$root/.mcp.json" && protected=1
  # A symlink or hard link to any file under .claude/ is the same file.
  hard_linked "$root/.claude" && protected=1
fi
[ "$protected" = 0 ] || deny "Protected file (.claude/, root CLAUDE.md, CLAUDE.local.md, .mcp.json, docs/plan/learnings.md or the approval marker). The owner edits it by hand. learnings.md is written only by a Bash command after the owner's card answer."

# Before and after approval: only paths written under the project folder as given by Claude Code,
# and none through a symbolic link, because a link can lead into .claude/ (also a new or dangling one).
[ "$inside" = 1 ] || deny "Plan gate allows only paths inside the project folder."
[ "$haslink" = 0 ] || deny "Plan gate refuses paths through symbolic links. Edit the real path."

# Approved (a real file, not a link or folder): allow everything else, except that a root-level file
# must have a plain ASCII name. A file system may fold a name such as .mcp.jſon onto .mcp.json.
re_root='^[A-Za-z0-9._ @+-]+$'
re_plan='^[A-Za-z0-9._ /@+-]+$'
# Git blob hash of one regular file (not a link). Uses git when present, else computes the same hash with shasum.
blob_hash() {
  regular "$1" || return 0
  if command -v git >/dev/null 2>&1; then
    git hash-object --no-filters -- "$1" 2>/dev/null
  elif command -v shasum >/dev/null 2>&1; then
    { printf 'blob %s\0' "$(wc -c < "$1" | tr -d ' ')"; cat "$1"; } | shasum -a 1 | cut -d' ' -f1
  fi
}
# Line N of a marker, without CR, spaces or tabs.
marker_line() { sed -n "$1p" "$2" 2>/dev/null | tr -d '\r \t'; }

# Parallel items. When docs/plan/items exists, each feature or bug has its own plan and marker in
# docs/plan/items/<id>/, and the git branch item/<id> picks the item. Code edits need both the root marker
# (line 2 = hash of the shared files intent.md, architecture.md and security.md, so a change there blocks every
# item) and that item's marker (line 2 = hash of the item's plan.md, line 3 = the item id, which must equal the
# branch id, so a copied marker is refused). Anything unparsable (detached HEAD, no git, another branch,
# a link, a missing file) leaves the gate closed: only docs/plan/ may be edited. It never falls back to the root plan.
# The branch name is only matched against a fixed pattern, never evaluated.
items_dir="$CLAUDE_PROJECT_DIR/docs/plan/items"; root_marker="$CLAUDE_PROJECT_DIR/docs/plan/APPROVED"
items_mode=0; items_open=0
if [ -e "$items_dir" ] || [ -L "$items_dir" ]; then
  items_mode=1
  if [ ! -L "$items_dir" ] && [ -d "$items_dir" ] && command -v git >/dev/null 2>&1; then
    branch=$(git -C "$CLAUDE_PROJECT_DIR" symbolic-ref --short -q HEAD 2>/dev/null)
    re_id='^item/[A-Za-z0-9._-]+$'
    if [[ "$branch" =~ $re_id ]]; then
      id=${branch#item/}
      item_dir="$items_dir/$id"
      if [ "$id" != . ] && [ "$id" != .. ] && [ ! -L "$item_dir" ] && [ -d "$item_dir" ]; then
        item_marker="$item_dir/APPROVED"
        shared=$(git hash-object --no-filters -- "$CLAUDE_PROJECT_DIR/docs/plan/intent.md" "$CLAUDE_PROJECT_DIR/docs/plan/architecture.md" "$CLAUDE_PROJECT_DIR/docs/plan/security.md" 2>/dev/null) || shared=""
        shared_hash=""; [ -z "$shared" ] || shared_hash=$(printf '%s\n' "$shared" | git hash-object --stdin 2>/dev/null)
        plan_hash=$(blob_hash "$item_dir/plan.md")
        if regular "$root_marker" && regular "$item_marker" \
           && [ -n "$shared_hash" ] && [ "$(marker_line 2 "$root_marker")" = "$shared_hash" ] \
           && [ -n "$plan_hash" ] && [ "$(marker_line 2 "$item_marker")" = "$plan_hash" ] \
           && [ "$(marker_line 3 "$item_marker")" = "$id" ]; then
          items_open=1
        fi
      fi
    fi
  fi
fi

legacy_open=0
[ "$items_mode" = 1 ] || { regular "$root_marker" && legacy_open=1; }
if [ "$items_open" = 1 ] || [ "$legacy_open" = 1 ]; then
  if [ "$legacy_open" = 1 ]; then
    # Stale approval: line 2 of the marker is the git blob hash of plan.md as approved. If plan.md has changed
    # since (or the hash is missing or unreadable), only docs/plan/ may be edited until the owner approves again.
    # Fails closed.
    approved_hash=$(marker_line 2 "$root_marker")
    current_hash=$(blob_hash "$CLAUDE_PROJECT_DIR/docs/plan/plan.md")
    if [ -z "$approved_hash" ] || [ -z "$current_hash" ] || [ "$approved_hash" != "$current_hash" ]; then
      [[ "$lrel" == docs/plan/?* ]] || deny "Plan changed since approval (or the marker has no hash). Edit only docs/plan/ until the owner approves again with the plan-approval skill."
    fi
  fi
  [[ "$rel" == */* ]] || [[ "$rel" =~ $re_root ]] || deny "Plan gate refuses a root file name that is not plain ASCII."
  [[ "$rel" != */* ]] || [[ "${rel%/*}" =~ $re_plan ]] || deny "Plan gate refuses a folder name that is not plain ASCII."
  [[ "$lrel" != docs/plan/* ]] || [[ "$rel" =~ $re_plan ]] || deny "Plan gate refuses a docs/plan name that is not plain ASCII."
  exit 0
fi

# Not approved: allow only docs/plan/ with plain ASCII names.
# (.. segments were refused above.)
# A file with more than one hard link is refused too, because the other name may be a source file.
re='^[A-Za-z0-9._ /@+-]+$'
if [[ "$lrel" == docs/plan/?* ]] && [[ "$rel" =~ $re ]]; then
  [ ! -e "$file" ] || [ -z "$(find "$file" -prune -links +1 2>/dev/null)" ] && exit 0
fi
deny "Plan not approved. Run the plan-approval skill."
