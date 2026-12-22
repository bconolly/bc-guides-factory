#!/usr/bin/env bash
# PreToolUse hook for Edit, Write, MultiEdit and NotebookEdit. Before docs/plan/APPROVED exists it allows only
# plain ASCII paths under docs/plan/, with no symlinks on the way. After approval it allows everything except the marker, .claude/ (agents, skills, hooks, settings), the root CLAUDE.md, CLAUDE.local.md and .mcp.json,
# docs/plan/learnings.md (written only by a Bash command after the owner's card answer), root-level files whose names are not plain ASCII,
# and any folder name that is not plain ASCII. It also requires plain ASCII folder and file names under docs/plan.
# In engine mode the Stop hooks and this gate trust scripts/fsm/, so anything there (also reached by a link; while it holds a link, any file outside docs/plan/, as a missing target cannot be matched) is edited
# only when the approved plan has the whole line "Engine edits: allowed": the item's plan.md with parallel items, else docs/plan/plan.md.
# Fails closed: bad input, a missing jq or a find without the options used here is a deny. Needs jq, and find because without it the link checks pass. Limits: a Bash command can still write files past this gate.
# ASCII only for text comparisons: names are compared byte by byte, never with Unicode case rules.
export LC_ALL=C
unset GIT_DIR

deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$1"
  exit 0
}

command -v jq >/dev/null 2>&1 || deny "Plan gate needs jq. Install jq, then try again."

found() { [ -n "$(find "$@" -print -quit 2>/dev/null)" ]; }
found -L / -prune -type d -iname '*' -path '*' ! -links 0 -samefile / || deny "Plan gate needs find with -L, -samefile, -iname and -quit (GNU or BSD find). Install it, then try again."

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

# Refuse paths that are not in plain form, before and after approval: .. segments, a part ending in a dot or space (Windows trims these),
# a second colon (alternate data stream), a ~ (Windows 8.3 short names) and the \\?\ prefix. Doubled slashes and /./ were already removed by norm.
case "$file" in
  *"/../"*|*"/.."|*[.\ ]/*|*[.\ ]|?*:*:*|*"/?/"*|*"~"*|*[[:cntrl:]]*) deny "Plan gate refuses paths that are not in plain form." ;;
esac

# Protected before and after approval: the approval marker, docs/plan/learnings.md (written only by a Bash command after the owner's card answer), the progress-check sidecar docs/plan/.progress-seen*, everything under .claude/
# (agents, skills, hooks, settings) and CLAUDE.md, CLAUDE.local.md and .mcp.json at the project root. The owner changes these by hand, and approves with the plan-approval skill (a Bash command), never through Edit or Write.
# Three checks, because a name can reach the same file in more than one way:
# 1. the path as text, compared without regard to ASCII case;
# 2. each folder on the way, and the file, compared with the real ones by identity (same device and inode), which catches
#    symlinks, hard links (all that is checked under .claude/worktrees/, whose links are not followed) and a file system that folds case or Unicode in its own way;
# 3. before approval only, the allow-list below, which accepts nothing but plain ASCII names.
reaches() { found -L "$1" -name worktrees -path '*/.claude/worktrees' -prune -o "${@:2}"; }
reached_through() {
  local q="$file" tests=()
  while [[ "$q" == "$root"/* ]]; do [ ! -e "$q" ] || tests+=(-o -samefile "$q"); q=${q%/*}; done
  [ "${#tests[@]}" -gt 0 ] && reaches "$1" "${@:2}" \( "${tests[@]:1}" \)
}
links_above() {
  local q="$root" tests=(-samefile /)
  while [[ $q == */* ]]; do [ ! -e "$q" ] || tests+=(-o -samefile "$q"); q=${q%/*}; done
  reaches "$root/.claude" \( "${tests[@]}" \)
}
regular() { [ -f "$1" ] && [ ! -L "$1" ]; }
inside=0; rel=""; engine_script=0
case "$file" in "$root"/*) inside=1; rel=${file#"$root"/} ;; esac
protected=0; haslink=0; badlink=""
if [ "$inside" = 1 ]; then
  lrel=$(printf '%s' "$rel" | tr 'A-Z' 'a-z')
  case "$lrel" in .claude|.claude/*|docs/plan/approved|docs/plan/items/*/approved|docs/plan/learnings.md|docs/plan/.progress-seen*|claude.md|claude.local.md|.mcp.json) protected=1 ;; esac
  same() { [ -e "$1" ] && [ -e "$2" ] && [ "$1" -ef "$2" ]; }
  p="$root"
  case "$lrel" in scripts/fsm|scripts/fsm/*) engine_script=1 ;; esac
  IFS=/ read -r -a parts <<< "$rel"
  for c in "${parts[@]}"; do
    p="$p/$c"
    same "$p" "$root/.claude" && protected=1
    same "$p" "$root/scripts/fsm" && engine_script=1
    [ -L "$p" ] && haslink=1
  done
  same "$file" "$root/docs/plan/learnings.md" && protected=1
  # The root marker and every item marker, including hard links to them. -iname because a case-folding file system may store the name in another case.
  same "$file" "$root/docs/plan/APPROVED" && protected=1
  [ -e "$file" ] && found "$root/docs/plan/items" -type f -iname APPROVED -samefile "$file" && protected=1
  same "$file" "$root/CLAUDE.md" && protected=1
  same "$file" "$root/CLAUDE.local.md" && protected=1
  same "$file" "$root/.mcp.json" && protected=1
  [ -e "$file" ] && found "$root/.claude" -type f -samefile "$file" && protected=1
  cut=(-samefile "$root" -prune -o)
  reached_through "$root/.claude" "${cut[@]}" && protected=1
  reached_through "$root/scripts/fsm" && engine_script=1
  if [[ "$lrel" != docs/plan/* ]]; then
    # With -L only a broken link still has type l. The /. makes find go through a scripts/fsm that is itself a link.
    ! links_above || badlink="A link in .claude/ leads to the project root or above. The owner must remove it: find .claude -type l"
    ! reaches "$root/.claude" "${cut[@]}" -type l || badlink="A link in .claude/ points to nothing. The owner must remove or repair it: find -L .claude -type l"
    ! found "$root/scripts/fsm/." -type l || engine_script=1
  fi
fi
[ "$protected" = 0 ] || deny "Protected file (.claude/ and what its links lead to, root CLAUDE.md, CLAUDE.local.md, .mcp.json, docs/plan/learnings.md or the approval marker). The owner edits it by hand. learnings.md is written only by a Bash command after the owner's card answer."
[ -z "$badlink" ] || deny "$badlink"

# Before and after approval: only paths written under the project folder as given by Claude Code,
# and none through a symbolic link, because a link can lead into .claude/ (also a new or dangling one).
[ "$inside" = 1 ] || deny "Plan gate allows only paths inside the project folder."
[ "$haslink" = 0 ] || deny "Plan gate refuses paths through symbolic links. Edit the real path."

# A file system may fold a root name such as .mcp.jſon onto .mcp.json, so root files need plain ASCII names.
re_root='^[A-Za-z0-9._ @+-]+$'
re_plan='^[A-Za-z0-9._ /@+-]+$'
blob_hash() {
  regular "$1" || return 0
  if command -v git >/dev/null 2>&1; then
    git hash-object --no-filters -- "$1" 2>/dev/null
  elif command -v shasum >/dev/null 2>&1; then
    { printf 'blob %s\0' "$(wc -c < "$1" | tr -d ' ')"; cat "$1"; } | shasum -a 1 | cut -d' ' -f1
  fi
}
marker_line() { sed -n "$1p" "$2" 2>/dev/null | tr -d '\r \t'; }

# Parallel items: with docs/plan/items, branch item/<id> picks the item. Code edits need the root marker (line 2 = hash of the shared files,
# so a change there blocks every item) and the item's marker (line 2 = plan hash, line 3 = the id, so a copied marker is refused).
# Anything unparsable leaves only docs/plan/ editable, never the root plan. The branch name is only matched against a fixed pattern, never evaluated.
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
        shared=""; sf=("$CLAUDE_PROJECT_DIR"/docs/plan/{intent,architecture,security}.md)
        if regular "${sf[0]}" && regular "${sf[1]}" && regular "${sf[2]}"; then
          shared=$(git hash-object --no-filters -- "${sf[@]}" 2>/dev/null) || shared=""
        fi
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

load_fsm_mode() {
  . "${BASH_SOURCE[0]%/*}/fsm-mode.sh" 2>/dev/null && declare -F fsm_engine_mode >/dev/null \
    || deny "Plan gate could not read fsm-mode.sh, so it cannot tell whether the state machine engine is on. Edit only docs/plan/."
}
# Without the engine its scripts are ordinary files.
if [ "$engine_script" = 1 ]; then load_fsm_mode; fsm_engine_mode || engine_script=0; fi

# The engine must also hold the approval (item $1, hash $2); any failure, or an engine that cannot say whether it is on, denies.
# $3 is the plan file behind that hash, the only place the opt-in line counts.
PLAN_ITEM=plan
engine_confirms() {
  load_fsm_mode
  fsm_engine_mode || return 0
  fsm_engine_call verify && fsm_engine_call show plan-approval "$1" \
    && [ "$(printf '%s\n' "$FSM_OUT" | sed -n '1s/^[^:]*: //p')" = approved ] \
    && [ "$(printf '%s\n' "$FSM_OUT" | sed -n 's/^plan_hash=//p')" = "$2" ] \
    || deny "The state machine engine does not confirm this plan approval (engine failed, plan-approval item missing, not approved, or its hash differs). Edit only docs/plan/ and fix it through scripts/fsm/fsm.sh."
  [ "$engine_script" = 0 ] || tr -d '\r' < "$3" | grep -qxF 'Engine edits: allowed' \
    || deny "scripts/fsm/ is the state machine engine (while it holds a symbolic link, every file outside docs/plan/ may be part of it). It can be edited only when the approved plan.md has the whole line: Engine edits: allowed. Add it to the plan and get it approved again."
}

legacy_open=0
[ "$items_mode" = 1 ] || { regular "$root_marker" && legacy_open=1; }
# docs/plan/ needs no fresh approval, unless the path there is another name for an engine script.
plan_doc=0; [[ "$lrel" == docs/plan/?* ]] && [ "$engine_script" = 0 ] && plan_doc=1
if [ "$items_open" = 1 ] || [ "$legacy_open" = 1 ]; then
  if [ "$legacy_open" = 1 ]; then
    # Stale approval: line 2 of the marker is the git blob hash of plan.md as approved. If plan.md has changed
    # since (or the hash is missing or unreadable), only docs/plan/ may be edited until the owner approves again.
    approved_hash=$(marker_line 2 "$root_marker")
    current_hash=$(blob_hash "$CLAUDE_PROJECT_DIR/docs/plan/plan.md")
    if [ -z "$approved_hash" ] || [ -z "$current_hash" ] || [ "$approved_hash" != "$current_hash" ]; then
      [ "$plan_doc" = 1 ] || deny "Plan changed since approval (or the marker has no hash). Edit only docs/plan/ until the owner approves again with the plan-approval skill."
    fi
    [ "$plan_doc" = 1 ] || engine_confirms "$PLAN_ITEM" "$approved_hash" "$CLAUDE_PROJECT_DIR/docs/plan/plan.md"
  fi
  [ "$items_open" = 0 ] || [ "$plan_doc" = 1 ] || engine_confirms "$id" "$plan_hash" "$item_dir/plan.md"
  [[ "$rel" == */* ]] || [[ "$rel" =~ $re_root ]] || deny "Plan gate refuses a root file name that is not plain ASCII."
  [[ "$rel" != */* ]] || [[ "${rel%/*}" =~ $re_plan ]] || deny "Plan gate refuses a folder name that is not plain ASCII."
  [[ "$lrel" != docs/plan/* ]] || [[ "$rel" =~ $re_plan ]] || deny "Plan gate refuses a docs/plan name that is not plain ASCII."
  exit 0
fi

# Not approved: allow only docs/plan/ with plain ASCII names.
# A file with more than one hard link is refused too, because the other name may be a source file.
re='^[A-Za-z0-9._ /@+-]+$'
if [ "$plan_doc" = 1 ] && [[ "$rel" =~ $re ]]; then
  [ ! -e "$file" ] || [ -z "$(find "$file" -prune -links +1 2>/dev/null)" ] && exit 0
fi
deny "Plan not approved. Run the plan-approval skill."
