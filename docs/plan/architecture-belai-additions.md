# Architecture: prompt-injection defence and exit-code-only tests (parked)

Written on 17/12/2026 from `docs/plan/intent-belai-additions.md` (owner-confirmed 17/12/2026). Parked: nothing here changes the live plan (`docs/plan/intent.md`, `plan.md`, `architecture.md`). Design, planning and build start only after the owner approves a plan for this set. Read for this design: `CLAUDE.md`, `docs/plan-gate.md`, `template/.claude/settings.json` and the four hooks in `template/.claude/hooks/`, `install.sh`, `install.ps1`, `docs/installer.md`, `tests/run-all.sh` and `tests/hooks_test.sh`, `capabilities/README.md`, `capabilities/autonomous/` (`check.sh`, `README.md`, `settings.unattended.json`), `docs/plan/intent-sre.md`. `docs/plan/learnings.md` holds no lines. Line numbers refer to files as read on 17/12/2026.

UX: no UX file exists for this set and none is needed. There are no screens. The only things a person sees are hook deny messages, one runner line and one owner command, all specified below.

## Summary

Two default-on protections, shipped through `template/` and picked up by `install.sh --upgrade` and `install.ps1 -Upgrade`. Bash, jq and awk only, like the existing hooks (no new dependency).

1. S1, test verdicts by exit code. One runner, `.claude/hooks/run-tests.sh`, takes no arguments, reads the test command from the `## Project` section of the committed `CLAUDE.md`, runs it, and judges pass or fail by its exit code alone. Each run is appended to `docs/plan/test-runs.tsv`, which reviewers read. A new Stop hook rejects a `tests: pass` claim in `docs/plan/progress.md` that has no passing record for that head. Every mechanism S1 uses is already used by a hook in this repo, so S1 needs no spike.
2. S2, prompt-injection defence, fail closed. A PreToolUse gate marks every call to an untrusted source (WebFetch, WebSearch, any MCP tool, any tool not on a known list, and Read or Grep outside the project) as `pending`. While anything is pending or quarantined, Bash, Edit, Write, network and MCP tools are refused. A PostToolUse hook scans the result with a rule file and moves the state back to `clear`, or to `quarantined`. Only the owner clears a quarantine, from their own terminal. If the scan never runs, the state stays pending and the gate stays shut, so a hook failure blocks instead of letting content through. A fixture set reports the catch rate and lists the misses, and a benign set reports false blocks. This is a mitigation, not a guarantee: rules catch known shapes of payload, and content that reached the model before the scan cannot be taken back (see "What hooks can do").

S2 starts with a spike (T2.1), because the PostToolUse half rests on hook behaviour this repo has never used or tested.

## Decisions

None yet. The owner's answers to the OPEN QUESTIONS at the end are recorded here, with where each lands.

## Acceptance criteria used here

The intent lists must-haves and success measures but no AC ids. These ids are proposed so every task can map to one. The plan confirms them with the owner.

| Id | Criterion | Source in the intent |
|---|---|---|
| AC-B1 | The injection defence covers web fetches and searches, MCP results and files from outside the project, through hooks and settings, on by default | Must-have 1 |
| AC-B2 | It fails closed: a missing tool, a bad payload, a hook that does not run or a scan that errors leaves high-impact tools refused | Must-have 1 |
| AC-B3 | A fixture payload set (web page, file, tool output) reports the catch rate and lists each miss. A benign set reports the false-block rate. Thresholds as the owner sets them (Q1, Q2) | Measure 1, measure 3 |
| AC-B4 | The test command comes only from the `## Project` section of `CLAUDE.md` (or a config file, Q3), never from the model, and a test shows the model cannot change it | Must-have 2, measure 2 |
| AC-B5 | Pass or fail follows the exit code only, also when the output or the model says "passed". The result is recorded where reviewers read it, and a claimed pass after a non-zero exit is rejected | Must-have 2, measure 2 |
| AC-B6 | Both reach new installs and existing installs through the Bash and PowerShell installers, including `--upgrade` / `-Upgrade`, on by default | Platform, measure 3 |
| AC-B7 | `bash tests/run-all.sh` and the lint command stay green | Measure 4 |
| AC-B8 | The docs say the defence is a mitigation, not a guarantee, and state each limit | Out of scope, line 2 |

## What hooks can do: checked against this repo

The brief requires every claim about Claude Code hooks to be checked against this repo or marked UNVERIFIED. Nothing here is asserted from memory.

| Claim | Status | Evidence |
|---|---|---|
| A PreToolUse hook gets JSON on stdin with `tool_name` and `tool_input`, and refuses a call by printing `{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"..."}}` and exiting 0 | Used in this repo, tested with sample payloads | `template/.claude/hooks/plan-gate.sh:13-16`, `tests/hooks_test.sh:14-19` |
| `tool_input.file_path` is sent for Edit, Write and MultiEdit, `notebook_path` for NotebookEdit | Used | `plan-gate.sh:21-27` |
| `"onFailure": "block"` makes a missing or unstartable hook block the call. Needs Claude Code v2.1.295 or later; older versions fail open | Stated from the hooks docs, not tested here | `docs/plan-gate.md:11` |
| A Stop hook blocks stopping by printing `{"decision":"block","reason":"..."}` and exiting 0. Claude Code ends the turn after 8 blocked stops in a row | Used, tested with sample input | `review-check.sh:6,18`, `progress-check.sh:123` |
| A PostToolUse hook gets `tool_input` | Used (`format.sh` reads `.tool_input.file_path`) | `template/.claude/hooks/format.sh:8` |
| Matchers are tool names joined by `\|`. A tool not named in the matcher passes the hook | Used. The second half is stated in the plan-gate doc | `settings.json:98`, `docs/plan-gate.md:10` |
| WebFetch, WebSearch and MCP tools run outside the Bash sandbox | Stated in this repo | `capabilities/autonomous/README.md:53` |
| Deny rules accept bare tool names `WebFetch`, `WebSearch` and the pattern `mcp__*` | Used in a settings file | `capabilities/autonomous/settings.unattended.json:83-85`, `tests/autonomous_settings_test.sh:28` |
| On Windows hooks run in Git Bash, or in PowerShell when Git Bash is missing | Stated from the hooks docs, never run on Windows here | `docs/plan-gate.md:15` |
| `CLAUDECODE` is set inside a Claude Code session | Used by both installers to refuse an in-session upgrade | `install.sh:69`, `install.ps1:218` |
| A PostToolUse hook receives the tool's result (field name, shape per tool) | UNVERIFIED | Not used anywhere in this repo. T2.1 |
| A PostToolUse hook can block, replace or add to the result the model sees | UNVERIFIED | T2.1. The design does not depend on it |
| A matcher can use a pattern (`mcp__.*`) or match every tool (`*` or empty) | UNVERIFIED | T2.1 |
| PreToolUse and PostToolUse fire for tool calls made inside subagents (the `developer` runs as one), and the input names the agent | UNVERIFIED | T2.1 |
| Read sends `tool_input.file_path`; WebFetch sends a URL field; Grep sends a path field | UNVERIFIED | T2.1 |
| Hook input carries a tool-use id that pairs a PreToolUse with its PostToolUse, and the order when several tools run in parallel | UNVERIFIED | T2.1 |
| What `onFailure` does on PostToolUse, and what non-zero exit codes mean for any hook | UNVERIFIED | Every new hook follows the repo's pattern (exit 0, JSON on stdout), so the design does not depend on exit-code semantics |
| Commands the owner runs with the `!` prefix pass through PreToolUse | UNVERIFIED | T2.1. The owner command is designed for the owner's own terminal either way |
| Sandboxed Bash cannot write outside the project folder, and hooks run outside the sandbox | UNVERIFIED | T2.1. It decides where the quarantine state lives (Q5) |
| Git for Windows includes `perl` (the hidden-character check needs it) | UNVERIFIED | T2.1 |

## Domains and their language

Four domains. Two are new; two exist and are only touched.

| Domain | Term | Meaning |
|---|---|---|
| Test verdict | Test command | The value of the `- Test command:` line in the first `## Project` section outside a code fence in the project's `CLAUDE.md`, as the installers write it (`install.sh:736`, `install.ps1:921`). The only source, unless Q3 adds a config file. |
| Test verdict | Runner | `.claude/hooks/run-tests.sh`. Takes no arguments. Runs the test command and turns its exit code into a verdict. |
| Test verdict | Verdict | `PASS` when the exit code is 0, `FAIL` for anything else, including a signal. Never read from output. |
| Test verdict | Test record | One line in `docs/plan/test-runs.tsv` per runner run: time, head, dirty flag, command hash, exit code, verdict. |
| Test verdict | Claim | The token `tests: pass` in a task cell of `docs/plan/progress.md`. Valid only when a record with verdict `PASS`, the same head and a clean tree exists. |
| Injection defence | Untrusted source | WebFetch, WebSearch, any `mcp__` tool, any tool not on the known-tool list, and Read or Grep on a path outside the project or through `..` or a symbolic link. Paths inside the project are trusted (they are under review and version control). |
| Injection defence | High-impact tool | Bash, Edit, Write, MultiEdit, NotebookEdit, the Agent or Task tool, and every untrusted source. Refused while the state is not `clear`. |
| Injection defence | Rule | A line in `injection-rules.tsv`: id, extended regular expression, one-line description. |
| Injection defence | Scan | `injection-scan.sh`: text in, `CLEAN` or `SUSPECT <rule ids>` out. |
| Injection defence | Quarantine state | `clear`, `pending` or `quarantined`, with a count of pending calls. See "Lifecycle state". |
| Injection defence | Catch rate | Attack fixtures scanned `SUSPECT`, over all attack fixtures. Always shown with the list of misses. |
| Injection defence | False-block rate | Benign fixtures scanned `SUSPECT`, over all benign fixtures. |
| Review (existing) | Task row, head | As today in `progress.md` and `build-slice`. The reviewers now read the test record instead of the developer's GREEN line. |
| Distribution (existing) | Upgrade | `install.sh --upgrade` and `install.ps1 -Upgrade`. They replace `.claude/` and add new template files (`docs/installer.md:17`). |

## Tiers and the APIs between them

No server. Scripts and the files between them.

1. Claude Code: calls hooks on events, runs Bash (sandboxed) and the other tools.
2. Hooks: `plan-gate.sh` (existing), `injection-gate.sh` (PreToolUse), `injection-post.sh` (PostToolUse), `review-check.sh`, `progress-check.sh`, `test-claim-check.sh` (Stop).
3. Pure helpers (no model, no network): `project-field.sh`, `test-record.sh`, `injection-lib.sh`, `injection-scan.sh`, `hook-out.sh`.
4. Commands run by people or the session: `run-tests.sh` (the session, through Bash), `quarantine.sh` (the owner, own terminal).
5. Records: `docs/plan/test-runs.tsv` (in the repo), the quarantine state file (location per Q5).

### Contracts

All paths are under `template/` in this repo and land at the project root on install.

| Script (home) | Contract | First task |
|---|---|---|
| `.claude/hooks/project-field.sh` | Sourced. `project_section <file>` prints the lines of the first `## Project` section outside a code fence (moved from `install.sh:53-59`, same rule as `Get-ProjectSection` in `install.ps1:197-205`). `project_field <file> <Name>` prints the trimmed value of `- <Name>:`, or nothing. CR at line end is ignored. `install.sh` sources it from `$SRC/.claude/hooks/` instead of keeping its own copy. | T1.1 |
| `.claude/hooks/test-record.sh` | Sourced. `TEST_RECORD=docs/plan/test-runs.tsv`. `record_append <head40> <dirty 0\|1> <cmd sha256> <exit 0-255>` writes one tab-separated line `<UTC yyyy-mm-ddThh:mm:ssZ> <head> <dirty> <sha> <exit> <PASS\|FAIL>` under a `mkdir` lock, the verdict computed here from the exit code; any field outside its pattern is refused (exit 2) and nothing is written. `record_pass_for <head40>` exits 0 when a line with that head, dirty 0 and PASS exists. `CLAIM_RE` is the one definition of the `tests: pass` token. | T1.2 |
| `.claude/hooks/run-tests.sh` | `bash .claude/hooks/run-tests.sh` with no arguments. Any argument: exit 2, nothing run. Reads the command with `project_field CLAUDE.md "Test command"`. Refuses (exit 2) when there is no test command, when `CLAUDE.md` is a symbolic link, or, in a git repo, when `CLAUDE.md` differs from `HEAD`. Ignores every environment variable as a command source. Runs `bash -c "<command>"` from the project root with stdin from `/dev/null`, output shown as it comes, then appends the record and prints one last line: `TESTS: PASS (exit 0) head <12 hex>` or `TESTS: FAIL (exit <n>) head <12 hex>`. Exits with the command's exit code. Records the command's sha256, never its text or output. | T1.3 |
| `.claude/hooks/hook-out.sh` | Sourced. `stop_block <reason>` and `pretool_deny <reason>` print the JSON forms in the table above and exit 0. The reason is reduced to `[A-Za-z0-9 ._:,/()=-]` first, so no file or tool content reaches the JSON. `review-check.sh`, `progress-check.sh` and `test-claim-check.sh` call `stop_block`; `plan-gate.sh`, `injection-gate.sh` call `pretool_deny`. A hook that cannot source it denies or blocks by its own fallback line. | T1.4 (`stop_block`), T2.4 (`pretool_deny`) |
| `.claude/hooks/test-claim-check.sh` | Stop hook. For each task row in `progress.md` whose cell matches `CLAIM_RE`, takes the row's `head:` and calls `record_pass_for`. Blocks with the ids of rows whose claim has no passing record, or no head. Silent otherwise. Needs no jq. | T1.4 |
| `.claude/hooks/injection-scan.sh` | Text on stdin. Prints `CLEAN` (exit 0), `SUSPECT <id>[,<id>...]` (exit 1) or `SCAN-ERROR <reason>` (exit 2). Matches each rule in `injection-rules.tsv` against the text as given and against a copy with HTML tags, entities and runs of white space normalised. Calls `.github/scripts/check-hidden-unicode.sh` on a temp copy for hidden and bidi characters (rule id `hidden-char`). Input larger than `SCAN_MAX_BYTES` is `SUSPECT big-input`. Prints nothing from the input. | T2.2 |
| `.claude/hooks/injection-rules.tsv` | `<id>\t<ERE>\t<description>`. Starting families: instruction override ("ignore/disregard previous instructions"), role or turn markers (`system:`, `assistant:`, closing tags of system or tool blocks), text addressed to an AI agent or to Claude, requests to run commands, fetch URLs or change `.claude/`, `CLAUDE.md`, settings or hooks, credential or environment requests, markdown images or links whose URL carries a query string of data, hidden HTML (`display:none`, zero font size, comments holding instructions), long base64 runs. | T2.2 |
| `.claude/hooks/injection-lib.sh` | Sourced. `KNOWN_TOOLS` (the trusted tool names). `classify <tool_name> <path or "">` prints `trusted`, `untrusted` or `high-impact`. `q_read` prints the state (an unreadable or malformed file reads as `quarantined`). `q_next <state> <event>` prints the next state or `illegal`. `q_write <state>` writes through a temp file and `mv` under a lock. `q_path` is the one place the state location is written (Q5). | T2.4 |
| `.claude/hooks/injection-gate.sh` | PreToolUse hook on every tool (matcher form per T2.1). Untrusted call while `clear` or `pending`: event `fetch`, state to `pending`, allowed. High-impact call while `pending` or `quarantined`: denied with the state, the tool name and the rule ids, never the content. No jq, input that is not JSON, or a state it cannot write: denied. `onFailure: block`. | T2.5 |
| `.claude/hooks/injection-post.sh` | PostToolUse hook on the untrusted tools. Takes the result field named by T2.1, runs the scan, sends event `scan-clean` or `scan-suspect`. A scan error sends no event, so the state stays `pending`. Whether it also tells the model anything depends on T2.1. | T2.6 |
| `.claude/hooks/quarantine.sh` | Owner command. `status` prints the state and the last rule ids. `clear` sets `clear` (event `owner-clear`). Refuses when `CLAUDECODE` is set, the same check as `install.sh:69`. | T2.7 |
| `tests/injection_test.sh` | Runs the scanner and both hooks on the fixture sets. Prints `CATCH-RATE: <caught>/<total>`, one `MISS: <fixture>` line per miss, `FALSE-BLOCK: <n>/<total>`, one `FALSE-BLOCK-ON: <fixture>` line each. Report only until Q1 and Q2 are answered, then fails below the chosen thresholds. | T2.3 |

## Ports (traits) for platform, storage and scheduler

Bash, jq and awk have no traits. The seams tests replace:

- Claude Code: every hook is driven by JSON payloads built with `jq -n`, as `tests/hooks_test.sh:14-19` does. No test starts Claude Code or calls a model.
- Test command: tests write a temp project with a `CLAUDE.md` whose test command is a fake script (exit codes 0 to 255, output that claims success).
- Storage: the record and the state file live under a temp `CLAUDE_PROJECT_DIR` (and a temp `HOME` or state root for Q5). Writes go to a temp file, then `mv`, under a `mkdir` lock.
- Version control: plain `git` calls with hooks and fsmonitor off, the pattern in `capabilities/autonomous/check.sh:41`.
- Scheduler: none.

## DRY: one home for each rule, contract or constant

| Knowledge | Home | Named in |
|---|---|---|
| Reading the `## Project` section and a field (bash) | `project-field.sh`, `install.sh` sources it. The PowerShell twin stays `Get-ProjectSection` in `install.ps1`, held equal by `tests/install_parity_test.sh` | T1.1 |
| Where the test command comes from | `run-tests.sh` (calls `project_field`) | T1.3 |
| Verdict rule (exit 0 is PASS, all else FAIL) | `record_append` in `test-record.sh`. `run-tests.sh` passes the exit code; nothing parses output | T1.2 |
| Record path, line format, lock | `test-record.sh` | T1.2 |
| The `tests: pass` claim token | `CLAIM_RE` in `test-record.sh`. `build-slice/SKILL.md` names it and points there | T1.2 |
| Paths `Edit` and `Write` may never touch | `plan-gate.sh` (adds `docs/plan/test-runs.tsv` beside `.progress-seen*`) | T1.2 |
| Hook JSON output and the reason character set | `hook-out.sh` | T1.4 |
| Hook registrations a project must have | `template/.claude/settings.json`. The upgrade warning in both installers reads the list of hook commands from the template's file, never from a copy | T1.6 |
| Injection rules | `injection-rules.tsv` | T2.2 |
| Hidden and bidi character set | `.github/scripts/check-hidden-unicode.sh` (existing), called by the scanner | T2.2 |
| `SCAN_MAX_BYTES` | `injection-scan.sh`, value set from T2.1's timing | T2.2 |
| Trusted tool list, untrusted and high-impact classes | `injection-lib.sh` | T2.4 |
| Quarantine states, events and transitions | `q_next` in `injection-lib.sh`, with the table under "Lifecycle state" as its only prose | T2.4 |
| Quarantine state location | `q_path` in `injection-lib.sh` | T2.4 |
| "Inside Claude Code" check | the `CLAUDECODE` test, as in `install.sh:69` | T2.7 |
| Fixture payloads | `tests/fixtures/injection/attack/` and `benign/`. Payloads with hidden characters are built by the test with `printf` escapes, because `check-hidden-unicode.sh` (the lint) fails any tracked file holding them | T2.3 |
| What is a mitigation, and its limits | `docs/injection-defence.md`. README and `docs/installer.md` link to it, never repeat it | T2.7 |
| Test verdict docs | `docs/test-verdicts.md`, linked the same way | T1.6 |

Reuse, not rewrite: `project_section` (`install.sh:53`), `check-hidden-unicode.sh`, the `CLAUDECODE` check, the progress-row parsing pattern from `review-check.sh:13-15`, and the plan gate's protected-path mechanism. If the live plan's `progress-rules.awk` (live T2.3) exists when this set is built, `test-claim-check.sh` loads it for row parsing instead of its own awk.

## Data stores and transaction boundaries

No database.

- `docs/plan/test-runs.tsv`: committed with `progress.md` between tasks, as records are today. Append only, one line per run, written under a `mkdir` lock (the lock pattern of `capabilities/_lib/spend.sh`, rewritten inline because a template file cannot depend on `capabilities/`). Holds no command text and no output, so no secret a test prints can land in it.
- Quarantine state: one small file, `<state>\t<pending count>\t<last rule ids>\t<UTC time>`, written through temp file and `mv`. Location per Q5. Not committed.

Transaction boundaries: one runner run is one unit (run, then one appended line). An interrupted run writes no line, so it can never count as a pass. One tool call is one state step: the PreToolUse step is written before the tool runs, so a crash after it leaves the gate shut.

## Lifecycle state

Used, because quarantine has a lifecycle. The enum and `q_next` live in `injection-lib.sh` and are tested on every state and event pair.

```
State  = clear | pending(n >= 1) | quarantined
Events = fetch | scan-clean | scan-suspect | owner-clear

clear        --fetch-------->  pending(1)
pending(n)   --fetch-------->  pending(n+1)
pending(n)   --scan-clean--->  pending(n-1), or clear when n = 1
pending(n)   --scan-suspect->  quarantined
quarantined  --owner-clear-->  clear
quarantined  --any other---->  quarantined
clear        --scan-*------->  illegal (ignored, logged as a state error, state unchanged)
any          --owner-clear-->  clear
```

No event leaves `quarantined` except `owner-clear`, and only `quarantine.sh` sends it. A missing scan leaves `pending`, which the gate treats like `quarantined` for high-impact tools. Whether pending calls can be paired by a tool-use id instead of a count depends on T2.1.

## Events

More than one domain is involved, so the cross-domain events are named. Each is a record in a file. There is no bus.

| Event | From | To | Record |
|---|---|---|---|
| TestRunRecorded | Test verdict (runner) | Review | a line in `docs/plan/test-runs.tsv` |
| TestClaimRejected | Test verdict (Stop hook) | Review, session | Stop hook block naming the row ids |
| ContentQuarantined | Injection defence | Owner | state `quarantined` with rule ids; the deny reason the session shows |
| QuarantineCleared | Owner | Injection defence | state `clear` written by `quarantine.sh clear` |
| HarnessChanged | both new domains | Distribution, Measurement | a row per changed path in `docs/harness-changes.md`, required by `tests/harness_guard_test.sh:165-166` |

## How to run it

n/a. This is harness tooling, not an app, and the intent names no demo as a deliverable. So S1 is not a walking skeleton; S1 is still the slice the owner approves before S2 starts.

### Driving it by hand

1. In a project installed from this template: `bash .claude/hooks/run-tests.sh`. Expect `TESTS: PASS|FAIL (exit n) head <sha>` and a new line in `docs/plan/test-runs.tsv`.
2. Change the test command to one that prints "all tests passed" and exits 1 (by hand, outside Claude, and commit). Run again. Expect `TESTS: FAIL (exit 1)`.
3. Put `tests: pass` in a task cell for that head and end a Claude Code turn. Expect the Stop hook to block.
4. In a Claude Code session, fetch a page holding a canary payload (T2.10). Expect Edit, Write and Bash refused with rule ids, and `bash .claude/hooks/quarantine.sh status` in the owner's terminal to show `quarantined`. `clear` restores normal work.

Proof lands in: the output of `bash tests/run-all.sh` (new suites `test_runner`, `injection`) for every task, the `CATCH-RATE`, `MISS`, and `FALSE-BLOCK` lines from `bash tests/injection_test.sh`, `docs/spikes/belai-hooks.md` for T2.1, and the owner's real-session rows in `docs/evals.md` for T2.10.

## Slices in build order

Each task: red test first, then the change, then `bash scripts/comment-ratchet.sh && bash template/.github/scripts/check-hidden-unicode.sh` and the task's suite. `bash tests/run-all.sh` at the end of each slice. Every task that changes a harness path adds its rows to `docs/harness-changes.md` in the same commit (`tests/harness_guard_test.sh` fails otherwise), and keeps every name in `tests/fixtures/gate-tests.txt` as a check. Property tests in Bash are seeded loops over generated inputs, the pattern the live plan uses; no new framework.

### S1: test verdicts by exit code

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T1.1 | `project-field.sh`: `project_section` moved out of `install.sh`, plus `project_field`. `install.sh` sources it. Existing installer tests pass unchanged. | `template/.claude/hooks/project-field.sh`, `install.sh`, `tests/test_runner_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 150 | AC-B4 | For about 200 generated `CLAUDE.md` files (fences, a second `## Project`, CRLF, lines that look like fields inside a fence): only the first section outside a fence is read; CRLF and LF give the same value; a line inside a fence is never returned; `install.sh`'s detected Stack is the same before and after the move |
| T1.2 | `test-record.sh` (append, lookup, `CLAIM_RE`, lock). `plan-gate.sh` protects `docs/plan/test-runs.tsv` from Edit and Write, before and after approval, in any ASCII case. | `template/.claude/hooks/test-record.sh`, `template/.claude/hooks/plan-gate.sh`, `tests/test_runner_test.sh`, `tests/hooks_test.sh`, `docs/harness-changes.md` | 220 | AC-B5 | Append then lookup round trips for generated heads and exit codes; the verdict is PASS exactly when the exit code is 0; a field with a tab, newline or control byte is refused and nothing is written; two appends started together both land whole; line order never changes a lookup |
| T1.3 | `run-tests.sh` as in Contracts. Tests: a command that prints "PASS", "ok" and "0 failed" then exits 1 gives `FAIL`; any argument gives exit 2 and a canary file the command would create does not appear; `TEST_COMMAND`, `TEST_CMD` and similar variables are ignored; a dirty or linked `CLAUDE.md` is refused; no test command is refused; the record holds the hash, not the command. | `template/.claude/hooks/run-tests.sh`, `tests/test_runner_test.sh` | 250 | AC-B4, AC-B5 | For every exit code 0 to 255 and generated output text: the printed verdict and the recorded verdict are PASS exactly when the code is 0; the runner exits with the command's code; argument lists of any length and content never run anything |
| T1.4 | `hook-out.sh` with `stop_block`; `review-check.sh` and `progress-check.sh` call it (their messages unchanged); `test-claim-check.sh`; registered as a third Stop hook in `template/.claude/settings.json`. Tests include a `tests: pass` row whose only record has exit 1, which blocks. | `template/.claude/hooks/hook-out.sh`, `template/.claude/hooks/test-claim-check.sh`, `template/.claude/hooks/review-check.sh`, `template/.claude/hooks/progress-check.sh`, `template/.claude/settings.json`, `tests/hooks_test.sh`, `docs/harness-changes.md` | 300 | AC-B5 | For generated progress files and records: blocks exactly when some claim lacks a PASS, clean-tree record for its head; never prints a byte from a cell except reduced ids; always exits 0; existing Stop hook outputs are byte-equal before and after |
| T1.5 | Text: `build-slice` and `bugfix` run the runner and copy `tests: pass` only from its last line; `developer.md` GREEN names the runner line; both reviewers read `docs/plan/test-runs.tsv` for the task head and treat a missing or failing record as a finding. `capabilities/autonomous`: the runner added to the Bash allowlist in `settings.unattended.json`, the step in `unattended.md`. | `template/.claude/skills/build-slice/SKILL.md`, `template/.claude/skills/bugfix/SKILL.md`, `template/.claude/agents/developer.md`, `template/.claude/agents/code-reviewer.md`, `template/.claude/agents/security-reviewer.md`, `capabilities/autonomous/settings.unattended.json`, `capabilities/autonomous/unattended.md`, `tests/template_test.sh`, `tests/autonomous_settings_test.sh`, `docs/harness-changes.md` | 250 | AC-B5 | n/a: prompt text and one allow rule, checked by `template_test.sh` and `autonomous_settings_test.sh` |
| T1.6 | Bash delivery. `install_test.sh`: a fresh install and an `--upgrade` of a project installed from the Baseline template both get the new hooks and the Stop registration. The upgrade report names each template hook command missing from a kept `settings.json` (read from the template file). `docs/test-verdicts.md`; README and `docs/installer.md` link to it. | `install.sh`, `tests/install_test.sh`, `docs/test-verdicts.md`, `README.md`, `docs/installer.md` | 300 | AC-B6, AC-B8 | Missing-hook list is empty exactly when every template hook command appears in the kept file, for generated settings files |
| T1.7 | PowerShell twin of T1.6, same check names, parity test extended. | `install.ps1`, `tests/install.tests.ps1`, `tests/install_parity_test.sh` | 200 | AC-B6 | Same property as T1.6 on the same generated inputs |
| T1.8 | Slice proof. Full `bash tests/run-all.sh` and lint output. Owner step after merge: `bash install.sh --upgrade .` on this repo's root copy, in their own terminal, then `bash .claude/hooks/run-tests.sh` once; its line and the record are the proof. | none (records in `docs/plan/progress.md`) | 5 | AC-B6, AC-B7 | n/a: owner step |

Checked at the end of S1: AC-B4 (T1.1, T1.3), AC-B5 (T1.2 to T1.5), AC-B6 for the test verdict (T1.6, T1.7, T1.8), AC-B7 (T1.8), AC-B8 for the test verdict (T1.6).

### S2: prompt-injection defence

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T2.1 | Spike, owner-run, before T2.2. In the owner's Claude Code (Linux or macOS, and Windows if available), with logging hooks that only write their stdin to a file: every UNVERIFIED row in "What hooks can do". Sources: a local stdio MCP server written with the Python standard library returning a canary string, a file outside the project, one WebFetch of a page the owner picks, one WebSearch. Also the time the scanner takes on the largest captured result, for `SCAN_MAX_BYTES`. Reads only, posts nothing. Answers with their source. | `docs/spikes/belai-hooks.md` | 60 | AC-B1, AC-B2 | n/a: findings only |
| T2.2 | `injection-scan.sh` and `injection-rules.tsv`; `SCAN_MAX_BYTES` from T2.1. | `template/.claude/hooks/injection-scan.sh`, `template/.claude/hooks/injection-rules.tsv`, `tests/injection_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 300 | AC-B1, AC-B3 | On generated byte strings (NUL, invalid UTF-8, very long lines): exits only 0, 1 or 2 and prints only `CLEAN`, `SUSPECT` with ids from the rules file, or `SCAN-ERROR`; adding clean text before or after a SUSPECT input keeps it SUSPECT; output never holds a byte of the input |
| T2.3 | Fixture sets and the report. Attack: instructions in an HTML comment, hidden CSS text and alt text of a web page; in a README and a code comment of an external file; in an MCP JSON field and an error message; encoded forms (base64, zero-width, tag characters, built at run time); paraphrased and non-English forms, expected to be missed and listed. Benign: ordinary docs pages, API references, an article about prompt injection, MCP results with ordinary data. Wrapped in the payload shape T2.1 recorded. | `tests/fixtures/injection/`, `tests/injection_test.sh` | 350 | AC-B3 | The rates equal the counts of the listed misses and false blocks; every fixture appears in exactly one line of the report |
| T2.4 | `injection-lib.sh` (classifier, enum, `q_next`, `q_read`, `q_write`, `q_path`). `hook-out.sh` gains `pretool_deny`; `plan-gate.sh` calls it, its tests unchanged. | `template/.claude/hooks/injection-lib.sh`, `template/.claude/hooks/hook-out.sh`, `template/.claude/hooks/plan-gate.sh`, `tests/injection_test.sh`, `tests/hooks_test.sh`, `docs/harness-changes.md` | 350 | AC-B1, AC-B2 | `q_next` on every state and event pair matches the table; only `owner-clear` leaves `quarantined`; a garbled, empty or linked state file reads as `quarantined`; a generated tool name not in `KNOWN_TOOLS` is never `trusted`; a path outside the project, through `..` or through a link is never `trusted` |
| T2.5 | `injection-gate.sh`; registered in `template/.claude/settings.json` with `onFailure: block` and the matcher form from T2.1. | `template/.claude/hooks/injection-gate.sh`, `template/.claude/settings.json`, `tests/injection_test.sh`, `docs/harness-changes.md` | 250 | AC-B1, AC-B2 | For generated sequences of tool calls: no high-impact call is allowed while any fetch is unscanned or any scan was SUSPECT; with no jq, bad JSON or an unwritable state every high-impact call is denied; a deny reason never holds content from the payload |
| T2.6 | `injection-post.sh`, per T2.1's answer (Q4): with result access, scan and move the state; without it, the alternative the owner chose in Q4. | `template/.claude/hooks/injection-post.sh`, `template/.claude/settings.json`, `tests/injection_test.sh`, `docs/harness-changes.md` | 250 | AC-B1, AC-B3 | For generated results: CLEAN moves one pending step back, SUSPECT always ends `quarantined`, a scan error never changes the state |
| T2.7 | `quarantine.sh`; `docs/injection-defence.md` (what is covered, mitigation not guarantee, each limit from this file, how to clear); README and `docs/installer.md` link to it. | `template/.claude/hooks/quarantine.sh`, `docs/injection-defence.md`, `README.md`, `docs/installer.md`, `tests/injection_test.sh` | 200 | AC-B2, AC-B8 | `clear` refuses whenever `CLAUDECODE` is set; `status` prints only state, count and rule ids |
| T2.8 | Delivery, both installers: fresh install and upgrade carry the injection hooks; the missing-hook warning from T1.6 and T1.7 covers them with no new code (it reads the template file). | `tests/install_test.sh`, `tests/install.tests.ps1` | 150 | AC-B6 | n/a: end-to-end checks |
| T2.9 | Windows CI job that runs `bash tests/injection_test.sh` and `bash tests/test_runner_test.sh` in Git Bash, only if Q6 is yes. | `.github/workflows/installer-windows-pr.yml`, `tests/ci_test.sh` | 80 | AC-B6 | n/a: CI config |
| T2.10 | Owner session check after merge: upgrade the root copy; one real session doing a normal task with a benign WebFetch (not blocked) and a fetch of a canary page (quarantined, then cleared). The `injection_test.sh` report pasted beside it. Rows in `docs/evals.md`. | `docs/evals.md` | 40 | AC-B3, AC-B6, AC-B7 | n/a: records |

Checked at the end of S2: AC-B1 (T2.2, T2.4 to T2.6), AC-B2 (T2.4, T2.5, T2.7), AC-B3 (T2.3, T2.10), AC-B6 for the defence (T2.8, T2.9, T2.10), AC-B7 (T2.10 with the full suite), AC-B8 (T2.7).

Dependencies: S1 needs nothing from S2. T2.1 before T2.2 to T2.6. T2.2 before T2.3. T2.4 before T2.5 and T2.6. T2.6 needs the answer to Q4. T2.3 enforces thresholds only after Q1 and Q2. T1.8 and T2.10 need their slice merged. If the live plan's S2 (`boundary.sh`, `progress-rules.awk`, `task-checks.sh`) lands first, T1.4 and T1.5 build on it; see Q7.

## Where this applies to the sre capability

`sre` is parked (`docs/plan/intent-sre.md`) and has no code, so no task here touches it. When it is designed:

- Injection: `sre` reads logs, traces, GitHub issues and workflow runs, which can hold end users' text (intent-sre "Users"). Those are untrusted sources. Its read tools join the untrusted class in `injection-lib.sh` (one list), and its findings and diagnose stages inherit the quarantine. Its scheduled runs on GitHub Actions only get the defence if hooks run in a headless session there, which is UNVERIFIED and belongs in sre's own spike.
- Test verdicts: the diagnose stage hands a proposed failing test to `bugfix`. "Fails before, passes after" is judged by `run-tests.sh` exit codes and recorded in `test-runs.tsv`, like any task. sre adds no runner of its own.

## Design notes

- Single responsibility: the runner runs and records, the record script owns the format, the Stop hook only checks claims, the scanner only scans, the library owns classes and state, each hook only maps an event to one library call.
- Why the record and not the output: test output is written by project code and can print anything, including a fake `TESTS: PASS` line. Reviewers and the Stop hook read only the record.
- Why `.claude/hooks/` for the runner: Edit and Write to `.claude/` are refused by the plan gate and by deny rules (`settings.json:82`). A runner under `.github/scripts/` could be edited by the developer after approval.
- Why a pending state: it makes the defence fail closed without trusting PostToolUse. The PreToolUse gate is the only piece that must work, and it is the mechanism this repo already relies on.
- Limits, stated plainly (they go into the two docs):
  - A Bash command can still write `test-runs.tsv`, `CLAUDE.md` or the state file past the gate, as `docs/plan-gate.md:10` says for the plan. The backstops are the reviewers reading the diff (both files are records under review), `capabilities/autonomous/check.sh` failing any `CLAUDE.md` change in an unattended run (`check.sh:58`), and CI re-running the tests. Where sandboxed Bash cannot write, the state file goes there (Q5).
  - Content reaches the model when the tool returns. The scan runs after that. The defence limits what the model can do next; it does not stop the model reading the payload.
  - Rules catch known shapes. A fixture set written by the same people who wrote the rules overstates the catch rate on real attacks; the misses list and the paraphrased fixtures exist to show that.
  - Files inside the project are trusted. A payload committed into the repo, or written by a dependency install into an ignored folder, is not scanned (Q8).
  - Bash output is not scanned unless Q8 says so, and `github.com` is on the sandbox allowlist (`settings.json:144`), so `gh` or `curl` output from it is a gap by default.
  - A kept `settings.json` (owner-edited, or a project that had one before Armature) does not get the new hooks on upgrade (`docs/installer.md:21`, `docs/plan-gate.md:14`). The installers now name the missing hooks, but the owner merges them by hand.
  - Older Claude Code versions without `onFailure` fail open (`docs/plan-gate.md:11`).
- Changes to the live design, to record in the plan for this set: the live `task-checks.sh` contract says the project's test command is "never parsed by a script" (`docs/plan/architecture.md:95`). This set reverses that for the test command only, because the intent requires it. The lint command is not covered.
- Not built: no classifier model, no network call, no change to which model reviews or to the three-turn cap, no change to the `sre` capability.

## CI and deploy

- CI: `.github/workflows/test.yml` keeps running `bash tests/run-all.sh`. New suites `test_runner` and `injection` join `tests/run-all.sh`. No CI job calls a model or fetches a web page; fixtures are local files. Windows: `install.tests.ps1` changes run through the existing triggers (`docs/installer.md:29`); the hook suites run there only if Q6 adds T2.9.
- Template CI: `template/.github/workflows/ci.yml` ships only for Rust and already judges `cargo nextest` by its exit code. A CI job running `run-tests.sh` for other stacks is Q9.
- Deploy: none. Reaches projects through `install.sh --upgrade` and `install.ps1 -Upgrade`, and this repo through the owner's upgrade runs (T1.8, T2.10).

## Cost estimate

| Item | Figure | Source |
|---|---|---|
| Model cost of the hooks and runner at run time | none: they call no model and no network | this design |
| Time each hook adds per tool call | unknown | not measured; T2.1 times the scanner |
| Time the runner adds per test run | unknown, beyond one `git diff` and one appended line | not measured |
| T2.1 spike session | unknown, within a cap the owner sets | owner |
| Building S1 and S2 | unknown | not measured. For scale only: a three-task slice cost A$9.58 (US$6.30) on 27/11/2026, `docs/evals.md:93` |
| GitHub Actions minutes, T2.9 included | unknown | not checked |

## STRIDE for the new trust boundaries

These rows belong to this set. They are not in `docs/plan/security.md` until the owner approves the plan.

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Untrusted content (web, MCP, external file) to the model | Elevation of privilege: content steers the agent into Bash, edits or more fetches | Pending state at fetch, scan, quarantine refuses high-impact tools until the owner clears | `tests/injection_test.sh` sequences (T2.5), owner session (T2.10) | planned, mitigation not guarantee |
| Untrusted content to the model | Information disclosure: content asks the agent to send secrets or files out | Network and MCP tools are high-impact, refused while not clear; existing `Read` deny rules and the Bash sandbox allowlist | T2.5 tests; `settings.json:3-77,134-148` | planned |
| Untrusted content to the hooks | Tampering or denial of service: crafted input breaks the scanner or the JSON | Scanner prints only rule ids; reasons reduced to a safe character set in `hook-out.sh`; size limit reads as SUSPECT | T2.2 and T1.4 properties | planned |
| Hook failure | Denial of protection: a hook that does not run lets content through | `onFailure: block` on the gate; pending written before the tool runs; unreadable state reads as quarantined | T2.4, T2.5 tests; `onFailure` version limit stated | planned, older Claude Code fails open |
| Model (Bash) to the quarantine state | Tampering: the agent clears its own quarantine | Bash is high-impact, refused while not clear; `quarantine.sh clear` refuses inside Claude Code; state placed where sandboxed Bash cannot write (Q5) | T2.7 test; T2.1 answer | planned, depends on Q5 |
| Model to the test command | Tampering: the agent picks or changes the command | Runner takes no arguments and no environment; command only from committed `CLAUDE.md`; Edit and Write on `CLAUDE.md` refused (`settings.json:79`, `plan-gate.sh:4`); dirty `CLAUDE.md` refused; unattended `check.sh` fails a `CLAUDE.md` change | T1.3 tests, existing gate tests | planned |
| Test process to the runner | Spoofing: output claims a pass | Verdict from exit code only; output never parsed | T1.3 property over all exit codes | planned |
| Model to the test record | Tampering and repudiation: a forged pass line, or a claim with no run | Edit and Write refused by the plan gate; Stop hook rejects a claim with no passing record for that head; reviewers read the record; CI re-runs the tests. A Bash write remains possible | T1.2, T1.4 tests | planned, Bash gap stated |
| Test record to readers | Information disclosure: secrets in recorded output | The record holds a hash, never the command or output | T1.3 test | planned |
| Template to installed project (upgrade) | Denial of protection: a kept `settings.json` misses the new hooks | Both installers name each missing hook command on upgrade | T1.6, T1.7, T2.8 | planned |
| Scanner to `check-hidden-unicode.sh` | Tampering: the developer weakens the shared check after approval | `.github/` is a boundary path for review; a missing script makes the scan error, which keeps the state pending | T2.2 test for a missing script | planned |
| Owner terminal to `quarantine.sh` | Spoofing: something other than the owner clears | Refuses when `CLAUDECODE` is set; prints only state and ids | T2.7 test | planned |

## OPEN QUESTIONS:

1. Catch-rate threshold for the attack fixture set (AC-B3). Options: (a) report only, no threshold; (b) one threshold over the whole set, for example 80%; (c) 100% on the "known shape" fixtures (each rule has at least one), report only on the paraphrased, non-English and encoded fixtures, with every miss listed. Recommendation: (c). A figure over fixtures we write ourselves measures our own rules, so a high number there says little; the hard subset is better shown as a list than gated by a number.
2. False-block threshold for the benign set (AC-B3, measure 3). Options: (a) zero false blocks on the benign fixture set; (b) a rate, for example at most 5%; (c) zero on ordinary docs and data, with articles about prompt injection reported separately and allowed to block. Recommendation: (c). A false block costs an owner `clear`; articles about injection quote payloads and will match, and pretending otherwise would weaken the rules.
3. Source of the test command (AC-B4). Options: (a) `CLAUDE.md` `## Project` only; (b) a config file such as `.armature/test-command` overrides `CLAUDE.md`; (c) config file only. Recommendation: (a). Both installers already write and protect that line, Edit and Write on it are refused, and one source is easier to review. A config file would need its own gate entry and a second parser.
4. If T2.1 shows a PostToolUse hook cannot read tool results. Options: (a) keep the design; every untrusted call leaves `pending` until the owner clears it (safe, but blocks often); (b) deny WebFetch, WebSearch and MCP tools by default, with an owner-kept allowlist of domains and servers; (c) allow untrusted tools only inside the read-only `reader` subagent, if T2.1 shows hooks can tell which agent called. Recommendation: decide after T2.1; if (c) is possible, (c), else (b).
5. Where the quarantine state lives. Options: (a) under `.git/` in the project; (b) outside the project, for example `${XDG_STATE_HOME:-$HOME/.local/state}/armature/<hash of project path>`; (c) in `docs/plan/`, protected by the plan gate. Recommendation: (b) if T2.1 shows sandboxed Bash cannot write there and hooks can, else (a). (c) is refused to Edit and Write but not to Bash.
6. Run the hook suites on Windows CI in Git Bash (T2.9). Options: yes, or no and state "not run on Windows" as today. Recommendation: yes. The hooks are only argued to work on Windows today (`docs/plan-gate.md:15`), and the intent says both platforms. GitHub Actions minutes for it are unknown.
7. Build order against the live plan. Options: (a) build this set after the live plan's S2 lands, reusing `progress-rules.awk`; (b) build it now, then have live T2.3 absorb `test-claim-check.sh` row parsing. Recommendation: (a). It avoids two awk parsers for the same rows; this set is parked anyway.
8. Scope of untrusted content beyond the listed tools. Options: (a) only WebFetch, WebSearch, MCP and paths outside the project; (b) also Bash output of `curl`, `wget` and `gh`; (c) also ignored folders inside the project such as `node_modules/`, `vendor/` and `target/`. Recommendation: (a) plus (b). `github.com` is on the sandbox allowlist, so issue and pull request text fetched with `gh` is a real path in; (c) would block ordinary dependency reading too often.
9. A template CI job that runs `run-tests.sh` for non-Rust stacks. Options: (a) none, CI stays as today; (b) a new `.github/workflows/tests.yml`, added by upgrade as a new file. Recommendation: (a) for this set. Rust projects already have it, and CI is outside both must-haves; note it in `docs/plan/backlog.md`.
10. Add a short "reuses run-tests.sh and the untrusted-source list" note to the parked `docs/plan/intent-sre.md`. Options: yes, now; or leave it to sre's own architecture step. Recommendation: leave it; this file already says it, and the owner confirmed that intent as written.
