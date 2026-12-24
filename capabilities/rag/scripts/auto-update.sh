#!/usr/bin/env bash
# Keep the library current from your code with no hand editing.
#   scripts/auto-update.sh              # pull the source repo; if it changed, draft, test and ingest entries
#   scripts/auto-update.sh --dry-run    # show what it would do, change nothing, spend nothing
#
# Steps: git pull the source repo -> if source files changed since the last run, ask `claude -p`
# (your logged-in CLI, no API key) to draft up to 3 new entries into library/_drafts/ -> each draft
# must pass its own tests (scripts/verify.sh) or it is moved to library/_rejected/ -> ingest the rest.
# Needs in .env: RAG_SOURCE_REPO=/absolute/path/to/bc-gramcast   (optional: CLAUDE_BIN, MAX_DRAFTS)
# State: .auto-update-state (last commit seen). Log: .auto-update.log.
. "$(dirname "$0")/_common.sh"
dry=0; [ "${1:-}" = "--dry-run" ] && dry=1
repo="${RAG_SOURCE_REPO:-}"
[ -n "$repo" ] && [ -d "$repo/.git" ] || die "Set RAG_SOURCE_REPO=/absolute/path/to/your/repo in $ROOT/.env"
claude_bin="${CLAUDE_BIN:-claude}"
max="${MAX_DRAFTS:-3}"
state="$ROOT/.auto-update-state"
log() { printf '[%s] %s\n' "$(date '+%d/%m/%Y %H:%M:%S')" "$(printf '%s' "$*" | LC_ALL=C tr -c ' -~' '?')"; }

[ "$dry" = 1 ] || { need "$claude_bin" "Install Claude Code."; need uv "Install uv."; require_db; require_embedder; }

[ "$dry" = 1 ] || git -C "$repo" pull -q --ff-only || warn "git pull failed in $repo; using what is there"
head="$(git -C "$repo" rev-parse HEAD)"
last="$(cat "$state" 2>/dev/null || true)"
if [ -z "$last" ]; then
  # First run: only look at the last 10 commits, not the whole history.
  last="$(git -C "$repo" rev-list --max-count=10 HEAD | tail -1)~1"
  git -C "$repo" rev-parse -q --verify "$last" >/dev/null || last="$(git -C "$repo" rev-list --max-parents=0 HEAD | tail -1)"
fi
[ "$head" != "$(git -C "$repo" rev-parse "$last" 2>/dev/null)" ] || { log "No new commits in $repo."; exit 0; }

files="$(git -C "$repo" diff --name-only "$last" "$head" -- '*.rs' '*.ts' '*.tsx' ':!*.test.*' ':!*/tests/*' | head -200)"
if [ -z "$files" ]; then
  log "New commits but no Rust/TS source changes; nothing to draft."
  [ "$dry" = 1 ] || echo "$head" > "$state"
  exit 0
fi
log "Source changed since ${last:0:8}: $(echo "$files" | wc -l | tr -d ' ') files."
if [ "$dry" = 1 ]; then echo "$files"; say "Dry run: would draft up to $max entries from the above and ingest the ones that pass their tests."; exit 0; fi

mkdir -p library/_drafts/rust library/_drafts/react library/_rejected
prompt="You maintain a library of vetted code entries in $ROOT/library (read README.md 'Adding entries' and two existing entries per language first).
The source repo $repo changed between commits $last and $head (use git -C $repo log/diff/show).
Task: add 0 to $max NEW entries, only for patterns that are reusable in other work, not already covered by an entry in library/ (read the when_to_use lines to check), and that actually appear in the changed code.
Rules:
- Write each entry as a file in library/_drafts/rust/*.rs or library/_drafts/react/*.ts(x), with the same // --- header as existing entries (unique id, kind, framework, title, when_to_use written as an agent would ask for it, deps). React entries need a sibling *.test.ts(x) with its own header. A Rust id is its file name without .rs.
- When an entry comes from the changed source code, add two more header lines: 'source: <path relative to the repo root>@$head' (use exactly that full commit sha, path characters A-Za-z0-9_./- only) and 'source_quote: <one line copied exactly from that file at that commit>' (one line, no tabs, at most 200 characters). Check the quote with git -C $repo show $head:<path>. Leave both out if the entry is not from the changed code.
- Rust entries must contain their own #[cfg(test)] tests and compile with only deps declared in verify/rust/Cargo.toml.
- No secrets, URLs with credentials, user data, or project-specific names; generalise names.
- Do NOT edit or delete any existing file. If nothing qualifies, write nothing.
Finish by printing one line per entry written: its path and why."
log "Asking $claude_bin for drafts..."
"$claude_bin" -p "$prompt" --output-format json --permission-mode acceptEdits \
  --allowedTools "Read Write Glob Grep Bash(git -C $repo log:*) Bash(git -C $repo diff:*) Bash(git -C $repo show:*)" \
  --add-dir "$repo" > "$ROOT/.auto-update.last.json" || { warn "claude run failed; will retry next time"; exit 1; }
python3 - <<'PY' || true
import json; d=json.load(open(".auto-update.last.json")); u=d.get("usage",{})
print("claude usage: in=%s cache_create=%s cache_read=%s out=%s turns=%s" % (u.get("input_tokens"),u.get("cache_creation_input_tokens"),u.get("cache_read_input_tokens"),u.get("output_tokens"),d.get("num_turns")))
PY

printable() { LC_ALL=C sed $'s/\033\\[[0-9;]*m//g' | LC_ALL=C tr -c '\n -~' '?'; }

unfit() {
  local lang="$1" f n own=0; shift
  for f in "$@"; do
    n="${f##*/}"
    [ ! -L "$f" ] || { echo "it is a symbolic link"; return; }
    case "$n" in *[!A-Za-z0-9_.-]*) echo "its file name has characters other than A-Z a-z 0-9 . _ -"; return ;; esac
    [ ! -e "library/$lang/$n" ] && [ -z "$(find "library/$lang" -maxdepth 1 -iname "${n%.*}.*")" ] || { echo "the library already has a file of that name"; return; }
    case "$n" in *.test.ts|*.test.tsx) own=1 ;; esac
  done
  [ "$lang" != react ] || [ "$own" = 1 ] || { echo "it has no test file of its own"; return; }
  python3 verify/claim.py "$@" 2>&1
}

why_failed() {
  local failed f; failed="$(sed -n 's/^FAIL: //p' <<<"$1" | paste -sd';' -)"; shift
  [ -n "$failed" ] || { echo "the check did not finish; see .auto-update.log"; return; }
  for f in "$@"; do
    case ";$failed;" in *"/${f##*/};"*|*"/${f##*/} ("*) echo "its own test failed: $failed"; return ;; esac
  done
  case "$failed" in src/library/*|library/*) echo "another library test failed: $failed" ;; *) echo "the check failed: $failed" ;; esac
}

check_draft() {
  local lang="$1" out rc=0; shift
  uv run --quiet python -m rag.stale --repo "$repo" --strict --files "$1" 2>&1 | printable >>"$ROOT/.auto-update.log" \
    || { echo "its source or source_quote was not found or is malformed"; return; }
  out="$(scripts/verify.sh "$lang" 2>&1)" || rc=$?
  printable <<<"$out" >>"$ROOT/.auto-update.log"
  [ "$rc" = 0 ] || why_failed "$out" "$@"
}

move_group() {
  local i n from
  for i in "${!group[@]}"; do
    n="${group[i]##*/}"
    for from in "${group[i]}" ${stamps:+"library/$lang/$n"}; do
      [ "$from" != "$1/$n" ] || break
      [ -e "$from" ] || [ -L "$from" ] || continue
      mv "$from" "$1/"; break
    done
    group[i]="$1/$n"
  done
}

restore_stamps() {
  local new=library/.verified.json.restore
  rm -f "$new" && printf '%s\n' "$stamps" >"$new" && mv -f "$new" library/verified.json || { rm -f "$new"; return 1; }
}

reject() {
  local lost=""
  [ -z "$stamps" ] || restore_stamps || lost=1
  move_group library/_rejected
  [ -n "$stamps" ] || python3 verify/claim.py "${group[@]}" >/dev/null 2>&1 || true
  log "REJECTED $name ($1; kept in library/_rejected/)"
  [ -z "$lost" ] || { undecided=""; log "ERROR: could not put library/verified.json back; check it before the next ingest"; exit 1; }
}

undecided=""
trap 'trap "" INT TERM; [ -z "$undecided" ] || { undecided=""; reject "the run stopped before it was decided"; }' EXIT
trap 'exit 143' TERM
trap 'exit 130' INT

# Move each draft into the library, test it alone, reject it if it fails.
added=()
for lang in rust react; do
  ext=rs; [ $lang = react ] && ext='ts*'
  for d in library/_drafts/$lang/*.$ext; do
    [ -e "$d" ] || continue
    case "$d" in *.test.*) continue ;; esac
    base="${d%.*}"; group=("$d"); for t in "$base".test.*; do [ -e "$t" ] && group+=("$t"); done
    name="$(basename "$d")" stamps=""
    why="$(unfit $lang "${group[@]}")" || why="${why:-it could not be checked}"
    undecided=1
    if [ -z "$why" ]; then
      stamps="$(cat library/verified.json)"
      move_group "library/$lang"
      why="$(check_draft $lang "${group[@]}")"
    fi
    if [ -z "$why" ]; then added+=("$name"); log "ACCEPTED $name"; else reject "$why"; fi
    undecided=""
  done
done
rmdir library/_drafts/rust library/_drafts/react library/_drafts 2>/dev/null || true
echo "$head" > "$state"
if [ ${#added[@]} -gt 0 ]; then scripts/ingest.sh --prune; log "Added ${#added[@]}: ${added[*]}"; else log "No new entries accepted."; fi
