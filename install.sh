#!/usr/bin/env bash
# Lightweight installer for the BC Guides harness.
# Usage: ./install.sh [--reconfigure] [target-dir]    (default: current directory)
# Copies template/ into the target without overwriting anything, looks at the
# codebase, asks a few questions and records the answers in CLAUDE.md.
# If CLAUDE.md already has the installer's "## Project" section (the heading and its
# "The commands above override" line, outside code fences) the project is set up: the
# questions are skipped and the answers kept. --reconfigure asks again and replaces only
# the lines the installer wrote in that section. A folder name starting with - needs --.
set -eu

SRC="$(cd "$(dirname "$0")" && pwd)/template"
TARGET=""; reconf=0; flags=1
for a in "$@"; do
  if [ "$flags" = 1 ]; then
    case "$a" in
      --) flags=0; continue ;;
      --reconfigure) reconf=1; continue ;;
      -*) echo "Unknown option: $a (use -- before a folder name that starts with -)" >&2; exit 2 ;;
    esac
  fi
  [ -z "$TARGET" ] || { echo "Only one target folder is allowed." >&2; exit 2; }
  TARGET="$a"
done
TARGET="${TARGET:-.}"
[ -d "$TARGET" ] || { echo "Target folder not found: $TARGET" >&2; exit 1; }
case "$TARGET" in /*) ;; *) TARGET="./$TARGET" ;; esac
TARGET="$(CDPATH= cd -P -- "$TARGET" && pwd)"
setup_done=0; harness=0
if [ -f "$TARGET/CLAUDE.md" ] && [ ! -L "$TARGET/CLAUDE.md" ] && awk '
    { sub(/\r$/, "") }
    /^```/ { f = !f }
    !f && /^## / { insec = (!seen && $0 == "## Project"); if (insec) seen = 1 }
    !f && insec && /^- The commands above override the default/ { m = 1 }
    END { exit !(seen && m) }' "$TARGET/CLAUDE.md"; then setup_done=1; fi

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
echo "Looking at $TARGET"
echo "  Detected stack: $stack"
echo "  Also found:${found:- nothing else}"

# --- Copy without overwriting ---
copied=0; kept=0
while IFS= read -r -d '' f; do
  rel="${f#"$SRC"/}"
  if [ "$stack" != "Rust" ]; then
    case "$rel" in rust-toolchain.toml|.github/workflows/ci.yml) echo "  skipped $rel (Rust only)"; continue;; esac
  fi
  dest="$TARGET/$rel"
  if [ "$rel" = "CLAUDE.md" ] && { [ -e "$dest" ] || [ -L "$dest" ]; } && [ "$setup_done" = 1 ]; then
    echo "  kept existing CLAUDE.md"; kept=$((kept+1)); continue
  fi
  if [ "$rel" = "CLAUDE.md" ] && { [ -e "$dest" ] || [ -L "$dest" ]; }; then
    harness=1; kept=$((kept+1))
    if [ -e "$TARGET/CLAUDE.harness.md" ] || [ -L "$TARGET/CLAUDE.harness.md" ]; then
      echo "  kept your CLAUDE.md and the existing CLAUDE.harness.md (merge the template by hand)"
    else
      cp "$f" "$TARGET/CLAUDE.harness.md"; echo "  kept your CLAUDE.md, saved template as CLAUDE.harness.md (merge it by hand)"
    fi
    continue
  fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then echo "  kept existing $rel"; kept=$((kept+1)); continue; fi
  mkdir -p "$(dirname "$dest")"; cp "$f" "$dest"; copied=$((copied+1))
done < <(find "$SRC" -type f -print0)
echo "Copied $copied files, kept $kept existing."

if [ "$setup_done" = 1 ] && [ "$reconf" = 0 ]; then
  echo; echo "Already set up (CLAUDE.md has a Project section). Keeping your answers. Run with --reconfigure to answer the questions again."
else
  # --- Questions ---
  ask() { local a=""; read -r -p "$1 [$2]: " a || true; a="${a:-$2}"; printf '%s' "$a" | tr -d '[:cntrl:]'; }
  echo; echo "A few questions to fill in CLAUDE.md (Enter accepts the default)."
  name="$(ask 'Project name' "$(basename "$TARGET")")"
  purpose="$(ask 'One line: what does it do and for whom' 'to be filled in')"
  stack="$(ask 'Stack' "$stack")"
  test_cmd="$(ask 'Test command' "$test_cmd")"
  lint_cmd="$(ask 'Lint command' "$lint_cmd")"
  deploy="$(ask 'Where does it deploy' 'not decided')"

  # --- Record answers ---
  block="$(printf '\n## Project\n- Name: %s\n- Purpose: %s\n- Stack: %s\n- Test command: %s\n- Lint command: %s\n- Deploy: %s\n- The commands above override the default Rust commands in "Always".\n' \
    "$name" "$purpose" "$stack" "$test_cmd" "$lint_cmd" "$deploy")"
  if [ "$harness" = 1 ] || [ ! -f "$TARGET/CLAUDE.md" ]; then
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
if { [ -e "$TARGET/.git" ] || git -C "$TARGET" rev-parse --is-inside-work-tree >/dev/null 2>&1; } && [ "$copied" -gt 0 ]; then
  echo "Commit the new harness files before you start Claude Code (git add, then git commit). Some setups refuse to dispatch agents over an uncommitted tree."
  echo "CI checks each commit on a pull request is 400 changed lines or fewer (lock files and the vendored security-audit skill excluded), so make the first commit in three parts: .claude/agents and .claude/skills, then .claude/hooks and .claude/settings.json, then everything else. Run git status first and check nothing private is staged."
fi
echo "Done. Next: start Claude Code here and begin with the interview. Do not ask for code yet."
