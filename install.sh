#!/usr/bin/env bash
# Lightweight installer for the BC Guides harness.
# Usage: ./install.sh [--help] [--reconfigure | --upgrade [--dry-run | --approved-in-chat]] [--commit | --no-commit] [--answers <file>] [target-dir]    (default: current directory)
# Copies template/ into the target without overwriting anything, looks at the
# codebase, asks a few questions and records the answers in CLAUDE.md.
# If CLAUDE.md already has the installer's "## Project" section (the heading and its
# "The commands above override" line, outside code fences) the project is set up: the
# questions are skipped and the answers kept. --reconfigure asks again and replaces only
# the lines the installer wrote in that section.
# In a git repo, after asking (Enter means yes), it commits only the new files it wrote, in as many
# commits as it takes to fit the 400 line limit (grouped by folder, packed by size), and checks the commits are still there afterwards.
# --commit skips the question, --no-commit skips the whole step. It never uses --no-verify. A folder name starting with - needs --.
# The installer also records a base in .claude/harness-base/ (a copy of the template CLAUDE.md and manifest.sha256, the
# sha256 of each template file it wrote under .claude/, .github/scripts/, ci.yml and check.yml). It is committed with the other files.
# --upgrade brings a set-up project up to the current template. Run it in your own terminal, not inside Claude Code
# (the plan gate refuses edits to .claude/). --dry-run changes nothing and lists what it would do. --approved-in-chat lifts only that refusal. It uses the base to tell your edits from old template text. Files under
# .claude/, .github/scripts/, .github/workflows/ci.yml and .github/workflows/check.yml: equal to the new template, unchanged; equal to the base, so you
# never edited them, replaced after a copy to .harness-backup/<timestamp>/; edited by you (or not in the manifest) and the template has moved since the base, kept, with the
# new version in <backup>/incoming/ (if the template has not moved, there is nothing to bring: counted as unchanged); removed by you, left out. Files new to the template are added. Other template files (docs/
# and so on) are copied only when missing. Files that are not in the template are never touched. Writes go through a temp file and mv.
# CLAUDE.md is merged line by line against the base: lines new in the template since the base are added. A line the template
# reworded is replaced in place only when it is a byte-equal copy of the base line and the template line takes its place in the
# same stretch of the section; otherwise your line stays, the new one is added and a note says the template no longer has the old one.
# Nothing else of yours is edited or removed (checked before CLAUDE.md is written). With no base (installed before it existed) CLAUDE.md is not changed: the template is saved as CLAUDE.harness.md to
# compare by hand, files that differ are replaced with a backup as before, and the base is created for next time.
# The stack comes from the "- Stack:" line in the Project section (file detection only without it). With a non-Rust stack, the three Rust-only files (rust-toolchain.toml, deny.toml, ci.yml) are removed only if unchanged, on one typed yes, after a backup; changed or uncommitted ones are kept and named.
# In a git repo it refuses while a file it would change has uncommitted edits (or git cannot say), keeps .harness-backup/
# out of git through .git/info/exclude, and commits only what it changed (the secret scan runs again after the question).
set -eu

# Printed or recorded text loses control characters and bidi overrides (the set in install.ps1), repeating as removal can join bytes.
strip_hidden() {
  local out
  out="$({ cat; printf 'x\n'; } | LC_ALL=C sed -e ':a' -e $'s/\302[\200-\237]//g' -e $'s/\342\200[\252-\256]//g' -e $'s/\342\201[\246-\251]//g' -e 'ta')" || return
  printf '%s' "${out%x}"
}
clean() { LC_ALL=C tr -d '\000-\011\013-\037\177' | strip_hidden; }
clean_answer() { LC_ALL=C tr -d '[:cntrl:]' | strip_hidden; }
shown_path() { printf '%s' "$1" | LC_ALL=C tr -d '\n' | clean; }

SRC="$(cd "$(dirname "$0")" && pwd)/template"
TARGET=""; reconf=0; upgrade=0; flags=1; commit_mode=ask; written=(); rep=(); add=(); upg=(); unchanged=0
answers=""; answers_given=0; want_answers=0; rerun=(); dry_run=0; approved=0
for a in "$@"; do
  if [ "$want_answers" = 1 ]; then answers="$a"; want_answers=0; continue; fi
  if [ "$flags" = 1 ]; then
    case "$a" in
      --) flags=0; continue ;;
      --help) sed -n 's/^# Usage: /Usage: /p' "$0"; exit 0 ;;
      --reconfigure) reconf=1; rerun+=("$a"); continue ;;
      --upgrade) upgrade=1; rerun+=("$a"); continue ;;
      --dry-run) dry_run=1; rerun+=("$a"); continue ;;
      --approved-in-chat) approved=1; continue ;;
      --commit) [ "$commit_mode" = no ] || commit_mode=yes; rerun+=("$a"); continue ;;
      --no-commit) commit_mode=no; rerun+=("$a"); continue ;;
      --answers)
        [ "$answers_given" = 0 ] || { echo "--answers can only be given once." >&2; exit 2; }
        answers_given=1; want_answers=1; continue ;;
      -*) echo "Unknown option: $(shown_path "$a") (use -- before a folder name that starts with -)" >&2; exit 2 ;;
    esac
  fi
  [ -z "$TARGET" ] || { echo "Only one target folder is allowed." >&2; exit 2; }
  TARGET="$a"
done
[ "$upgrade$reconf" != 11 ] || { echo "--upgrade and --reconfigure cannot be used together." >&2; exit 2; }
[ "$want_answers" = 0 ] || { echo "--answers needs a file name." >&2; exit 2; }
[ "$upgrade$answers_given" != 11 ] || { echo "--upgrade keeps the recorded answers, so --answers cannot be used with it. Nothing was changed." >&2; exit 2; }
bad_flags() { echo "$1 Nothing was changed." >&2; exit 2; }
[ "$upgrade$dry_run" != 01 ] || bad_flags "--dry-run only works with --upgrade."
[ "$upgrade$approved" != 01 ] || bad_flags "--approved-in-chat only works with --upgrade."
[ "$dry_run$approved" != 11 ] || bad_flags "A dry run changes nothing and needs no approval, so leave --approved-in-chat out."
[ "$approved" = 0 ] || [ -n "${CLAUDECODE:-}" ] || bad_flags "--approved-in-chat is only for a run inside Claude Code. Leave it out in your own terminal."
[ "$dry_run" = 0 ] || export GIT_OPTIONAL_LOCKS=0
TARGET="${TARGET:-.}"
[ -d "$TARGET" ] || { echo "Target folder not found: $(shown_path "$TARGET")" >&2; exit 1; }
case "$TARGET" in /*) ;; *) TARGET="./$TARGET" ;; esac
dir="$(CDPATH= cd -P -- "$TARGET" 2>/dev/null && pwd && echo x)" || { echo "Cannot open the target folder: $(shown_path "$TARGET")" >&2; exit 1; }
TARGET="${dir%?x}"
setup_done=0; harness=0
project_section() {
  awk '
    { sub(/\r$/, "") }
    /^```/ { f = !f; next }
    !f && /^## / { insec = (!seen && $0 == "## Project"); if (insec) seen = 1; next }
    !f && insec { print }' "$1"
}
if [ -f "$TARGET/CLAUDE.md" ] && project_section "$TARGET/CLAUDE.md" | grep -q '^- The commands above override the default'; then setup_done=1; fi

if [ "$setup_done" = 1 ] && [ "$reconf" = 1 ] && [ -L "$TARGET/CLAUDE.md" ]; then
  echo "CLAUDE.md is a symbolic link. Edit the real file by hand, or point --reconfigure at the folder that holds it." >&2; exit 1
fi

if [ "$upgrade" = 1 ]; then
  [ "$setup_done" = 1 ] || { echo "Not set up yet. Run the installer without --upgrade first." >&2; exit 1; }
  [ ! -L "$TARGET/CLAUDE.md" ] || { echo "CLAUDE.md is a symbolic link. Merge the template into the real file by hand. Nothing was changed." >&2; exit 1; }
  [ -z "${CLAUDECODE:-}" ] || [ "$dry_run$approved" != 00 ] || { echo "Run --upgrade from your own terminal, not inside Claude Code. The plan gate refuses edits to .claude/ once a plan exists. Nothing was changed." >&2; exit 1; }
fi

in_list() { local n="$1" q; shift; for q in "$@"; do [ "$q" = "$n" ] && return 0; done; return 1; }
ANSWER_KEYS=(name purpose stack test lint deploy)
bad_answers() { echo "Cannot use the answers file: $1. It takes one key=value line each for: ${ANSWER_KEYS[*]}. Nothing was changed." >&2; exit 1; }
read_answers() {
  local LC_ALL=C line key val n=0 seen=()
  { [ -f "$1" ] && [ -r "$1" ]; } || bad_answers "cannot read it (it must be a readable, regular file)"
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n+1)); line="${line%$'\r'}"
    [ -n "$line" ] || continue
    key="${line%%=*}"
    { [ "$key" != "$line" ] && in_list "$key" "${ANSWER_KEYS[@]}"; } || bad_answers "line $n: unknown answer"
    ! in_list "$key" "${seen[@]+"${seen[@]}"}" || bad_answers "line $n: $key is given twice"
    val="$(printf '%s' "${line#*=}" | clean_answer)"
    [ -n "${val// /}" ] || bad_answers "line $n: no answer for $key"
    printf -v "ans_$key" '%s' "$val"; seen+=("$key")
  done < "$1"
  for key in "${ANSWER_KEYS[@]}"; do in_list "$key" "${seen[@]+"${seen[@]}"}" || bad_answers "no answer for $key"; done
}
if [ "$answers_given" = 1 ]; then
  read_answers "$answers"
  case "$answers" in /*) ;; *) answers="$PWD/$answers" ;; esac
  rerun+=(--answers "$answers")
  exec </dev/null
fi
rerun+=("$TARGET")

# --- Discovery (read-only) ---
stack="Rust"; test_cmd="cargo nextest run --workspace"; lint_cmd="cargo clippy --workspace --all-targets -- -D warnings"
if [ -f "$TARGET/Cargo.toml" ]; then :
elif [ -f "$TARGET/package.json" ]; then stack="Node"; test_cmd="npm test"; lint_cmd="npm run lint"
elif [ -f "$TARGET/pyproject.toml" ] || [ -f "$TARGET/requirements.txt" ]; then stack="Python"; test_cmd="pytest"; lint_cmd="ruff check ."
elif [ -f "$TARGET/go.mod" ]; then stack="Go"; test_cmd="go test ./..."; lint_cmd="go vet ./..."
fi
found=""
[ -d "$TARGET/.git" ] && found="$found git"
[ -d "$TARGET/web" ] && found="$found web/"
[ -f "$TARGET/wrangler.toml" ] && found="$found wrangler.toml"
[ -d "$TARGET/.github/workflows" ] && found="$found CI"
recorded_stack() {
  project_section "$TARGET/CLAUDE.md" | awk '/^- Stack:/ { sub(/^- Stack:[ \t]*/, ""); sub(/[ \t]+$/, ""); print; exit }' | clean
}
is_rust_stack() { printf '%s\n' "$1" | grep -iqw rust; }
CI_REL=.github/workflows/ci.yml
CHECK_REL=.github/workflows/check.yml
RUST_ONLY_RELS=(rust-toolchain.toml deny.toml "$CI_REL")
is_rust_only() { in_list "$1" "${RUST_ONLY_RELS[@]}"; }
# An upgrade, or a plain re-run of a set-up project, trusts the "- Stack:" line the owner confirmed over file detection.
stack_src=""; stack_recorded=0
keeping_answers() { [ "$setup_done" = 1 ] && [ "$reconf" = 0 ]; }
resolve_stack() {
  local rec
  { [ "$upgrade" = 1 ] || keeping_answers; } || return 0
  rec="$(recorded_stack)"
  [ -n "$rec" ] || return 0
  stack="$rec"; case "$stack" in [Rr][Uu][Ss][Tt]) stack=Rust;; esac
  stack_src=" (from the Project section of CLAUDE.md)"; stack_recorded=1
}
resolve_stack
echo "Looking at $(shown_path "$TARGET")"
echo "  Stack: $stack$stack_src"
echo "  Also found:${found:- nothing else}"

# git with fsmonitor off, and a list of ":(literal)" pathspecs (see the commit step below).
g() { git -C "$TARGET" -c core.fsmonitor=false -c core.quotepath=off "$@"; }
litarr() { LIT=(); local p; for p in "$@"; do LIT+=(":(literal)$p"); done; }
in_work_tree() { [ "$(g rev-parse --is-inside-work-tree 2>/dev/null)" = true ]; }
git_refused() {
  local p="$TARGET"
  ! in_work_tree || return 1
  while :; do { [ ! -e "$p/.git" ] && [ ! -L "$p/.git" ]; } || { REFUSED_GIT="$p/.git"; return 0; }; [ "$p" != / ] || return 1; p="${p%/*}"; p="${p:-/}"; done
}
# Sets TC_OUT to the git status lines for the paths, minus untracked ones. Returns 2, with git's own message in TC_OUT, when git cannot answer.
tracked_changes() {
  local all; litarr "$@"
  all="$(g status --porcelain -- "${LIT[@]}" 2>&1)" || { TC_OUT="$all"; return 2; }
  TC_OUT="$(printf '%s\n' "$all" | grep -v '^?? ' || true)"
}
skip_rust() { echo "  skipped $1 (Rust only)"; }

parents_of() {
  local par="$TARGET" sg; local -a segs
  PARENTS=()
  case "$1" in */*) ;; *) return 0 ;; esac
  IFS=/ read -r -a segs <<< "${1%/*}"
  for sg in "${segs[@]}"; do [ "$sg" = . ] && continue; par="$par/$sg"; PARENTS+=("$par"); done
}
# True when a folder between the target and the file $1 is a symbolic link (never write through one).
parent_is_link() {
  local par; parents_of "$1"
  for par in "${PARENTS[@]+"${PARENTS[@]}"}"; do [ -L "$par" ] && return 0; done
  return 1
}

# Prints the first folder on the way to the file $1 that is really a regular file (a write there could never work).
parent_is_file() {
  local par; parents_of "$1"
  for par in "${PARENTS[@]+"${PARENTS[@]}"}"; do
    if [ -e "$par" ] && [ ! -d "$par" ]; then echo "$par"; return 0; fi
  done
  return 1
}

probe_file=""; probe_dirs=()
probe_clean() {
  local i
  [ -z "$probe_file" ] || rm -f -- "$probe_file" 2>/dev/null || true
  for ((i=${#probe_dirs[@]}-1; i>=0; i--)); do rmdir -- "${probe_dirs[$i]}" 2>/dev/null || true; done
  probe_file=""; probe_dirs=()
}
write_refused() {
  probe_clean
  {
    printf 'Cannot write to %s, so nothing was changed. Inside Claude Code or another sandbox, run the installer in your own terminal:\n' "$(shown_path "$1")"
    LC_ALL=C printf '  bash %q' "$(dirname "$SRC")/install.sh"; LC_ALL=C printf ' %q' "${rerun[@]}"; echo
    echo "Otherwise check that path: its permissions, and that it is not a file where a folder belongs."
  } >&2
  exit 1
}
blocked=()
# A dry run writes nothing, so it asks the system instead of trying, and reports rather than stops: a sandbox may differ.
would_block() { in_list "$1" "${blocked[@]+"${blocked[@]}"}" || blocked+=("$1"); }
look_write() {
  local p="$TARGET/$1"
  while [ ! -e "$p" ] && [ ! -L "$p" ]; do p="${p%/*}"; done
  if [ "$p" != "$TARGET/$1" ]; then { [ -d "$p" ] && [ -w "$p" ]; } || would_block "$p"
  elif [ ! -w "$p" ]; then would_block "$p"
  elif [ "${2:-}" = beside ] && [ ! -w "${p%/*}" ]; then would_block "${p%/*}"; fi
}
check_temp() { probe_file="$(mktemp 2>/dev/null)" || write_refused "the temporary folder ${TMPDIR:-/tmp}"; probe_clean; }
probe_mkdir() { probe_dirs+=("$1"); mkdir -- "$1" 2>/dev/null || write_refused "$1"; }
# A missing file is tried as a folder of that name (same access, no empty file left by a kill); folders are recorded before mkdir so a signal still removes them.
can_create() {
  local par
  ! parent_is_link "$1" && [ ! -L "$TARGET/$1" ] || return 0
  [ "$dry_run" = 0 ] || { look_write "$1"; return 0; }
  parents_of "$1"
  for par in "${PARENTS[@]+"${PARENTS[@]}"}"; do [ -d "$par" ] || probe_mkdir "$par"; done
  probe_mkdir "$TARGET/$1"; probe_clean
}
# Stops when what is at $1 cannot stand for a file: a device, pipe or socket (how a sandbox masks a path), or an empty folder.
refuse_blocked() {
  { [ -e "$1" ] && [ ! -L "$1" ] && [ ! -f "$1" ]; } || return 0
  { [ ! -d "$1" ] || [ -z "$(ls -A "$1" 2>/dev/null)" ]; } || return 0
  write_refused "$1"
}
is_emptied() {
  case "$1" in .claude/*) [ -f "$TARGET/$1" ] && [ ! -s "$TARGET/$1" ] && [ -s "$SRC/$1" ] ;; *) return 1 ;; esac
}
refuse_emptied() {
  is_emptied "$1" || return 0
  echo "$(shown_path "$TARGET/$1") is empty, but the template's copy is not, so nothing was changed. $2" >&2
  exit 1
}
can_write() {
  local f="$TARGET/$1"
  if [ ! -e "$f" ]; then can_create "$1"; return 0; fi
  refuse_blocked "$f"
  plain_file "$1" || return 0
  [ "$dry_run" = 0 ] || { look_write "$@"; return 0; }
  ( : >> "$f" ) 2>/dev/null || write_refused "$f"
  [ "${2:-}" = beside ] || return 0
  probe_file="$(mktemp "$f.harness-tmp.XXXXXXXX" 2>/dev/null)" || write_refused "$(dirname "$f")"
  probe_clean
}
base_scope() {
  if [ "$upgrade" = 1 ]; then echo all
  elif [ "$reconf" = 1 ]; then :
  elif [ "$setup_done" = 0 ]; then echo all
  elif base_ok; then echo manifest; fi
}
check_record() {
  local scope="$1" m="$TARGET/$base_rel/manifest.sha256" c="$TARGET/$base_rel/CLAUDE.md"; shift
  [ -n "$scope" ] && [ -n "$hasher" ] || return 0
  { [ -f "$m" ] && manifest_matches "$m" "$@"; } || can_write "$base_rel/manifest.sha256" beside
  [ "$scope" = manifest ] || { [ -f "$c" ] && cmp -s "$SRC/CLAUDE.md" "$c"; } || can_write "$base_rel/CLAUDE.md" beside
}

# --- Base record: .claude/harness-base/ holds a copy of the template CLAUDE.md and a manifest of sha256 hashes of the
# replace-set files as the installer last wrote them. --upgrade uses it to tell the owner's edits from old template text.
base_rel=.claude/harness-base; base_rel_abs="$TARGET/$base_rel"
if command -v sha256sum >/dev/null 2>&1; then hasher="sha256sum"
elif command -v shasum >/dev/null 2>&1; then hasher="shasum -a 256"
else hasher=""; fi
hash_of() { $hasher < "$1" | cut -d' ' -f1; }
# The hash the manifest recorded for a path (empty when there is none).
mf_hash() { awk -v r="$1" '{ sub(/\r$/, "") } length($0) > 66 && substr($0, 67) == r { print substr($0, 1, 64); exit }' "$TARGET/$base_rel/manifest.sha256" 2>/dev/null || true; }
# The mode of file $1 as octal digits, masked with the octal $2 (755 for a template file, so no group or other write bit).
file_mode() {
  local m; m="$(stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1" 2>/dev/null)" || m=""
  case "$m" in [0-7][0-7][0-7]|[0-7][0-7][0-7][0-7]) printf '%o' $(( 8#$m & 8#$2 )) ;; *) if [ -x "$1" ]; then echo 755; else echo 644; fi ;; esac
}
# Makes a temp file beside $2 (mktemp: a random name, created exclusively, so nothing already there is followed or reused; it must be a plain file), fills it
# from $1 and gives it the mode of $3 (masked by $4). The caller moves it into place with mv -f and clears cur_tmp.
cur_tmp=""
stage_tmp() {
  local t
  t="$(mktemp "$2.harness-tmp.XXXXXXXX" 2>/dev/null)" || { echo "Could not write ${2#"$TARGET"/}." >&2; exit 1; }
  cur_tmp="$t"
  [ -f "$t" ] && [ ! -L "$t" ] || { echo "Could not write ${2#"$TARGET"/}." >&2; exit 1; }
  cat "$1" > "$t" && chmod "$(file_mode "$3" "$4")" "$t" || { echo "Could not write ${2#"$TARGET"/}." >&2; exit 1; }
}
put_blocked() { [ -L "$TARGET/$1" ] || [ -d "$TARGET/$1" ] || parent_is_link "$1"; }
# Copies $1 to $TARGET/$2 via a temp file beside it and mv -f, so a swapped-in link is replaced, not written through. "new" as $3: nothing may be there (looked at again before mv), mode follows the umask.
put_file() {
  local dest="$TARGET/$2" mask=755
  if put_blocked "$2"; then echo "  skipped $2 (a symbolic link or a folder is in the way)"; return 1; fi
  mkdir -p "$(dirname "$dest")" || { echo "Could not make the folder for $2." >&2; exit 1; }
  [ "${3:-}" != new ] || mask="$(printf '%o' $(( 8#755 & ~8#$(umask) )))"
  stage_tmp "$1" "$dest" "$1" "$mask"
  if [ "${3:-}" = new ] && { [ -e "$dest" ] || [ -L "$dest" ] || parent_is_link "$2"; }; then
    rm -f -- "$cur_tmp"; cur_tmp=""; echo "  skipped $2 (something appeared there while the installer ran)"; return 1
  fi
  mv -f "$cur_tmp" "$dest" || { echo "Could not write $2." >&2; exit 1; }
  cur_tmp=""
}
same_plain() { [ -f "$TARGET/$2" ] && [ ! -L "$TARGET/$2" ] && cmp -s "$1" "$TARGET/$2"; }
put_if_changed() {
  ! same_plain "$1" "$2" || return 0
  if put_file "$1" "$2"; then echo "  wrote $2"; written+=("$2"); fi
}
# Template hash for each replace-set file that equals it or is in the arguments (about to be written), else the old line (owner edits are never recorded); ci.yml whatever the stack.
manifest_lines() {
  local f rel h q
  while IFS= read -r -d '' f; do
    rel="${f#"$SRC"/}"; in_replace_set "$rel" || continue
    if in_list "$rel" "$@" || { ! in_list "$rel" "${assume_gone[@]+"${assume_gone[@]}"}" && [ -f "$TARGET/$rel" ] && [ ! -L "$TARGET/$rel" ] && cmp -s "$f" "$TARGET/$rel"; }; then h="$(hash_of "$f")"; else h="$(mf_hash "$rel")"; fi
    if [ -z "$h" ] && [ "$base_present" = 0 ] && [ ! -e "$TARGET/$rel" ]; then for q in "${left_out[@]+"${left_out[@]}"}"; do [ "$q" != "$rel" ] || h="$(hash_of "$f")"; done; fi
    [ -z "$h" ] || printf '%s  %s\n' "$h" "$rel"
  done < <(find "$SRC" -type f -print0) | LC_ALL=C sort
}
manifest_matches() {
  local t rc=0 f="$1"; shift
  t="$(mktemp)"; manifest_lines "$@" > "$t"
  cmp -s "$t" "$f" || rc=1
  rm -f "$t"; return "$rc"
}
manifest_due() {
  local f="$TARGET/$base_rel/manifest.sha256"
  ! put_blocked "$base_rel/manifest.sha256" && ! { [ -f "$f" ] && manifest_matches "$f" "$@"; }
}
write_base() {
  # "manifest" as $1: a plain re-run of the installer, which did not merge CLAUDE.md, so the base CLAUDE.md is left as it is.
  if [ -z "$hasher" ]; then echo "Neither sha256sum nor shasum was found, so the base record was not written. A later --upgrade cannot tell your edits from old template text."; return 0; fi
  local m; m="$(mktemp)"; chmod 644 "$m"
  manifest_lines > "$m"
  put_if_changed "$m" "$base_rel/manifest.sha256"; [ "${1:-}" = manifest ] || put_if_changed "$SRC/CLAUDE.md" "$base_rel/CLAUDE.md"
  rm -f "$m"
}

# True when the recorded base can be trusted: both files are real, non-empty files, no link is in the way, and the base CLAUDE.md has a heading.
base_ok() {
  local m="$TARGET/$base_rel/manifest.sha256" c="$TARGET/$base_rel/CLAUDE.md"
  [ -f "$m" ] && [ -s "$c" ] && [ -f "$c" ] && [ ! -L "$m" ] && [ ! -L "$c" ] && ! parent_is_link "$base_rel/manifest.sha256" || return 1
  # A base with no "## " line outside a code fence (blank, or just text) is no base either.
  awk '{ sub(/\r$/, "") } /^```/ { f = !f } !f && /^## / { found = 1 } END { exit !found }' "$c"
}
# True for a Rust project. A recorded Stack line decides alone; only without one do the base's ci.yml and a ci.yml that runs cargo count.
stack_rust() {
  local ci="$TARGET/$CI_REL"
  is_rust_stack "$stack" && return 0
  [ "$stack_recorded" = 0 ] || return 1
  [ "$base_present" = 1 ] && [ -n "$(mf_hash "$CI_REL")" ] && return 0
  [ -f "$ci" ] && [ ! -L "$ci" ] && grep -q cargo "$ci" 2>/dev/null
}
# Says what sits at a Rust-only path: link, missing, unchanged (its hash is the template's or the base's) or changed. Never reads through a link.
rust_only_class() {
  local f="$TARGET/$1" bh=""
  if [ -L "$f" ] || parent_is_link "$1"; then echo link; return; fi
  [ -e "$f" ] || { echo missing; return; }
  [ -f "$f" ] || { echo changed; return; }
  if cmp -s "$f" "$SRC/$1"; then echo unchanged; return; fi
  [ -n "$hasher" ] && [ "$base_present" = 1 ] && bh="$(mf_hash "$1")"
  if [ -n "$bh" ] && [ "$(hash_of "$f")" = "$bh" ]; then echo unchanged; else echo changed; fi
}
rust_has_uncommitted() {
  local rc=0
  in_work_tree || { git_refused; return; }
  tracked_changes "$1" || rc=$?
  [ "$rc" -ne 0 ] || [ -n "$TC_OUT" ]
}
rust_keep_reason() {
  local cls; cls="$(rust_only_class "$1")"
  case "$cls" in
    missing) return 1 ;;
    changed) echo "but you changed it" ;;
    link) echo "but it is a symbolic link" ;;
    *) ! rust_has_uncommitted "$1" || echo "uncommitted changes" ;;
  esac
}
keep_rust() { echo "  kept $1 (${3-Rust only, }$2)"; }
up_rust_only() {
  local rel="$1" why
  [ "$stack_recorded" = 1 ] || { skip_rust "$rel"; return 0; }
  why="$(rust_keep_reason "$rel")" || { skip_rust "$rel"; return 0; }
  if [ -n "$why" ]; then keep_rust "$rel" "$why"; return 0; fi
  rm_offer+=("$rel"); skip_rust "$rel"
}
is_yes() {
  local a="$1"
  a="${a#"${a%%[![:space:]]*}"}"; a="${a%"${a##*[![:space:]]}"}"
  case "$a" in [Yy]|[Yy][Ee][Ss]) return 0 ;; esac
  return 1
}
up_offer() {
  local rel ans=""
  rm_yes=0
  [ "${#rm_offer[@]}" -gt 0 ] || return 0
  for rel in "${rm_offer[@]}"; do echo "  $rel"; done
  ! printf '%s\n' "${rm_offer[@]}" | grep -qxF "$CI_REL" || echo "ci.yml holds the CI checks."
  printf 'Remove these %s Rust-only files? They are unchanged from the template and this is not a Rust project (Stack: %s). Copies go to the backup. [y/N]: ' "${#rm_offer[@]}" "$(printf '%s' "$stack" | clean)"
  read -r ans || true
  [ -t 0 ] || echo
  if is_yes "$ans"; then rm_yes=1; return 0; fi
  for rel in "${rm_offer[@]}"; do keep_rust "$rel" "you answered no" ""; done
}
rm_in_place() {
  local rel="$1" top="$TARGET" base; base="$(basename "$rel")"
  [ "$(dirname "$rel")" = . ] || top="$top/$(dirname "$rel")"
  (
    cd -P "$top" 2>/dev/null && [ "$(pwd -P; echo x)" = "$top"$'\nx' ] || exit 3
    [ -f "$base" ] && [ ! -L "$base" ] && cmp -s "$base" "$backup/$rel" || exit 3
    rm -f -- "$base"
  )
}
up_remove() {
  local rel why rc
  [ "$rm_yes" = 1 ] || return 0
  for rel in "${rm_offer[@]}"; do
    why="$(rust_keep_reason "$rel")" || continue
    if [ -n "$why" ]; then keep_rust "$rel" "$why"; continue; fi
    rc=0; rm_in_place "$rel" || rc=$?
    case "$rc" in
      0) rm_done+=("$rel") ;;
      3) keep_rust "$rel" "no matching backup copy" ;;
      *) echo "Could not remove $rel." >&2; exit 1 ;;
    esac
  done
}
NO_BASE_WHY="no base was recorded, so your edits cannot be told apart"
# --- Upgrade: replace stale harness files, never touch the owner's own ---
# Replace set: the template files under .claude/ and .github/scripts/, ci.yml and check.yml. Everything else is copied only if missing.
is_prebase() { grep -qxF -- "$1" "$(dirname "$SRC")/prebase-files.txt" 2>/dev/null; }
in_replace_set() { case "$1" in .claude/harness-base/*) return 1 ;; .claude/*|.github/scripts/*|"$CI_REL"|"$CHECK_REL") return 0 ;; esac; return 1; }
up_plan() {
  local f rel dest bh bad rust=0
  ! stack_rust || rust=1
  while IFS= read -r -d '' f; do
    rel="${f#"$SRC"/}"; dest="$TARGET/$rel"
    if [ "$rust" = 0 ] && is_rust_only "$rel"; then up_rust_only "$rel"; continue; fi
    if [ "$rel" = CLAUDE.md ]; then continue; fi
    if parent_is_link "$rel"; then echo "  skipped $rel (a parent folder is a symbolic link)"; unchanged=$((unchanged+1)); continue; fi
    if [ -L "$dest" ]; then echo "  skipped $rel (is a symbolic link)"; unchanged=$((unchanged+1)); continue; fi
    if bad="$(parent_is_file "$rel")"; then echo "${bad#"$TARGET"/} is a file, not a folder, so $rel cannot be written there. Nothing was changed." >&2; exit 1; fi
    refuse_blocked "$dest"
    [ "$base_present" = 0 ] || refuse_emptied "$rel" "Delete it, then run the installer again without --upgrade to get the template's copy."
    if [ ! -e "$dest" ]; then
      # In the manifest but gone: the owner removed it on purpose. Not in the manifest: new to the template.
      if in_replace_set "$rel" && { [ -n "$(mf_hash "$rel")" ] || { [ "$base_present" = 0 ] && is_prebase "$rel"; }; }; then left_out+=("$rel"); else add+=("$rel"); fi
    elif in_replace_set "$rel" && [ -f "$dest" ] && ! cmp -s "$f" "$dest"; then
      if [ "$base_present" = 0 ]; then rep+=("$rel")   # no base: edits cannot be told from old template text
      else
        bh="$(mf_hash "$rel")"
        # The template side equals the base: it has not moved, so whatever is there is the owner's and there is nothing to bring.
        # Equal to the base on the owner side: they never edited it and the template moved on. Anything else is theirs.
        if [ -n "$bh" ] && [ "$(hash_of "$f")" = "$bh" ]; then unchanged=$((unchanged+1))
        elif [ -n "$bh" ] && [ "$(hash_of "$dest")" = "$bh" ]; then rep+=("$rel")
        else keep_ed+=("$rel"); fi
      fi
    else unchanged=$((unchanged+1)); fi
  done < <(find "$SRC" -type f -print0)
}
# In a git repo, refuses while a file the upgrade would replace or merge has uncommitted changes (CLAUDE.md only when it will
# change), or the recorded base is not committed as it is. Untracked files do not block: they are backed up. If git itself cannot answer, it refuses.
up_dirty() {
  local out
  if ! in_work_tree; then
    ! git_refused || { echo "Could not read the git status of this project (it has a .git at $(shown_path "$REFUSED_GIT") but git cannot use it). Fix that or move .git away, then run --upgrade again. Nothing was changed." >&2; exit 1; }
    return 0
  fi
  # The commit step leaves staged changes alone and does not commit then, so refuse now, before any file is written.
  if [ "$commit_mode" != no ] && ! g diff --cached --quiet 2>/dev/null; then
    echo "Did not upgrade: you have staged changes, and the installer leaves them alone. Commit or unstage them first (or use --no-commit). Nothing was changed." >&2; exit 1
  fi
  # Only a committed base is trusted: one that is modified, staged or not in git at all could have been planted (unless git ignores it).
  if [ "$base_present" = 1 ]; then
    litarr "$base_rel"
    all="$(g status --porcelain -- "${LIT[@]}" 2>&1)" || { echo "Could not read the git status. Nothing was changed. Git said: $(printf '%s' "$all" | clean)" >&2; exit 1; }
    if [ -n "$all" ] || ! g ls-files --error-unmatch -- "${LIT[@]}" >/dev/null 2>&1; then
      # An untracked base that git ignores is trusted: an ignored file cannot arrive by a pull or a pull request.
      if [ -z "$all" ] && [ -z "$(g ls-files -- "${LIT[@]}" 2>/dev/null)" ] && g check-ignore -q -- "$base_rel/CLAUDE.md" 2>/dev/null && g check-ignore -q -- "$base_rel/manifest.sha256" 2>/dev/null; then :
      else
        echo "Did not upgrade: the recorded base in $base_rel/ is not committed, or differs from the last commit, so it cannot be trusted. Commit it (or restore it with git checkout) and run --upgrade again. Nothing was changed." >&2; exit 1
      fi
    fi
  fi
  local -a paths=("${rep[@]+"${rep[@]}"}")
  [ "$claude_new" = 0 ] || paths+=(CLAUDE.md)
  [ "${#paths[@]}" -gt 0 ] || return 0  # no paths would mean the whole tree
  tracked_changes "${paths[@]}" || { echo "Could not read the git status. Nothing was changed. Git said: $(printf '%s' "$TC_OUT" | clean)" >&2; exit 1; }
  out="$TC_OUT"
  [ -z "$out" ] || { echo "These files have uncommitted changes and the upgrade would change them. Commit or stash them first, then run --upgrade again. Nothing was changed:" >&2; printf '%s\n' "$out" | clean >&2; exit 1; }
}
# Three-way merge of CLAUDE.md, line by line, never removing or editing an owner line, except one unchanged copy of a base line
# that the new template rewords (see merge_awk_pair). A template line is added only when
# it is in the new template but not in the base (the template as of the last install) for that "## " section (outside code
# fences, not Project), and not already in the owner's section (trailing space and CR ignored). So lines the owner
# reworded or deleted stay as they are. An added line goes at the end of the owner's section, before trailing blanks. An
# indented line follows its parent: added with it when the parent is new, else right after the owner's copy of the parent
# (and its indented lines), else at the section end. A section the owner lacks (renamed or removed) is appended whole and noted.
# Writes the result to $merged, each added line to $addedf and each note to $notef (all empty when nothing changes).
# The three inputs are told apart by file name, never by line number (an empty file has no first line).
# The awk program comes in two parts so each shell function stays short: the reading pass, then the END block.
merge_awk_read() {
  cat <<'AWK'
function trim(s) { sub(/[ \t\r]+$/, "", s); return s }
BEGIN { cr = ENVIRON["CR"]; addf = ENVIRON["ADDF"]; notef = ENVIRON["NOTEF"]; eol = (cr == 1 ? "\r" : ""); repf = ENVIRON["REPF"]; bf_name = ENVIRON["BASEF"]; tf_name = ENVIRON["TMPLF"] }
FILENAME == bf_name {
  l = trim($0)
  if (l ~ /^```/) bf = !bf
  if (!bf && l ~ /^## /) { bcur = l; bh[l] = 1 }
  if (bcur != "") bset[bcur, l] = 1
  if (bcur != "" && l != "" && l != bcur) { bn[bcur]++; bl[bcur, bn[bcur]] = l }
  next
}
FILENAME == tf_name {
  l = trim($0)
  if (l ~ /^```/) tf = !tf
  if (!tf && l ~ /^## /) { cur = (l == "## Project" ? 0 : ++nt); if (cur) th[cur] = l }
  if (cur) { tc[cur]++; tl[cur, tc[cur]] = l; if (l != "" && !(l in anyT)) { anyT[l] = 1; tsec[l] = th[cur] } }
  next
}
{ raw[++n] = $0; l = trim($0) }
{ fl = fence }
l ~ /^```/ { fence = !fence; fl = 1 }
!fence && l ~ /^## / { sec++; if (!(l in first)) first[l] = sec; sechead[sec] = l }
{ so[n] = sec; ind[n] = (raw[n] ~ /^[ \t]+[^ \t\r]/)
  if (sec > 0) { if (l != "") last[sec] = n
    # Lines inside a code fence (and the fence lines) are quoted text, not rules: never recorded for adds or reword pairing.
    if (!fl) { pres[sec, l] = 1; if (!((sec, l) in pidx)) pidx[sec, l] = n; if (!((sec, l) in exidx)) exidx[sec, l] = n }
    if (l != "") ol[sec, ++oc[sec]] = l } }
AWK
}
merge_awk_end() {
  cat <<'AWK'
END {
  for (k = 1; k <= nt; k++) {
    h = th[k]
    if (h in first) {
      if (h in done) continue
      done[h] = 1; s = first[h]
      pair_section(k, h, s)
      for (j = 2; j <= tc[k]; j++) {
        t = tl[k, j]
        if (t == "" || ((s, t) in pres) || ((h, t) in bset) || ((s, t) in queued)) continue
        queued[s, t] = 1; print t > addf
        p = ""; pq = 0
        if (t ~ /^[ \t]/) for (q = j - 1; q >= 2; q--) if (tl[k, q] != "" && tl[k, q] !~ /^[ \t]/) { p = tl[k, q]; pq = isnew[k, q]; break }
        if (p != "" && !pq && ((s, p) in pidx)) {
          e = pidx[s, p]; while (e + 1 <= n && so[e + 1] == s && ind[e + 1]) e++
          ni[e]++; il[e, ni[e]] = t
        } else { isnew[k, j] = 1; na[s]++; ad[s, na[s]] = t }
      }
    } else if (!(h in miss)) { miss[h] = 1; mk[++nm] = k }
  }
  for (i = 1; i <= n; i++) {
    print ((i in repl) ? repl[i] eol : raw[i])
    for (j = 1; j <= ni[i]; j++) print il[i, j] eol
    s = so[i]
    if (s > 0 && i == last[s]) for (j = 1; j <= na[s]; j++) print ad[s, j] eol
  }
  if (n > 0 && nm > 0 && trim(raw[n]) != "") print eol
  for (m = 1; m <= nm; m++) {
    k = mk[m]; e = tc[k]
    while (e > 1 && tl[k, e] == "") e--
    if (m > 1) print eol
    if (th[k] in bh) print th[k] " was in the template at your last install or upgrade but is not in your CLAUDE.md (renamed or removed?). The template section was appended whole." > notef
    for (j = 1; j <= e; j++) { print tl[k, j] eol; if (tl[k, j] != "") print tl[k, j] > addf }
  }
  close(addf); close(notef); close(repf)
}
AWK
}
# The reword pairing. For a "## " section, the base lines and the new template lines are lined up (longest common run of equal
# lines). Between two matched lines, the base lines the new template dropped and the new lines the owner lacks are paired
# one to one, but only when there are the same number of each (else there is no safe pairing). A paired base line that the
# owner still has byte for byte (apart from CR) is replaced in place by its new line. Any other dropped line stays and a
# note says so (naming the section when the owner moved it); one the template moved to another section is noted as moved.
merge_awk_pair() {
  cat <<'AWK'
function similar(a, b,   pa, pb) {
  sub(/^[ \t]*(- |[0-9]+\. )?/, "", a); sub(/^[ \t]*(- |[0-9]+\. )?/, "", b)
  if (a == "" || b == "") return 0
  return (substr(a, 1, 10) == substr(b, 1, 10) || substr(a, length(a) - 9) == substr(b, length(b) - 9))
}
function drop_note(s, old,   q, c) {
  if ((s, old) in exidx) return 1
  for (q = 1; q <= oc[s]; q++) { c = ol[s, q]; if (!(c in BS) && !(c in TS) && similar(c, old)) return 1 }
  return 0
}
# The heading of another section where the owner has the (trimmed) line $2, or "".
function elsewhere(s, old,   q) {
  for (q = 1; q <= sec; q++) if (q != s && ((q, old) in pres)) return sechead[q]
  return ""
}
function gap_flush(s,   q, nd, na2, ex, X, Y, eh) {
  nd = 0; na2 = 0
  for (q = 1; q <= ngb; q++) { X = GB[q]; if (X in TS) continue; if (X in anyT) { if ((s, X) in exidx) print "the template moved: " X " to " tsec[X] " (you still have it here)" > notef } else D[++nd] = X }
  for (q = 1; q <= ngt; q++) { Y = GT[q]; if ((Y in BS) || ((s, Y) in pres)) continue; A[++na2] = Y }
  for (q = 1; q <= nd; q++) {
    X = D[q]; ex = ((s, X) in exidx) ? exidx[s, X] : 0
    if (nd == na2 && ex && !(ex in repl)) {
      repl[ex] = A[q]; pres[s, A[q]] = 1; pidx[s, A[q]] = ex; print ex > repf
      print "reworded in the template, replaced your unchanged line: " X " -> " A[q] > notef
    } else if ((eh = elsewhere(s, X)) != "" && !((s, X) in exidx)) {
      print "the template no longer has: " X " (you still have it in " eh ")" > notef
    } else if (drop_note(s, X)) print "the template no longer has: " X " (you still have it)" > notef
  }
  ngb = 0; ngt = 0
}
function pair_section(k, h, s,   nbl, ntl, i, j) {
  delete B; delete T; delete L; delete BS; delete TS
  nbl = 0; for (i = 1; i <= bn[h]; i++) { B[++nbl] = bl[h, i]; BS[bl[h, i]] = 1 }
  ntl = 0; for (j = 2; j <= tc[k]; j++) if (tl[k, j] != "") { T[++ntl] = tl[k, j]; TS[tl[k, j]] = 1 }
  if (nbl == 0 || ntl == 0) return
  for (i = 1; i <= nbl + 1; i++) L[i, ntl + 1] = 0
  for (j = 1; j <= ntl + 1; j++) L[nbl + 1, j] = 0
  for (i = nbl; i >= 1; i--) for (j = ntl; j >= 1; j--)
    L[i, j] = (B[i] == T[j]) ? L[i + 1, j + 1] + 1 : (L[i + 1, j] > L[i, j + 1] ? L[i + 1, j] : L[i, j + 1])
  i = 1; j = 1; ngb = 0; ngt = 0
  while (i <= nbl || j <= ntl) {
    if (i <= nbl && j <= ntl && B[i] == T[j]) { gap_flush(s); i++; j++ }
    else if (j > ntl || (i <= nbl && L[i + 1, j] >= L[i, j + 1])) GB[++ngb] = B[i++]
    else GT[++ngt] = T[j++]
  }
  gap_flush(s)
}
AWK
}
# True when every line of file $1 is in file $2 in the same order (a subsequence). The check that a merge lost nothing.
# File $3 (optional) lists the line numbers of $1 that the merge replaced on purpose; those are not expected.
owner_kept() {
  [ -r "$1" ] || return 1
  # Paths go in through ENVIRON (awk -v would process backslashes). A file awk cannot read fails the check, never passes it.
  OF="$1" SF="${3:-}" awk '
    BEGIN { of = ENVIRON["OF"]; sf = ENVIRON["SF"]
      if (sf != "") { while ((rc = (getline s < sf)) > 0) skip[s + 0] = 1; if (rc < 0) bad = 1; close(sf) }
      while (!bad && (rc = (getline l < of)) > 0) { r++; if (!(r in skip)) o[++n] = l }
      if (rc < 0) bad = 1; close(of) }
    i < n && $0 == o[i + 1] { i++ }
    END { if (bad) exit 1; exit !(i == n) }' "$2"
}
merge_refuse() { echo "The merged CLAUDE.md would have lost some of your lines, so CLAUDE.md was not changed. Nothing else was changed either." >&2; exit 1; }
up_merge() {
  local cr=0 prog h2
  grep -q "$(printf '\r')" "$TARGET/CLAUDE.md" && cr=1
  claude_hash="$(hash_of "$TARGET/CLAUDE.md")"
  prog="$(merge_awk_read; merge_awk_pair; merge_awk_end)"
  CR="$cr" ADDF="$addedf" NOTEF="$notef" BASEF="$base_rel_abs/CLAUDE.md" TMPLF="$SRC/CLAUDE.md" REPF="$repf" \
    awk "$prog" "$base_rel_abs/CLAUDE.md" "$SRC/CLAUDE.md" "$TARGET/CLAUDE.md" > "$merged"
  h2="$(hash_of "$TARGET/CLAUDE.md")"
  [ "$h2" = "$claude_hash" ] || { echo "CLAUDE.md changed while the upgrade was reading it, so nothing was changed. Run --upgrade again." >&2; exit 1; }
  owner_kept "$TARGET/CLAUDE.md" "$merged" "$repf" || merge_refuse
  cmp -s "$merged" "$TARGET/CLAUDE.md" || claude_new=1
}
taken() { [ -e "$TARGET/$1" ] || [ -L "$TARGET/$1" ]; }
save_new() {
  ! taken "$2" || return 1
  if parent_is_link "$2" || ! ( set -C; cat "$1" > "$TARGET/$2" ) 2>/dev/null; then return 2; fi
  echo "$3"
  git_exclude "$(harness_pattern "$2")" || true
}
# Without a base the owner's CLAUDE.md cannot be compared with anything, so it is not changed. The template is saved beside it.
up_no_base_claude() {
  echo "CLAUDE.md has no recorded base, so it was not changed. Compare it with CLAUDE.harness.md by hand (diff CLAUDE.md CLAUDE.harness.md)."
  save_new "$SRC/CLAUDE.md" CLAUDE.harness.md "  wrote CLAUDE.harness.md (the new template). Delete it when you have merged what you want. It is not committed." ||
    case $? in
      1) echo "  CLAUDE.harness.md already exists, so it was left as it is." ;;
      *) echo "  CLAUDE.harness.md could not be written." ;;
    esac
  echo "The base is now recorded from the new template. Template lines you do not merge by hand from CLAUDE.harness.md will count as removed by you on the next upgrade."
}
# The entries of the "deny" list in a settings file, without control characters. With jq when it can read the file as JSON,
# else at grep level (not a JSON parser: it reads from "deny" to the next "]" and takes the quoted strings).
deny_entries() {
  local out
  if command -v jq >/dev/null 2>&1 && out="$(jq -r '(.permissions.deny // [])[] | strings | gsub("[\r\n]"; " ")' "$1" 2>/dev/null)"; then
    [ -z "$out" ] || printf '%s\n' "$out"
  else
    awk '
      { line = $0 }
      !inb && /"deny"[ \t]*:/ { inb = 1; sub(/.*"deny"[ \t]*:/, "", line) }
      inb {
        end = index(line, "]"); body = (end ? substr(line, 1, end - 1) : line)
        while (match(body, /"([^"\\]|\\.)*"/)) { print substr(body, RSTART + 1, RLENGTH - 2); body = substr(body, RSTART + RLENGTH) }
        if (end) inb = 0
      }' "$1"
  fi | clean
}
# Run before anything is written: the owner's deny rules that the new template does not have, when settings.json is replaced or kept.
up_deny() {
  local rel=.claude/settings.json q hit=0
  deny_extra=""
  for q in "${rep[@]+"${rep[@]}"}"; do [ "$q" != "$rel" ] || hit=1; done
  for q in "${keep_ed[@]+"${keep_ed[@]}"}"; do [ "$q" != "$rel" ] || hit=1; done
  [ "$hit" = 1 ] || return 0
  deny_extra="$(deny_entries "$TARGET/$rel" | grep -vxF -f <(deny_entries "$SRC/$rel") || true)"
}
# Copies each file that will change to .harness-backup/<timestamp>/<path> before anything is replaced, and the incoming
# template version of each file the owner edited (kept) to <backup>/incoming/<path>. Nothing is followed through a link: each
# source is looked at again just before its copy, and cp -P copies a link as a link.
plain_file() { [ -f "$TARGET/$1" ] && [ ! -L "$TARGET/$1" ] && ! parent_is_link "$1"; }
backup_copy() {
  local rel="$1" src="$TARGET/$1"
  if ! plain_file "$rel"; then echo "$rel changed while the upgrade ran (it is no longer a plain file). Nothing was changed." >&2; exit 1; fi
  mkdir -p "$backup/$(dirname "$rel")"; cp -P -p "$src" "$backup/$rel"
  if [ -L "$backup/$rel" ] || [ ! -f "$backup/$rel" ]; then echo "$rel changed while the upgrade ran (it is no longer a plain file). Nothing was changed." >&2; exit 1; fi
}
keeps_left_out() { [ "$base_present" = 0 ] && [ -n "$hasher" ] && [ "${#left_out[@]}" -gt 0 ]; }
needs_backup() { [ "${#upg[@]}" -gt 0 ] || [ "${#keep_ed[@]}" -gt 0 ] || keeps_left_out || [ "$rm_yes" = 1 ]; }
up_check_writes() {
  local rel
  for rel in "${rep[@]+"${rep[@]}"}"; do can_write "$rel" beside; done
  for rel in "${add[@]+"${add[@]}"}"; do can_write "$rel"; done
  [ "$claude_new" = 0 ] || can_write CLAUDE.md beside
  if [ "$rm_yes" = 1 ]; then for rel in "${rm_offer[@]}"; do can_write "$rel" beside; done; fi
  [ "$base_present" = 1 ] || [ -e "$TARGET/CLAUDE.harness.md" ] || can_write CLAUDE.harness.md
  ! needs_backup || can_create ".harness-backup/write-check.$$"
  check_record "$(base_scope)" "${rep[@]+"${rep[@]}"}" "${add[@]+"${add[@]}"}"
}
refuse_linked_backup() {
  [ ! -L "$TARGET/.harness-backup" ] || { echo ".harness-backup is a symbolic link. Remove it and run --upgrade again. Nothing was changed." >&2; exit 1; }
}
up_backup() {
  local ts n=0 rel; backup=""
  needs_backup || return 0
  refuse_linked_backup
  mkdir -p "$TARGET/.harness-backup"; ts="$(date +%Y%m%d-%H%M%S)"; backup="$TARGET/.harness-backup/$ts"
  until mkdir "$backup" 2>/dev/null; do
    n=$((n+1)); backup="$TARGET/.harness-backup/$ts-$n"
    [ "$n" -lt 1000 ] || { echo "Could not make a backup folder. Nothing was changed." >&2; exit 1; }
  done
  # The folder may have been swapped for a link between the checks: look again now that the timestamped folder exists.
  if [ -L "$TARGET/.harness-backup" ] || [ -L "$backup" ]; then echo ".harness-backup became a symbolic link. Nothing was changed." >&2; exit 1; fi
  for rel in "${upg[@]+"${upg[@]}"}"; do backup_copy "$rel"; done
  if [ "$rm_yes" = 1 ]; then for rel in "${rm_offer[@]}"; do ! plain_file "$rel" || backup_copy "$rel"; done; fi
  for rel in "${keep_ed[@]+"${keep_ed[@]}"}"; do mkdir -p "$backup/incoming/$(dirname "$rel")"; cp "$SRC/$rel" "$backup/incoming/$rel"; done
  if keeps_left_out; then for rel in "${left_out[@]}"; do mkdir -p "$backup/incoming/$(dirname "$rel")"; cp "$SRC/$rel" "$backup/incoming/$rel"; done; fi
  backup_shown="$(shown_path "$backup")"
  echo "Backup of the old versions: $backup_shown"
  up_exclude
}
# In a git repo, adds the pattern $1 to .git/info/exclude (not the owner's .gitignore) unless it is there. Never writes through a link. Returns 0 when git ignores the pattern after this, 1 when it could not be done (not a repo, a link, no write access).
git_exclude() {
  local ex
  ex="$(exclude_file)" || return 1
  if [ -L "$ex" ]; then echo "  $(shown_path "$ex") is a symbolic link, so $(shown_path "$1") was not added to it."; return 1; fi
  ! excluded "$1" "$ex" || return 0
  mkdir -p "$(dirname "$ex")" 2>/dev/null || return 1
  { [ ! -s "$ex" ] || [ -z "$(tail -c1 "$ex")" ] || printf '\n'; printf '%s\n' "$1"; } >> "$ex" 2>/dev/null || return 1
  echo "Added $(shown_path "$1") to $(shown_path "$ex") so git ignores it."
}
exclude_file() {
  local ex
  in_work_tree || return 1
  ex="$(g rev-parse --git-path info/exclude 2>/dev/null)" || return 1
  case "$ex" in /*) ;; *) ex="$TARGET/$ex" ;; esac
  printf '%s' "$ex"
}
excluded() { grep -qxF -- "$1" "$2" 2>/dev/null; }
harness_pattern() { printf '/%s%s' "$(g rev-parse --show-prefix 2>/dev/null)" "${1:-CLAUDE.harness.md}"; }
# The backups are kept out of git: an entry in info/exclude and a .gitignore inside (created exclusively, never through a link).
up_exclude() {
  git_exclude '.harness-backup/' || return 0
  if [ ! -e "$TARGET/.harness-backup/.gitignore" ] && [ ! -L "$TARGET/.harness-backup/.gitignore" ]; then ( set -C; printf '*\n' > "$TARGET/.harness-backup/.gitignore" ) 2>/dev/null || true; fi
  backup_ignored=1
}
# Files that run or grant things also say how much differs (diff lines), so a small change can be told from a rewrite.
kept_note() {
  local cnt=""
  case "$1" in .claude/hooks/*|.claude/settings.json|.claude/agents/*) cnt=" ($(diff "$TARGET/$1" "$SRC/$1" 2>/dev/null | grep -c '^[<>]' || true) lines differ)" ;; esac
  printf '%s\n' "$1 (differs from the recorded base)$cnt, new version in $backup_shown/incoming/$1"
}
left_why() {
  if [ "$base_present" = 1 ]; then echo "you removed it"
  else echo "missing, and with no recorded base the installer cannot tell a removal from a file new to the template"; fi
}
up_apply() {
  local rel
  for rel in "${rep[@]+"${rep[@]}"}"; do
    if put_file "$SRC/$rel" "$rel"; then echo "  replaced $rel"; written+=("$rel"); rep_done+=("$rel"); fi
  done
  for rel in "${add[@]+"${add[@]}"}"; do
    if put_file "$SRC/$rel" "$rel"; then echo "  added $rel"; written+=("$rel"); add_done+=("$rel"); fi
  done
  for rel in "${keep_ed[@]+"${keep_ed[@]}"}"; do echo "  kept $(kept_note "$rel")"; done
  for rel in "${left_out[@]+"${left_out[@]}"}"; do
    if [ "$base_present" = 1 ]; then echo "  left out $rel ($(left_why))"
    else echo "  not added $rel ($(left_why)). The template's copy is in $backup_shown/incoming/$rel if you want it."; fi
  done
  [ "$claude_new" = 0 ] || up_claude_write
  up_notes
}
# Through a temp file and mv -f (mode kept), so a link swapped in for CLAUDE.md is replaced, not written through.
up_claude_write() {
  if [ -L "$TARGET/CLAUDE.md" ]; then echo "CLAUDE.md became a symbolic link, so it was not changed." >&2; exit 1; fi
  stage_tmp "$merged" "$TARGET/CLAUDE.md" "$TARGET/CLAUDE.md" 777
  # The merge was computed from the file as it was then. If it changed since, the merge is stale: refuse, keep the owner's file.
  [ "$(hash_of "$TARGET/CLAUDE.md")" = "$claude_hash" ] || { echo "CLAUDE.md changed while the upgrade ran, so it was not changed. Run --upgrade again." >&2; exit 1; }
  owner_kept "$TARGET/CLAUDE.md" "$merged" "$repf" || merge_refuse
  mv -f "$cur_tmp" "$TARGET/CLAUDE.md" || { echo "Could not write CLAUDE.md." >&2; exit 1; }
  cur_tmp=""; written+=("CLAUDE.md")
  print_added "added to"
}
print_added() {
  local line
  while IFS= read -r line; do
    line="$(printf '%s' "$line" | clean)"
    [ "${#line}" -le 100 ] || line="${line:0:100}..."
    echo "  $1 CLAUDE.md: $line"
  done < "$addedf"
}
# The merge's notes (renamed sections, reworded, moved or dropped template lines), whether or not CLAUDE.md changed.
up_notes() {
  while IFS= read -r line; do echo "  note: $(printf '%s' "$line" | clean)"; done < "$notef"
}
up_deny_warning() {
  local line
  [ -n "$deny_extra" ] || return 0
  echo "Warning: .claude/settings.json has deny rules that the new template does not have (a replaced file loses them, a kept file keeps them):"
  printf '%s\n' "$deny_extra" | while IFS= read -r line; do echo "    $line"; done
  if printf '%s\n' "$deny_extra" | grep -qxF 'Edit(/docs/plan/APPROVED)'; then
    if [ "${#keep_ed[@]}" -gt 0 ] && printf '%s\n' "${keep_ed[@]}" | grep -qxF .claude/settings.json; then echo "  Your kept settings.json still denies Edit(/docs/plan/APPROVED). Move it to permissions.ask, as in $backup_shown/incoming/.claude/settings.json."
    else echo "  Edit(/docs/plan/APPROVED) moved from deny to ask on purpose, so do not add it back to deny."; fi
  fi
}
up_report() {
  local rel n=0 f sum
  [ "$claude_new" = 0 ] || echo "CLAUDE.md: your own lines are kept. New template lines were added, and an unchanged line the template reworded was replaced in place."
  sum="Upgrade: ${#rep_done[@]} replaced, ${#add_done[@]} added"
  [ "${#keep_ed[@]}" -eq 0 ] || sum="$sum, ${#keep_ed[@]} kept (differ from the recorded base)"
  if [ "${#left_out[@]}" -gt 0 ]; then
    if [ "$base_present" = 1 ]; then sum="$sum, ${#left_out[@]} left out (you removed them)"; else sum="$sum, ${#left_out[@]} not added (missing)"; fi
  fi
  [ "${#rm_done[@]}" -eq 0 ] || sum="$sum, ${#rm_done[@]} removed (Rust only, unchanged)"
  echo "$sum, $unchanged unchanged."
  if [ "${#rm_done[@]}" -gt 0 ]; then
    echo "Rust-only files removed, because they were unchanged from the template and you answered yes:"
    for rel in "${rm_done[@]}"; do echo "  removed $rel (copy in $backup_shown/$rel)"; done
  fi
  if [ "${#rep_done[@]}" -gt 0 ]; then
    if [ "$base_present" = 1 ]; then echo "Files replaced because you had not changed them since the last install or upgrade. The old copies are in $backup_shown:"
    else echo "Files replaced because they differed from the new template ($NO_BASE_WHY). If you edited any of these on purpose, your copy is in $backup_shown:"; fi
    for rel in "${rep_done[@]}"; do echo "  $rel"; done
  fi
  up_deny_warning
  [ -z "$deny_extra" ] || echo "  Your copy is in $backup_shown/.claude/settings.json if it was replaced. If it was kept, the new version is in $backup_shown/incoming/.claude/settings.json. Check the rules still say what you want."
  if [ "${#keep_ed[@]}" -gt 0 ]; then echo "Kept because they differ from the recorded base (your edits, or no record of them). Compare each with the new version in $backup_shown/incoming/ when you want the template's changes."; fi
  if [ "$backup_ignored" = 1 ]; then echo "The backup folder is ignored by git and never committed. Delete it when you no longer need it."
  elif [ -n "$backup" ]; then echo "The backup folder is not committed. Delete it when you no longer need it, or add .harness-backup/ to your .gitignore."; fi
  if [ -d "$TARGET/.claude" ]; then
    while IFS= read -r -d '' f; do case "${f#"$TARGET"/}" in .claude/harness-base/*) continue ;; esac; [ -e "$SRC/${f#"$TARGET"/}" ] || n=$((n+1)); done < <(find "$TARGET/.claude" ! -type d -print0)
    [ "$n" -eq 0 ] || echo "Note: $n files in .claude/ are not part of the template. They were left alone."
  fi
}
would_change() { changes=1; committable=1; echo "  would $*"; }
would_put() { same_plain "$1" "$2" || put_blocked "$2" || would_change "write $2"; }
up_dry_list() {
  local rel
  for rel in "${rep[@]+"${rep[@]}"}"; do would_change "replace $rel"; done
  [ "$base_present" = 1 ] || [ "${#rep[@]}" -eq 0 ] || echo "  The files listed as \"would replace\" differ from the new template ($NO_BASE_WHY). Any edits of your own in them, hooks and settings.json included, would be replaced. The old copies would be backed up first."
  for rel in "${add[@]+"${add[@]}"}"; do would_change "add $rel"; done
  for rel in "${keep_ed[@]+"${keep_ed[@]}"}"; do echo "  would keep $(kept_note "$rel")"; done
  for rel in "${left_out[@]+"${left_out[@]}"}"; do
    if [ "$base_present" = 1 ]; then echo "  would leave out $rel ($(left_why))"; else echo "  would not add $rel ($(left_why))"; fi
  done
  for rel in "${rm_offer[@]+"${rm_offer[@]}"}"; do would_change "remove $rel (Rust only, unchanged; only if you answer yes when the upgrade asks)"; done
  if [ "$claude_new" = 1 ]; then would_change "change CLAUDE.md (your own lines are kept)"; print_added "would be added to"; fi
  up_notes
  if [ "$base_present" = 0 ]; then
    echo "  CLAUDE.md has no recorded base, so it would not be changed."
    if [ ! -e "$TARGET/CLAUDE.harness.md" ] && [ ! -L "$TARGET/CLAUDE.harness.md" ]; then
      echo "  would add CLAUDE.harness.md (the new template, to compare by hand; not committed)"; changes=1; harness_due=1
    fi
  fi
  [ -n "$hasher" ] || return 0
  dry_manifest
  would_put "$SRC/CLAUDE.md" "$base_rel/CLAUDE.md"
}
dry_manifest() {
  local no=0 yes=0 when=""
  local -a args=("${rep[@]+"${rep[@]}"}" "${add[@]+"${add[@]}"}")
  ! manifest_due "${args[@]+"${args[@]}"}" || no=1
  assume_gone=("${rm_offer[@]+"${rm_offer[@]}"}")
  ! manifest_due "${args[@]+"${args[@]}"}" || yes=1
  assume_gone=()
  [ "$no$yes" != 00 ] || return 0
  [ "$yes" = 1 ] || when=" (only if you answer no to the removal)"
  would_change "write $base_rel/manifest.sha256$when"
}
would_exclude() {
  local ex
  ex="$(exclude_file)" || return 0
  [ ! -L "$ex" ] && ! excluded "$1" "$ex" || return 0
  echo "Git: the upgrade would also add $(shown_path "$1") to .git/info/exclude so git ignores it$2."
}
dry_commit() {
  in_work_tree || return 0
  case "$commit_mode" in
    yes) echo "Git: with --commit the upgrade commits the files it changes, without asking." ;;
    no) echo "Git: with --no-commit the upgrade commits nothing." ;;
    *) echo "Git: after changing files the upgrade asks whether to commit them (Enter means yes; with no input it does not commit)." ;;
  esac
}
dry_side() {
  local old_if="" excl_if=""
  if needs_backup; then
    [ "${#upg[@]}" -gt 0 ] || old_if=" (only if you answer yes to the removal)"
    ( rm_yes=0; needs_backup ) || excl_if=" (only if you answer yes to the removal)"
    if [ "${#upg[@]}" -gt 0 ] || [ "$rm_yes" = 1 ]; then echo "Old versions would first be copied to $backup$old_if."; fi
    if [ "${#keep_ed[@]}" -gt 0 ] || keeps_left_out; then echo "The template's new versions of the files it would keep or not add would be saved in $backup/incoming/."; fi
    if [ -e "$TARGET/.harness-backup" ] && [ ! -d "$TARGET/.harness-backup" ]; then echo "Warning: .harness-backup is a file, not a folder, so the upgrade would refuse$excl_if. Move it away first."; fi
    would_exclude '.harness-backup/' "$excl_if"
  fi
  [ "$harness_due" = 0 ] || would_exclude "$(harness_pattern)" ""
  [ "$committable" = 0 ] || dry_commit
}
up_dry() {
  local p changes=0 committable=0 harness_due=0
  echo "Dry run of --upgrade. Nothing will be changed."
  [ "${#rm_offer[@]}" -eq 0 ] || rm_yes=1
  up_check_writes
  ! needs_backup || refuse_linked_backup
  backup="$(shown_path "$TARGET")/.harness-backup/<timestamp>"; backup_shown="$backup"
  up_dry_list
  if wants_copy "$(gate_why)" && ! taken "$SAVED_REL"; then changes=1; fi
  if [ "$changes" = 0 ]; then
    if needs_backup; then echo "No project file would change."; else echo "Nothing would change."; fi
  fi
  dry_side
  up_deny_warning
  for p in "${blocked[@]+"${blocked[@]}"}"; do echo "Warning: Cannot write to $(shown_path "$p") from here. The upgrade refuses if that is still so where you run it."; done
  echo "Dry run: ${#rep[@]} to replace, ${#add[@]} to add, ${#keep_ed[@]} to keep, ${#rm_offer[@]} to remove if you say yes, ${#left_out[@]} left out, $unchanged unchanged. Nothing was changed."
  echo "A dry run cannot know whether every file can really be written (the upgrade tries each one first and changes nothing if one is refused), whether git or a git hook will refuse the commit, or what changes before the upgrade runs."
}
# On any failure while files are being written: remove the temp file in flight and say where the old files are.
up_exit() {
  local rc=$?
  trap - EXIT
  probe_clean
  rm -f "$merged" "$addedf" "$notef" "$repf"
  if [ "$applying" = 1 ] && [ "$rc" -ne 0 ]; then
    [ -z "$cur_tmp" ] || rm -f -- "$cur_tmp"
    echo "Upgrade stopped part way. Your old files are in ${backup_shown:-(no backup was made yet)}. Restore from there." >&2
  fi
}
upgrade_run() {
  check_temp
  merged="$(mktemp)"; addedf="$(mktemp)"; notef="$(mktemp)"; repf="$(mktemp)"; trap up_exit EXIT; trap 'exit 1' INT TERM HUP
  base_present=0
  # An empty base CLAUDE.md counts as no base (see base_ok).
  if base_ok; then
    if [ -n "$hasher" ]; then base_present=1; else echo "No sha256sum or shasum found, so the recorded base is ignored."; fi
  fi
  up_plan; [ "$base_present" = 0 ] || up_merge; up_dirty; up_deny
  upg=("${rep[@]+"${rep[@]}"}"); [ "$claude_new" = 0 ] || upg+=("CLAUDE.md")  # paths the upgrade changed in files git may track
  [ "$dry_run" = 0 ] || { up_dry; gate_report; exit 0; }
  up_offer
  up_check_writes; up_backup; applying=1; up_remove; up_apply; [ "$base_present" = 1 ] || up_no_base_claude; write_base; applying=0
  if [ "${#written[@]}" -gt 0 ] || [ "${#keep_ed[@]}" -gt 0 ] || [ "${#rm_done[@]}" -gt 0 ]; then up_changed=1; up_report
  else echo "Upgrade: 0 replaced, 0 added, $unchanged unchanged."; [ "${#left_out[@]}" -eq 0 ] || { if [ "$base_present" = 1 ]; then echo "  ${#left_out[@]} left out (you removed them):"; else echo "  ${#left_out[@]} not added (missing, and there is no recorded base to say whether you removed them):"; fi; printf '    %s\n' "${left_out[@]}"; }; echo "Already up to date."; fi
}

GATE_REL=.claude/hooks/plan-gate.sh
SETTINGS_REL=.claude/settings.json
SAVED_REL=.claude/settings.harness.json
GATE_RE='\A[ \t]*(ba)?sh[ \t]+"\$(CLAUDE_PROJECT_DIR|\{CLAUDE_PROJECT_DIR\})("/\.claude/hooks/plan-gate\.sh|/\.claude/hooks/plan-gate\.sh")[ \t]*\z'
GATE_JQ='def allowed: .key as $k | .value as $v |
    if ["type", "command", "statusMessage"] | index($k) then true
    elif $k == "onFailure" then $v == "block" or $v == "continue"
    elif $k == "shell" then $v == "bash"
    elif $k == "timeout" then ($v | type) == "number" and $v >= 10
    elif $k == "async" or $k == "asyncRewake" then $v == false
    elif $k == "if" then $v == null
    else false end;
  def runs: type == "object" and .type == "command" and (.command | type == "string" and test($re)) and all(to_entries[]; allowed);
  def names: .matcher as $m | if $m == null or $m == "" or $m == "*" or $m == ".*" then "Edit", "Write"
    elif ($m | type) == "string" and ($m | test("\\A[A-Za-z0-9_ ]+([|][A-Za-z0-9_ ]+)*\\z")) then $m | split("|")[] | gsub("^ +| +$"; "")
    else empty end;
  if length != 1 then "unknown" else (.[0] | objects) // {} |
    (select(.disableAllHooks == true) | "disabled"),
    ([.hooks | objects | .PreToolUse | arrays | .[] | objects | select(any(.hooks | arrays | .[]; runs)) | names]
      | select((index("Edit") and index("Write")) | not) | "noentry")
  end'
gate_file() {
  if [ "$dry_run" = 1 ] && in_list "$1" "${rep[@]+"${rep[@]}"}" "${add[@]+"${add[@]}"}"; then printf '%s' "$SRC/$1"; return 0; fi
  plain_file "$1" || [ "$1" = "$SETTINGS_REL" ] || return 1
  printf '%s' "$TARGET/$1"
}
gate_why() {
  local f out
  command -v jq >/dev/null 2>&1 || { echo unknown; return 0; }
  f="$(gate_file "$SETTINGS_REL")"
  if [ ! -e "$f" ]; then out=noentry
  elif [ ! -f "$f" ] || ! out="$(jq -rs --arg re "$GATE_RE" "$GATE_JQ" < "$f" 2>/dev/null)"; then out=unknown; fi
  [ "$out" = unknown ] || { f="$(gate_file "$GATE_REL")" && [ -s "$f" ]; } || echo nohook
  [ -z "$out" ] || printf '%s\n' "$out" | tr -d '\r'
}
save_settings() {
  local note="  Your file was not changed." rc=0
  if [ "$dry_run" = 0 ]; then
    save_new "$SRC/$SETTINGS_REL" "$SAVED_REL" "$note The template's version is in $SAVED_REL." || rc=$?
  elif taken "$SAVED_REL"; then rc=1
  else
    echo "  would add $SAVED_REL (the template's settings; not committed). Your file would not be changed."
    would_exclude "$(harness_pattern "$SAVED_REL")" ""
  fi
  case "$rc" in
    1) echo "$note $SAVED_REL already exists, so it was left as it is." ;;
    2) echo "$note $SAVED_REL could not be written. Compare with $(shown_path "$SRC/$SETTINGS_REL")." ;;
  esac
}
wants_copy() { case "$1" in *disabled*|*noentry*) return 0 ;; esac; return 1; }
gate_report() {
  local why
  why="$(gate_why)"
  case "$why" in
    '') return 0 ;;
    unknown) echo "PLAN GATE NOT CHECKED: jq is missing, or $SETTINGS_REL is not valid JSON."; return 0 ;;
  esac
  echo "PLAN GATE NOT ACTIVE: nothing stops code edits before a plan is approved."
  case "$why" in *nohook*) echo "  Missing: there is no non-empty file at $GATE_REL." ;; esac
  case "$why" in *disabled*) echo "  Missing: \"disableAllHooks\" is true in $SETTINGS_REL, so no hook runs." ;; esac
  case "$why" in *noentry*) echo "  Missing: $SETTINGS_REL does not run $GATE_REL before edits." ;; esac
  ! wants_copy "$why" || save_settings
  case "$why" in *noentry*) echo "  Copy its \"hooks\", \"permissions\" and \"sandbox\" parts into your file, then delete the copy." ;; esac
}
ask() { local a=""; read -r -p "$1 [$(shown_path "$2")]: " a || true; a="${a:-$2}"; printf '%s' "$a" | clean_answer; }
ask_questions() {
  echo; echo "A few questions to fill in CLAUDE.md (Enter accepts the default)."
  name="$(ask 'Project name' "$(basename "$TARGET")")"
  purpose="$(ask 'One line: what does it do and for whom' 'to be filled in')"
  stack="$(ask 'Stack' "$stack")"
  test_cmd="$(ask 'Test command' "$test_cmd")"
  lint_cmd="$(ask 'Lint command' "$lint_cmd")"
  deploy="$(ask 'Where does it deploy' 'not decided')"
}
# --- Copy without overwriting ---
claude_hash=""; copied=0; kept=0; up_changed=0; backup=""; backup_shown=""; assume_gone=(); claude_new=0; applying=0; backup_ignored=0; deny_extra=""; keep_ed=(); rm_offer=(); rm_yes=0; rm_done=(); left_out=(); rep_done=(); add_done=(); base_present=0
to_copy=(); harness_new=0; emptied=()
plan_copy() {
  local f rel dest
  while IFS= read -r -d '' f; do
    rel="${f#"$SRC"/}"
    if [ "$rust_stack" = 0 ] && is_rust_only "$rel"; then skip_rust "$rel"; continue; fi
    dest="$TARGET/$rel"; refuse_blocked "$dest"
    if [ "$rel" = "CLAUDE.md" ] && { [ -e "$dest" ] || [ -L "$dest" ]; } && [ "$setup_done" = 1 ]; then
      echo "  kept existing CLAUDE.md"; kept=$((kept+1)); continue
    fi
    if [ "$rel" = "CLAUDE.md" ] && { [ -e "$dest" ] || [ -L "$dest" ]; }; then
      harness=1; kept=$((kept+1)); refuse_blocked "$TARGET/CLAUDE.harness.md"
      if [ -e "$TARGET/CLAUDE.harness.md" ] || [ -L "$TARGET/CLAUDE.harness.md" ]; then
        echo "  kept your CLAUDE.md and the existing CLAUDE.harness.md (merge the template by hand)"
      else harness_new=1; fi
      continue
    fi
    if [ "$setup_done" = 0 ]; then refuse_emptied "$rel" "Delete it and run the installer again."; elif is_emptied "$rel"; then emptied+=("$rel"); fi
    if [ -e "$dest" ] || [ -L "$dest" ]; then echo "  kept existing $rel"; kept=$((kept+1)); continue; fi
    # Never write through a symbolic link that stands in for a parent folder.
    if parent_is_link "$rel"; then echo "  skipped $rel (a parent folder is a symbolic link)"; kept=$((kept+1)); continue; fi
    to_copy+=("$rel")
  done < <(find "$SRC" -type f -print0)
}
check_writes() {
  local rel
  trap 'probe_clean; [ -z "$cur_tmp" ] || rm -f -- "$cur_tmp"' EXIT; trap 'exit 1' INT TERM HUP
  check_temp
  for rel in "${to_copy[@]+"${to_copy[@]}"}"; do can_write "$rel"; done
  [ "$harness_new" = 0 ] || can_write CLAUDE.harness.md
  [ "$setup_done$reconf" != 11 ] || can_write CLAUDE.md
  check_record "$(base_scope)" "${to_copy[@]+"${to_copy[@]}"}"
}
apply_copy() {
  local rel
  for rel in "${to_copy[@]+"${to_copy[@]}"}"; do
    if put_file "$SRC/$rel" "$rel" new; then copied=$((copied+1)); written+=("$rel")
    elif [ "$rel" = CLAUDE.md ]; then harness=1; fi
  done
  if [ "$harness_new" = 1 ] && put_file "$SRC/CLAUDE.md" CLAUDE.harness.md new; then echo "  kept your CLAUDE.md, saved template as CLAUDE.harness.md (merge it by hand)"; fi
  trap - EXIT INT TERM HUP
  echo "Copied $copied files, kept $kept existing."
}
if [ "$upgrade" = 1 ]; then upgrade_run; else
if keeping_answers; then :
elif [ "$answers_given" = 1 ]; then
  name="$ans_name"; purpose="$ans_purpose"; stack="$ans_stack"; test_cmd="$ans_test"; lint_cmd="$ans_lint"; deploy="$ans_deploy"
else ask_questions; fi
is_rust_stack "$stack" && rust_stack=1 || rust_stack=0
plan_copy; check_writes; apply_copy

if keeping_answers; then
  echo; echo "Already set up (CLAUDE.md has a Project section). Keeping your answers. Run with --reconfigure to answer the questions again."
  [ "$answers_given" = 0 ] || echo "The answers file was not used. Add --reconfigure to record its answers."
else
  # --- Record answers ---
  block="$(printf '\n## Project\n- Name: %s\n- Purpose: %s\n- Stack: %s\n- Test command: %s\n- Lint command: %s\n- Deploy: %s\n- The commands above override the default Rust commands in "Always".\n' \
    "$name" "$purpose" "$stack" "$test_cmd" "$lint_cmd" "$deploy")"
  if [ "$harness" = 1 ] || [ ! -f "$TARGET/CLAUDE.md" ] || { [ "$setup_done" = 0 ] && [ -L "$TARGET/CLAUDE.md" ]; }; then
    echo "Your CLAUDE.md was kept, so add this to it by hand:"; printf '%s\n' "$block"
  elif [ "$setup_done" = 1 ]; then
    [ ! -L "$TARGET/CLAUDE.md" ] || { echo "CLAUDE.md is a symbolic link. Edit the real file by hand." >&2; exit 1; }
    # Replace the first Project section outside a code fence. Only the lines the installer wrote
    # (the answers and the "commands above" line) are dropped; the user's own lines stay.
    tmp="$(mktemp)"; blockfile="$(mktemp)"; printf '%s\n' "$block" | sed '1{/^$/d;}' > "$blockfile"
    cr=0; grep -q "$(printf '\r')" "$TARGET/CLAUDE.md" && cr=1
    if BF="$blockfile" CR="$cr" awk '
      BEGIN { bf = ENVIRON["BF"]; cr = ENVIRON["CR"] }
      { raw = $0; l = $0; sub(/\r$/, "", l) }
      l ~ /^```/ { fence = !fence }
      !done && !fence && l == "## Project" {
        while ((getline line < bf) > 0) print line (cr == 1 ? "\r" : "")
        done = 1; skip = 1; next
      }
      skip && l ~ /^## / { skip = 0 }
      skip && (l ~ /^- (Name|Purpose|Stack|Test command|Lint command|Deploy): / || l ~ /^- The commands above override/) { next }
      { print raw }
    ' "$TARGET/CLAUDE.md" > "$tmp"; then
      cat "$tmp" > "$TARGET/CLAUDE.md"; rm -f "$tmp" "$blockfile"
      echo "Replaced the answers in the Project section of CLAUDE.md."
    else
      rm -f "$tmp" "$blockfile"; echo "Could not update CLAUDE.md. It was left as it was." >&2; exit 1
    fi
  else
    if grep -q "$(printf '\r')" "$TARGET/CLAUDE.md"; then printf '%s\n' "$block" | sed "s/\$/$(printf '\r')/" >> "$TARGET/CLAUDE.md"
    else printf '%s\n' "$block" >> "$TARGET/CLAUDE.md"; fi
    echo "Recorded answers in CLAUDE.md."
  fi
fi
# The base record, on a first install (not when --reconfigure just changes the answers). A plain re-run of a set-up project
# that has a base only records the template files it just copied (the manifest), and leaves the base CLAUDE.md alone.
scope="$(base_scope)"; [ -z "$scope" ] || write_base "$scope"
fi
# --- Commit what the installer wrote ---
# Only new files the installer wrote, with explicit paths (never git add -A), in as many commits as the
# 400 line limit needs. Files are grouped (agents and .github, skills a to p, the other skills, hooks and settings, the rest) and
# packed in that order by their line count, a new commit at each group, so growing the template adds a commit instead of breaking CI.
# Hooks always run (no --no-verify). A refused commit, a hook that adds other files, or a commit
# that is undone afterwards is reported plainly. fsmonitor is off for these git calls.
# Paths get git's ":(literal)" prefix. The GIT_LITERAL_PATHSPECS variable is not used, because
# git passes it on to the user's own hooks and it would change what their glob pathspecs match.
# Mirrors template/.github/scripts/check-commit-size.sh: lock files, the vendored security-audit skill and
# binary files count as 0 lines. Anything else counts its lines (a new file is all additions).
limit=400
weight() {
  # CI excludes the skill by its path from the repo top, so only when the target is the repo root.
  [ -n "$prefix" ] || case "$1" in .claude/skills/security-audit/*) echo 0; return ;; esac
  sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^#/d' -e '/^$/d' -e '/[]*?:\/[]/d' "$SRC/.github/scripts/lock-files.txt" | grep -qxF -- "${1##*/}" && { echo 0; return; }
  # A file already in HEAD (an upgrade changed it) counts its added and deleted lines, as CI does. Binary files print "-" and count 0.
  if in_head "$1"; then
    g diff --numstat HEAD -- ":(literal)$1" | awk '$1 ~ /^[0-9]+$/ { s += $1 } $2 ~ /^[0-9]+$/ { s += $2 } END { print s + 0 }'; return
  fi
  # Like git: binary means a NUL byte in the first 8000 bytes.
  if [ "$(head -c 8000 "$TARGET/$1" | tr -dc '\000' | wc -c)" -gt 0 ]; then echo 0; else grep -c '' "$TARGET/$1" || true; fi
}
group() {
  case "$1" in
    .claude/agents/*|.github/*) echo 1 ;;
    .claude/skills/[abcdefghijklmnop]*) echo 2 ;;
    .claude/skills/*) echo 3 ;;
    .claude/hooks/*|.claude/settings.json) echo 4 ;;
    *) echo 5 ;;
  esac
}
is_upgraded() { [ "$upgrade" = 1 ] && case "$1" in .claude/harness-base/*) return 0 ;; esac; in_list "$1" "${upg[@]+"${upg[@]}"}"; }
msg_head="Add BC Guides harness"; noun=new
[ "$upgrade" = 0 ] || { msg_head="Upgrade BC Guides harness"; noun=changed; }
committed=0; commit_msg=""; any_commit=0
is_removed() { in_list "$1" "${rm_done[@]+"${rm_done[@]}"}"; }
in_head() { g cat-file -e "HEAD:./$1" 2>/dev/null; }
is_tracked() { g ls-files --error-unmatch -- ":(literal)$1" >/dev/null 2>&1; }
if [ "$commit_mode" != no ] && [ "$(( ${#written[@]} + ${#rm_done[@]} ))" -gt 0 ] && in_work_tree; then
  files=()
  for p in "${written[@]+"${written[@]}"}" "${rm_done[@]+"${rm_done[@]}"}"; do
    if is_removed "$p"; then ! is_tracked "$p" || files+=("$p"); continue; fi
    case "$p" in *$'\n'*) echo "  not committing a file whose name has a line break (commit it by hand)"; continue ;; esac
    if g check-ignore -q -- "$p" 2>/dev/null; then echo "  not committing $p (your .gitignore ignores it)"
    elif ! is_upgraded "$p" && is_tracked "$p"; then echo "  not committing $p (git already tracks that path)"
    else files+=("$p"); fi
  done
  secret_re='-----BEGIN [A-Z ]*PRIVATE KEY-----|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{20,}|xox[baprs]-[A-Za-z0-9-]{10,}|(^|[^A-Za-z0-9_-])sk-[A-Za-z0-9_-]{20,}'
  secret_hit() { local q; for q in "${files[@]+"${files[@]}"}"; do if grep -Eq -- "$secret_re" "$TARGET/$q" 2>/dev/null; then echo "$q"; return 0; fi; done; return 1; }
  hit="$(secret_hit || true)"
  if [ "${#files[@]}" -eq 0 ]; then :
  elif [ -n "$hit" ]; then
    commit_msg="Did not commit: $hit looks like it holds a secret. Check it, then commit by hand."
  elif ! g diff --cached --quiet 2>/dev/null; then
    commit_msg="Did not commit: you have staged changes, and the installer leaves them alone. Commit or unstage them first."
  else
    go=0
    if [ "$commit_mode" = yes ]; then go=1
    else
      ans=""
      if read -r -p "Commit these ${#files[@]} $noun files now, to the repo at $(shown_path "$(g rev-parse --show-toplevel 2>/dev/null)") (only these, nothing else)? [Y/n]: " ans; then
        if [ -z "$ans" ] || is_yes "$ans"; then go=1; fi
      fi
    fi
    # A file may have been edited while the prompt waited: scan again before anything is added.
    if [ "$go" = 1 ] && hit="$(secret_hit)"; then go=0; commit_msg="Did not commit: $hit looks like it holds a secret. Check it, then commit by hand."; fi
    if [ "$go" = 1 ]; then
      ok=1; made=0; done_files=(); extra=""; err=""; prefix="$(g rev-parse --show-prefix 2>/dev/null)"
      ordered=()
      sorted=(); while IFS= read -r p; do sorted+=("$p"); done < <(printf '%s\n' "${files[@]}" | LC_ALL=C sort)
      for gr in 1 2 3 4 5; do for p in "${sorted[@]}"; do [ "$(group "$p")" = "$gr" ] && ordered+=("$p"); done; done
      partof=(); nparts=1; used=0; lastgr=""
      for p in "${ordered[@]}"; do
        w="$(weight "$p")"; gr="$(group "$p")"
        # A new commit starts at each group and whenever the next file would push this one over the limit.
        if [ -n "$lastgr" ] && { [ "$gr" != "$lastgr" ] || { [ "$used" -gt 0 ] && [ $((used + w)) -gt "$limit" ]; }; }; then nparts=$((nparts+1)); used=0; fi
        lastgr="$gr"
        partof+=("$nparts"); used=$((used + w))
        [ "$w" -le "$limit" ] || echo "  warning: $p is $w lines on its own, over the $limit line limit of the CI size check"
      done
      for part in $(seq 1 "$nparts"); do
        sel=()
        for i in "${!ordered[@]}"; do [ "${partof[$i]}" = "$part" ] && sel+=("${ordered[$i]}"); done
        [ "${#sel[@]}" -gt 0 ] || continue
        litarr "${sel[@]}"
        if err="$(g add -- "${LIT[@]}" 2>&1 >/dev/null && g commit -q -m "$msg_head (part $part of $nparts)" -- "${LIT[@]}" 2>&1 >/dev/null)"; then
          made=$((made+1)); done_files+=("${sel[@]}")
          # A hook can change which files the commit holds. Compare with what we meant to commit.
          # diff-tree prints paths from the top of the repo, so the target's own prefix is added to ours.
          got="$(g diff-tree --root --no-commit-id --name-only -r HEAD 2>/dev/null | sort)"
          want="$(for p in "${sel[@]}"; do printf '%s%s\n' "$prefix" "$p"; done | sort)"
          [ "$got" = "$want" ] || extra="$extra $part"
        else
          ok=0; break
        fi
      done
      any_commit="$made"
      todo=()
      for p in "${files[@]}"; do
        in_list "$p" "${done_files[@]+"${done_files[@]}"}" || todo+=("$p")
      done
      if [ "$ok" = 0 ]; then
        if [ "${#todo[@]}" -gt 0 ]; then litarr "${todo[@]}"; g reset -q -- "${LIT[@]}" >/dev/null 2>&1 || true; fi
        if [ "$made" -gt 0 ]; then commit_msg="Part of the commit is done and part is not. $made of $nparts commits were made. Git refused the next one, so ${#todo[@]} files are in your folder and not staged. Nothing was bypassed."
        else commit_msg="Could not commit. The files are in your folder and are not staged. Nothing was bypassed."; fi
        [ -z "$err" ] || commit_msg="$commit_msg Git said: $(printf '%s' "$err" | clean)"
        commit_msg="$commit_msg Commit the rest by hand."
      else
        # A hook or another tool can undo a commit after it was made. Check before saying it worked.
        gone=0
        for p in "${files[@]}"; do
          h=0; in_head "$p" || h=1; r=0; is_removed "$p" || r=1
          [ "$h" != "$r" ] || gone=1
        done
        if [ "$gone" = 1 ]; then
          litarr "${files[@]}"; g reset -q -- "${LIT[@]}" >/dev/null 2>&1 || true
          where="The files are still in your folder and are not staged."
          for p in "${files[@]}"; do is_removed "$p" || continue; where="The written files are still in your folder and are not staged. The removed files are only in the backup, $backup_shown."; break; done
          commit_msg="The commit was made but is no longer there: something undid it (a hook or another tool). $where Nothing was bypassed. Commit them by hand, or follow your project's review rules for these paths."
        elif [ -n "$extra" ]; then
          commit_msg="A hook changed which files the commits hold (commits$extra, of $made made). Review HEAD before you push."
        else
          committed=1; echo "Committed ${#files[@]} $noun files in $made commit(s). Git hooks ran as normal. Your other changes were not touched."
        fi
      fi
    fi
  fi
  [ -z "$commit_msg" ] || echo "$commit_msg"
fi
if [ "$committed" = 0 ] && [ "$any_commit" = 0 ] && { [ -e "$TARGET/.git" ] || git -C "$TARGET" rev-parse --is-inside-work-tree >/dev/null 2>&1; } && [ "$copied" -gt 0 ] && [ "$upgrade" = 0 ]; then
  echo "Commit the new harness files before you start Claude Code (git add, then git commit). Some setups refuse to dispatch agents over an uncommitted tree."
  echo "CI checks each commit on a pull request is 400 changed lines or fewer (lock files and the vendored security-audit skill excluded), so pack the first commits by line count, not by a fixed number of parts. Add one folder at a time in this order: .claude/agents, .github, each folder in .claude/skills, .claude/hooks, .claude/settings.json, then each remaining top-level folder or file, one at a time. After each git add, count with git diff --cached --numstat (lock files and the vendored security-audit skill do not count), and commit before adding a folder that would take the total over 400. If one folder is over 400 on its own, add it by file. Run git status first and check nothing private is staged."
fi
doctor="$(dirname "$SRC")/scripts/doctor.sh"
if [ -f "$doctor" ]; then "$BASH" "$doctor" --missing </dev/null || true
else echo "Warning: scripts/doctor.sh is not beside install.sh, so this computer was not checked."; fi
for rel in "${emptied[@]+"${emptied[@]}"}"; do
  echo "Warning: $(shown_path "$TARGET/$rel") is empty, but the template's copy is not. It was kept, so what it does is missing. Delete it and run the installer again to get the template's copy."
done
if plain_file .github/CODEOWNERS && grep -q '^[^#]*@your-github-handle' "$TARGET/.github/CODEOWNERS"; then
  echo "Reminder: .github/CODEOWNERS still holds the placeholder @your-github-handle, so those lines name nobody. Replace it with your own GitHub handle or a team."
fi
if [ "$upgrade" = 0 ]; then echo "Done. Next: start Claude Code here and begin with the interview. Do not ask for code yet."
elif [ "$up_changed" = 1 ]; then echo "Done. Upgrade finished. Start Claude Code in a new session so it picks up the new agents and hooks."
else echo "Done."; fi
gate_report
