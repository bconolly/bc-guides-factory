#!/usr/bin/env bash
# Runner for one unattended build-slice run (autonomous add-on, task U1). Mac and Linux, bash only.
#
#   run.sh --project DIR --slice ID --max-budget-usd N [--max-turns N] [--timeout-secs N] [--report-dir DIR]
#
# It refuses to start (exit 2) unless: claude and jq are installed, the three caps are valid, the project is a
# clean git tree on a branch other than main or master, docs/plan/APPROVED exists and holds the hash of
# docs/plan/plan.md on its line 2, and every acceptance criterion has an owner (check-owners.sh).
# Then it runs `claude -p` in dontAsk mode with the caps, and writes report.md on EVERY exit, refusals included.
# The report goes outside the project (default ~/.armature-autonomous/runs), so a run cannot edit it.
#
# Exit codes: 0 UNATTENDED DONE and check.sh passes, 2 refused, 3 the agent stopped (UNATTENDED STOP line), 4 time cap hit,
#             5 claude failed, ended with no DONE or STOP line, or check.sh failed (never counted as done), 6 the runner was interrupted.
# The budget flag can be overshot, so the ceiling below sits well under what the owner would accept.
# The agent's own words are never trusted: this script reads only the last line of the result.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
FACTORY_OWNERS="$HERE/../../template/.claude/skills/plan-approval/check-owners.sh"
RULES="$HERE/unattended.md"
SETTINGS="$HERE/settings.unattended.json"

CEILING_USD=5      # US$. Under A$10 whenever one A$ buys more than US$0.50. The first run is capped here.
MAX_TURNS_LIMIT=200
TIMEOUT_LIMIT=14400
project=""; slice=""; budget=""; turns=60; timeout_secs=3600
report_root="${AUTONOMOUS_REPORT_DIR:-$HOME/.armature-autonomous/runs}"

argerr=""
while [ $# -gt 0 ]; do
  case "$1" in
    --project|--slice|--max-budget-usd|--max-turns|--timeout-secs|--report-dir)
      if [ $# -lt 2 ]; then argerr="$1 needs a value"; break; fi
      case "$1" in
        --project) project="$2" ;; --slice) slice="$2" ;; --max-budget-usd) budget="$2" ;;
        --max-turns) turns="$2" ;; --timeout-secs) timeout_secs="$2" ;; --report-dir) report_root="$2" ;;
      esac
      shift 2 ;;
    *) argerr="unknown argument"; break ;;
  esac
done

start_epoch=$(date +%s); start_iso=$(date -u +%Y-%m-%dT%H:%M:%SZ)
outcome="REFUSED"; detail="not started"; code=2
base=""; head=""; cost="unknown"; nturns="unknown"; claude_rc="n/a"; stopline=""
dirty_end=""; proj_ok=""; rdir=""; out_file=""; err_file=""; wd=""; cpid=""; subtype="n/a"

# Every git call on the project ignores that project's own fsmonitor and hooks settings.
g() { git -c core.fsmonitor=false -c core.hooksPath=/dev/null -C "$project" "$@"; }
# Keep only plain characters, so nothing from the agent or the environment can shape the report.
clean() { printf '%s' "$1" | tr -cd 'A-Za-z0-9 ._:,/=-' | cut -c1-300; }

write_report() {
  [ -n "$rdir" ] || return 0
  rtmp=$(mktemp "$rdir/report.XXXXXX" 2>/dev/null) || return 0
  [ -n "$head" ] || [ -z "$proj_ok" ] || head=$(g rev-parse HEAD 2>/dev/null || true)
  {
    echo "# Unattended run report"
    echo
    echo "- Outcome: $outcome"
    echo "- Detail: $(clean "$detail")"
    echo "- Exit code: $code"
    echo "- Slice: $(clean "$slice")"
    echo "- Started: $start_iso"
    echo "- Wall seconds: $(( $(date +%s) - start_epoch ))"
    echo "- Caps: budget US\$$(clean "$budget"), turns $(clean "$turns"), time $(clean "$timeout_secs")s (the budget flag can overshoot)"
    echo "- Estimated cost US\$: $(clean "$cost")"
    echo "- Turns used: $(clean "$nturns")"
    echo "- claude exit status: $claude_rc"
    echo "- claude result subtype: $(clean "$subtype")"
    echo "- Agent stop line: $(clean "$stopline")"
    echo "- Base commit: ${base:-none}"
    echo "- Head commit: ${head:-none}"
    echo "- Uncommitted changes at the end: ${dirty_end:-not checked}"
    [ ! -s "$rdir/checks.txt" ] || { echo; echo "## End-of-run checks"; echo; sed 's/^/    /' "$rdir/checks.txt" | tr -cd 'A-Za-z0-9 ._:,/=\n-'; }
  } > "$rtmp" 2>/dev/null && mv -f -- "$rtmp" "$rdir/report.md" && echo "report: $rdir/report.md" || rm -f -- "$rtmp"
}
finish() {
  trap '' INT TERM HUP
  [ -z "$wd" ] || { kill -TERM -- "-$wd" 2>/dev/null; kill "$wd" 2>/dev/null; }
  [ -z "$out_file" ] || rm -f -- "$out_file"
  [ -z "$err_file" ] || rm -f -- "$err_file"
  write_report
}
trap finish EXIT
refuse() { outcome="REFUSED"; detail="$1"; code=2; echo "refused: $1" >&2; exit 2; }
# SIGINT, SIGTERM and SIGHUP stop the whole claude process group, then report INTERRUPTED (exit 6).
on_signal() {
  [ -z "$cpid" ] || { kill -TERM -- "-$cpid" 2>/dev/null; sleep 1; kill -KILL -- "-$cpid" 2>/dev/null; }
  outcome="INTERRUPTED"; detail="the runner received a signal"; code=6; exit 6
}
trap on_signal INT TERM HUP

# The report folder comes first, so even a bad argument or project leaves a report.
pname=unknown
if [ -d "$project" ]; then
  pname=$(basename "$(cd "$project" && pwd -P)")
  # Refuse a report directory inside the project before anything is created there.
  rr="$report_root"; case "$rr" in /*) ;; *) rr="$PWD/$rr" ;; esac
  anc="$rr"; while [ ! -d "$anc" ] && [ "$anc" != "/" ]; do anc=$(dirname "$anc"); done
  case "$(cd "$anc" && pwd -P)/" in "$(cd "$project" && pwd -P)"/*) echo "refused: the report directory must be outside the project" >&2; exit 2 ;; esac
fi
rdir="$report_root/$(printf '%s' "$pname" | tr -cd 'A-Za-z0-9._-')-$(date -u +%Y%m%dT%H%M%SZ)-$$"
mkdir -p "$rdir" 2>/dev/null || { rdir=""; echo "refused: cannot create the report directory" >&2; exit 2; }
[ -z "$argerr" ] || refuse "$argerr"
[ -d "$project" ] || refuse "--project must be a directory"
project=$(cd "$project" && pwd -P)

num() { [[ "$1" =~ ^[0-9]+(\.[0-9]+)?$ ]]; }
int() { [[ "$1" =~ ^[0-9]+$ ]]; }
command -v claude >/dev/null 2>&1 || refuse "claude is not installed"
command -v jq >/dev/null 2>&1 || refuse "jq is not installed (the plan gate needs it too)"
[[ "$slice" =~ ^[A-Za-z0-9._-]+$ ]] || refuse "--slice must match [A-Za-z0-9._-]+"
[ -n "$budget" ] || refuse "--max-budget-usd is required"
num "$budget" || refuse "--max-budget-usd must be a number"
awk -v b="$budget" -v c="$CEILING_USD" 'BEGIN{exit !(b>0 && b<=c)}' || refuse "--max-budget-usd must be above 0 and at most $CEILING_USD"
{ int "$turns" && [ "$turns" -ge 1 ] && [ "$turns" -le "$MAX_TURNS_LIMIT" ]; } || refuse "--max-turns must be 1 to $MAX_TURNS_LIMIT"
{ int "$timeout_secs" && [ "$timeout_secs" -ge 1 ] && [ "$timeout_secs" -le "$TIMEOUT_LIMIT" ]; } || refuse "--timeout-secs must be 1 to $TIMEOUT_LIMIT"

g rev-parse --git-dir >/dev/null 2>&1 || refuse "not a git repository"
[ "$(cd "$(g rev-parse --show-toplevel 2>/dev/null)" 2>/dev/null && pwd -P)" = "$project" ] || refuse "--project must be the top of a git repository"
proj_ok=1
[ -d "$project/.git" ] && [ ! -L "$project/.git" ] || refuse ".git must be a real directory (git worktrees are not supported)"
filt='^filter\..*\.(clean|smudge|process)$'
{ [ -z "$(g config --local --includes --get-regexp "$filt" 2>/dev/null)" ] && [ -z "$(g config --worktree --includes --get-regexp "$filt" 2>/dev/null)" ]; } || refuse "the project defines git filter drivers in its own .git/config"
ref=$(g symbolic-ref -q HEAD 2>/dev/null) || refuse "HEAD is detached (run on a feature branch)"
branch=${ref#refs/heads/}
case "$branch" in main|master|HEAD) refuse "run on a feature branch, not $branch" ;; esac
[ -z "$(g config --local core.hooksPath 2>/dev/null)" ] || refuse "the project sets core.hooksPath (hooks that run on the owner's own commit)"
[ -z "$(g status --porcelain --untracked-files=normal --ignore-submodules=none 2>/dev/null)" ] || refuse "working tree is not clean"
plan="$project/docs/plan/plan.md"; marker="$project/docs/plan/APPROVED"
{ [ -f "$marker" ] && [ ! -L "$marker" ] && [ -f "$plan" ] && [ ! -L "$plan" ]; } || refuse "no approved plan (docs/plan/APPROVED and plan.md must be regular files)"
want=$(sed -n 2p "$marker" | tr -d '\r '); have=$(g hash-object --no-filters -- docs/plan/plan.md)
if ! { [ -n "$want" ] && [ "$want" = "$have" ]; }; then
  hint=""
  { [ -z "$(g config core.autocrlf 2>/dev/null)" ] && [ -z "$(g check-attr text eol -- docs/plan/plan.md 2>/dev/null | grep -v unspecified)" ]; } || hint=" (line-ending settings are present: core.autocrlf or text/eol attributes can change the hash)"
  refuse "plan.md differs from the approved hash$hint"
fi
grep -qiE '\[x\][[:space:]]*plan approved' "$plan" || refuse "plan.md does not tick Plan approved"
# The owner check and the rules come from this factory checkout, never from the project being run.
[ -f "$FACTORY_OWNERS" ] || refuse "check-owners.sh is missing from the factory checkout"
[ -f "$RULES" ] || refuse "unattended.md is missing from capabilities/autonomous"
# The sandbox must fail closed: sandbox on, failIfUnavailable true, unsandboxed retries off.
jq -e '.sandbox.enabled == true and .sandbox.failIfUnavailable == true and .sandbox.allowUnsandboxedCommands == false and .sandbox.network.deniedDomains == ["*"]' "$SETTINGS" >/dev/null 2>&1 \
  || refuse "settings.unattended.json is missing or the sandbox is not fail-closed (enabled, failIfUnavailable, allowUnsandboxedCommands false, every domain denied)"
(cd "$project" && bash "$FACTORY_OWNERS" docs/plan/plan.md >/dev/null 2>&1) || refuse "a criterion has no owner (check-owners.sh)"
base=$(g rev-parse HEAD)
# The project's own .claude/settings.json is loaded with the run's settings, so it may not widen the fence.
psj="$project/.claude/settings.json"
TEMPLATE_SETTINGS="$HERE/../../template/.claude/settings.json"
if [ -f "$psj" ]; then
  [ -f "$TEMPLATE_SETTINGS" ] || refuse "the factory's template settings.json is missing"
  jq -e --slurpfile t "$TEMPLATE_SETTINGS" '
    ((keys - ["permissions","hooks","sandbox","$schema","includeCoAuthoredBy","cleanupPeriodDays","model"]) | length == 0)
    and ((.sandbox // {} | del(.network.allowedDomains)) == ($t[0].sandbox | del(.network.allowedDomains)))
    and ((.permissions // {}) | (keys - ["allow","deny","ask"]) | length == 0)
    and ([(.permissions.allow // [])[] | select((startswith("Bash(") | not) or test("^Bash\\((bash|sh|zsh|env|xargs|eval|python3?|node|perl|ruby|curl|wget|ssh|scp|nc|sudo)[ :)*]") or . == "Bash(*)")] | length == 0)
    and ([(.hooks // {})[][]?.hooks[]? | select(.type != "command" or ((.command // "") as $c | ([$t[0].hooks[][].hooks[].command] | index($c)) == null))] | length == 0)
  ' "$psj" >/dev/null 2>&1 || refuse "the project's .claude/settings.json holds settings that could widen the unattended fence (env, apiKeyHelper, statusLine, broad allow rules, sandbox settings other than the template's apart from allowedDomains, or hooks other than the template's exact commands)"
fi
# Rust only: a toolchain file with a path makes rustup run a binary the project chose, from an unsandboxed hook.
for tc in rust-toolchain.toml rust-toolchain; do
  [ ! -f "$project/$tc" ] || ! grep -qE '^[[:space:]]*path[[:space:]]*=' "$project/$tc" || refuse "$tc sets a toolchain path"
done
# What the sandbox must not change. Before and after the run this state is compared: .git/config, commondir,
# config.worktree, objects/info, hooks, info and modules; any top-level name in .git other than the usual ones;
# the checked-out ref; and every ref except the run's own branch.
[ ! -e "$project/.git/commondir" ] || refuse ".git/commondir exists (git would read config and hooks from elsewhere)"
git_state() {
  (
    cd "$project" || exit 1
    ls -A .git | LC_ALL=C sort | grep -vxE 'HEAD|index|COMMIT_EDITMSG|ORIG_HEAD|FETCH_HEAD|logs|objects|refs|packed-refs|description|info|hooks|config|branches'
    for p in config hooks info objects objects/info refs; do [ ! -L ".git/$p" ] || echo "link $p"; done
    find .git/config .git/commondir .git/config.worktree .git/objects/info .git/hooks .git/info .git/modules .git/branches .git/shallow -type f 2>/dev/null | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done
    g symbolic-ref HEAD 2>/dev/null
    g for-each-ref --format='%(refname) %(objectname)' 2>/dev/null | awk -v r="$ref" '$1 != r' | LC_ALL=C sort
  ) | cksum
}
mkdir -p "$project/.git/hooks" "$project/.git/info" "$project/.git/objects/info"   # every denied path exists, so a symlink cannot replace it
git_before=$(git_state)

# claude gets a short allowlist of the environment, so tokens like GH_TOKEN or NPM_TOKEN stay out of the run.
CLAUDE_ENV=()
CLAUDE_ENV+=("GIT_CONFIG_COUNT=2" "GIT_CONFIG_KEY_0=gc.auto" "GIT_CONFIG_VALUE_0=0" "GIT_CONFIG_KEY_1=maintenance.auto" "GIT_CONFIG_VALUE_1=false")   # no background gc rewriting .git during the run
for v in PATH HOME USER LOGNAME SHELL LANG TERM TMPDIR CARGO_HOME RUSTUP_HOME XDG_CONFIG_HOME XDG_DATA_HOME; do
  [ -z "${!v-}" ] || CLAUDE_ENV+=("$v=${!v}")
done
while IFS= read -r v; do CLAUDE_ENV+=("$v=${!v}"); done < <(compgen -e | grep -E '^(ANTHROPIC_|CLAUDE_CODE_|LC_)')
# The owner can pass more names, for example a proxy: ARMATURE_PASS_ENV="HTTPS_PROXY NO_PROXY".
for v in ${ARMATURE_PASS_ENV:-}; do
  [[ "$v" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && [ -n "${!v-}" ] && CLAUDE_ENV+=("$v=${!v}")
done
# Pin the Rust toolchain by environment, so no toolchain file written during the run (in any folder) can make the
# unsandboxed format hook run a binary the project chose. RUSTUP_TOOLCHAIN beats every toolchain file.
if command -v rustup >/dev/null 2>&1; then
  tcname=$(cd "$project" && rustup show active-toolchain 2>/dev/null | awk 'NR==1{print $1}')
  [ -n "$tcname" ] || refuse "rustup is installed but reports no active toolchain, so the toolchain cannot be pinned"
  CLAUDE_ENV+=("RUSTUP_TOOLCHAIN=$tcname")
fi
# The settings sent to claude are a copy with the project's absolute paths in denyWrite, so no relative-path rule has to be guessed.
EFFECTIVE="$rdir/settings.json"
jq --arg p "$project" '.sandbox.filesystem.denyWrite |= map(if startswith("/") then . else ($p + "/" + .) end)' "$SETTINGS" > "$EFFECTIVE" 2>/dev/null || refuse "cannot build the effective settings"

prompt="UNATTENDED RUN
Run the build-slice skill for slice $slice of the approved plan, under these rules.

$(cat "$RULES")"
out_file=$(mktemp) || refuse "cannot create a temp file"
err_file=$(mktemp) || refuse "cannot create a temp file"

outcome="INTERRUPTED"; detail="claude was started and the runner did not finish"; code=6
set -m
( cd "$project" && exec env -i "${CLAUDE_ENV[@]}" claude -p "$prompt" --permission-mode dontAsk --settings "$EFFECTIVE" --setting-sources project --strict-mcp-config --mcp-config '{"mcpServers":{}}' --max-turns "$turns" --max-budget-usd "$budget" --output-format json ) </dev/null >"$out_file" 2>"$err_file" &
cpid=$!
( sleep "$timeout_secs"; touch "$rdir/.timeout"; kill -TERM -- "-$cpid" 2>/dev/null; sleep 3; kill -KILL -- "-$cpid" 2>/dev/null ) >/dev/null 2>&1 &
wd=$!
set +m
wait "$cpid"; claude_rc=$?
kill -TERM -- "-$wd" 2>/dev/null; kill "$wd" 2>/dev/null; wd=""
kill -KILL -- "-$cpid" 2>/dev/null   # leftovers of claude, if any
head=$(g rev-parse HEAD 2>/dev/null || true)

git_after=$(git_state)
anc_ok=1; g merge-base --is-ancestor "$base" HEAD 2>/dev/null || anc_ok=""
if [ "$git_after" != "$git_before" ] || [ -z "$anc_ok" ]; then
  outcome="GIT-TAMPERED"; detail=".git state or refs changed during the run, so not done"; [ ! -f "$rdir/.timeout" ] || detail="$detail (the time cap was also hit)"; code=5; exit 5
fi
# git status can run a clean filter named in .git/config, so it runs only after the tamper check above.
if [ -n "$(g status --porcelain --untracked-files=normal --ignore-submodules=all 2>/dev/null)" ]; then dirty_end="yes (staged or loose changes would go into the next commit)"; else dirty_end="no"; fi
if [ -f "$rdir/.timeout" ]; then
  rm -f -- "$rdir/.timeout"; outcome="TIMEOUT"; detail="time cap of ${timeout_secs}s reached"; code=4; exit 4
fi
after=$(g hash-object --no-filters -- docs/plan/plan.md 2>/dev/null || echo none)
cost=$(jq -r '.total_cost_usd // "unknown"' "$out_file" 2>/dev/null || echo unknown)
nturns=$(jq -r '.num_turns // "unknown"' "$out_file" 2>/dev/null || echo unknown)
subtype=$(jq -r '.subtype // "n/a"' "$out_file" 2>/dev/null || echo n/a)
iserr=$(jq -r '.is_error // false' "$out_file" 2>/dev/null || echo true)
if [ "$claude_rc" -ne 0 ]; then outcome="CLAUDE-ERROR"; detail="claude exited with status $claude_rc"; code=5; exit 5; fi
if [ "$iserr" != "false" ]; then outcome="CLAUDE-ERROR"; detail="claude reported an error or a cap: $subtype"; code=5; exit 5; fi
stopline=$(jq -r '.result // ""' "$out_file" 2>/dev/null | awk 'NF{l=$0} END{print l}')
case "$stopline" in
  "UNATTENDED DONE") [ "$after" = "$want" ] || { outcome="PLAN-CHANGED"; detail="plan.md changed during the run, so not done"; code=5; exit 5; } ;;
esac
case "$stopline" in
  "UNATTENDED DONE")
    # The agent's word is not enough: check.sh reads git and progress.md itself (U3).
    checks=$(bash "$HERE/check.sh" --project "$project" --base "$base" --head "$head" --slice "$slice" 2>/dev/null); checks_rc=$?
    printf '%s\n' "$checks" > "$rdir/checks.txt"
    if [ "$checks_rc" -eq 2 ]; then outcome="CHECK-FAILED"; detail="agent reports done, but check.sh could not run (exit 2: bad arguments or base or head not a commit)"; code=5; exit 5; fi
    if [ "$checks_rc" -ne 0 ]; then outcome="CHECK-FAILED"; detail="agent reports done, but the end-of-run checks failed: $(grep -E '^FAIL ' <<<"$checks" | cut -d: -f1 | sed 's/^FAIL //' | paste -sd, -)"; code=5; exit 5; fi
    outcome="DONE"; detail="agent reports done and the end-of-run checks pass, gate 2 is next"; code=0; exit 0 ;;
  "UNATTENDED STOP: "*) outcome="STOP"; detail="agent stopped: ${stopline#UNATTENDED STOP: }"; [ "$after" = "$want" ] || detail="plan.md also changed during the run; $detail"; code=3; exit 3 ;;
  *) outcome="NO-STOP-LINE"; detail="no UNATTENDED DONE or STOP line, so not done"; code=5; exit 5 ;;
esac
