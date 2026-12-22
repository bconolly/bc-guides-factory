# S10-T1 native-feature spike

Researched 20/12/2026 against Claude Code 2.1.353 (installed here). Sources are official docs only. Quotes marked (raw) were checked in the fetched page text. Quotes marked (summary) came through a page summary and should be re-read before a task relies on them word for word. No behaviour was tested by running a changed setup; only the environment variable was read.

## 1. CLAUDE_CODE_REMOTE
URL: https://code.claude.com/docs/en/hooks (raw)
> The `$CLAUDE_CODE_REMOTE` environment variable is `"true"` in remote web environments and not set in the local CLI.

Local check: this cloud session has `CLAUDE_CODE_REMOTE=true`. Exact value is the string `true`; unset means local.

## 2. Stop hook
URL: https://code.claude.com/docs/en/hooks (raw)
- Exit 2: `Stop` row of the per-event table reads "Prevents Claude from stopping, continues the conversation". "The message that comes with the block is your hook's stderr."
- Caveat: stdout blank and stderr containing `No such file` or `can't open` is treated as a missing script, so exit 2 becomes non-blocking.
- `systemMessage` (JSON on stdout, exit 0): "Warning message shown to the user." Stdout must hold only the JSON object. `continue: false` beats exit 2 on Stop.
- `stop_hook_active`: "The `stop_hook_active` field is `true` when Claude Code is already continuing as a result of a stop hook."
- Cap: "after stop hooks have continued the turn eight times in a row, Claude Code overrides the next block and ends the turn." The count resets when Claude calls a tool. `CLAUDE_CODE_STOP_HOOK_BLOCK_CAP` raises it. This means a native cap of 8 exists, but it counts only consecutive blocks with no tool call, so it is not a retry counter across a session.
- stdin fields (common): `session_id` ("Current session identifier"), `prompt_id`, `transcript_path`, `cwd`, `permission_mode`, `hook_event_name`. Stop adds `stop_hook_active`, `last_assistant_message`, `background_tasks`, `session_crons`.

## 3. Deny merge between --settings and project settings
URL: https://code.claude.com/docs/en/settings (raw)
> When you set the same list key, such as `permissions.allow`, in more than one file, Claude Code combines the lists instead of picking one, so each file can add entries without removing another file's.

> **`--settings`**: ... Claude Code applies it above your user, project, and local files and below managed settings.

URL: https://code.claude.com/docs/en/permissions (raw): "Rules are evaluated in order: deny, then ask, then allow. The first match in that order determines the outcome". Also: "`deny` and `ask` rules apply right away" (no trust step, settings page).
Answer: deny lists from every loaded source combine, and any match denies. A deny in a `--settings` file applies only when that file is passed on the command line; it cannot remove a project deny. Not tested by running.

## 4. Bash deny matching
URL: https://code.claude.com/docs/en/permissions (raw)
- Prefix: "Claude Code matches everything before the first `*` as written"; `Bash(ls *)` matches `ls -la` and bare `ls`, not `lsof`; `Bash(ls*)` matches `lsof`. `:*` at the end is equivalent to ` *`.
- Compound: separators `&&`, `||`, `;`, `|`, `|&`, `&`, newlines. "Deny and ask rules apply when any subcommand matches them, including a command nested inside a subshell, a command substitution, or a control-flow body".
- Leading variables: "A deny or ask rule matches past any leading assignment, so `Bash(rm *)` in deny still matches `FOO=bar rm -rf tmp/`." Wrappers `timeout`, `time`, `nice`, `nohup`, `stdbuf`, `command`, `builtin` are stripped.
- Not matched: "a deny or ask rule covers the invocation Claude usually produces and isn't a security boundary around the program". Table: `Bash(rm *)` misses `/bin/rm -rf build/` and `bash -c 'rm -rf build/'`; `Bash(git push *)` misses `git -C . push origin main` and `git -c push.default=current push origin main`. Runners such as `npx`, `docker exec`, `devbox run` are not stripped.
- `Bash(command:rm *)` style rules are ignored with a warning.

Where `*` may go, read 22/12/2026. URL: https://code.claude.com/docs/en/permissions, section "Wildcard patterns" (raw):
- (a) Middle `*`, across spaces: yes. "A `*` can go anywhere in the rule: at the start, in the middle, or at the end." and "A `*` in a Bash rule matches any text, including spaces, so one rule covers a family of commands."
- (b) A set of letters, such as any short-flag cluster holding `f`: unknown. The page documents `*` as the wildcard in a Bash rule and says nothing about a letter set or character class.
- (c) Trailing ` *` matching the bare command when the rule has an earlier `*`: no. "A `*` at the end, with a space before it, also matches the bare command." then "That holds only when the trailing `*` is the rule's only wildcard: `Bash(* --help *)` matches `npm --help x` but not `npm --help`." So a rule such as `Bash(git push * -f *)` needs `Bash(git push * -f)` beside it.

Consequence for S11-T1 and S15-T2: spell out each denied form, say in docs that the sandbox is the real fence, and keep the one list of spellings that still get through in `template/docs/bash-sandbox.md`.

## 5. REVIEW.md
URL: https://code.claude.com/docs/en/code-review-customize (raw)
> `REVIEW.md` is a file at your repository root that tailors Code Review to your repository.

> Code Review reads `REVIEW.md` from the pull request's base branch or from the default branch, never from the pull request's own changes.

Exclusions, lower severity and nit caps are honoured only when read from a protected default branch. The local `/code-review` command also follows the root file from v2.1.333. Catch: URL https://code.claude.com/docs/en/code-review says the hosted service is for "Team and Enterprise" plans. The owner is on Pro or Max (msg: "Pro or Max"), so hosted Code Review (Team and Enterprise only) is not available to them. S12-T1 relies only on the local `/code-review` command (v2.1.333 or later, "on any plan") and the code-reviewer agent.

## 6. Agent and skill descriptions load natively
URL: https://code.claude.com/docs/en/skills (summary) and https://code.claude.com/docs/en/sub-agents (summary)
> In a regular session, skill descriptions are loaded into context so Claude knows what's available, but full skill content only loads when invoked.
> Claude uses each subagent's description to decide when to delegate tasks.
Agents are found by scanning `.claude/agents/`. Neither page says CLAUDE.md must list them. Skills with `disable-model-invocation: true` do not load their description.

## 7. pull_request_target
URL: https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows (raw), and https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target (raw)
> This event runs in the context of the default branch of the base repository.
> the workflow, and any subsequent actions/checkout call that does not specify a ref, is taken from the base repository's default branch, not from the pull request. Because only trusted code from the default branch runs, it is safe to grant secrets and a read/write token.
> the job receives the base repository's GITHUB_TOKEN and access to repository and organization secrets.
`GITHUB_SHA` is the last commit on the default branch. Warning: "Running untrusted code on the `pull_request_target` trigger may lead to security vulnerabilities." `actions/checkout` has a built-in protection against checking out fork head refs; the opt-out is `allow-unsafe-pr-checkout: true`. The checkout guard does not cover a `git fetch` of head objects, so it is not a control for the S10-T4 design. Safety there comes from never checking out, running or sourcing PR content. A `permissions:` block sets every scope it does not list to none, so S10-T4 lists each scope the job needs (`contents: read`) and assumes no other access.

## 8. Branch protection and rulesets by plan; admin bypass
URL: https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches (raw)
> Protected branches are available in public repositories with GitHub Free and GitHub Free for organizations. Protected branches are also available in public and private repositories with GitHub Pro, GitHub Team, GitHub Enterprise Cloud, and GitHub Enterprise Server.
URL: https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets (raw)
> Rulesets are available in public repositories with GitHub Free and GitHub Free for organizations, and in public and private repositories with GitHub Pro, GitHub Team, and GitHub Enterprise Cloud.
Bypass (protected branches page, raw): "By default, the restrictions of a branch protection rule do not apply to people with admin permissions to the repository"; the setting "Do not allow bypassing the above settings" removes that. Rulesets: you can "allow certain users to bypass the rules in the ruleset" (summary). Price of Pro: unknown, not on these pages.

## 9. Actions billing, public repositories
URL: https://docs.github.com/en/billing/managing-billing-for-your-products/managing-billing-for-github-actions/about-billing-for-github-actions (summary of page, wording matches the plan)
> The use of standard GitHub-hosted runners is free: In public repositories
> Larger runners are billed for public repositories.
For private repositories (summary of the same page, not re-read raw):
> **Compute:** The calculated cost of eligible runner usage draws from your monthly included compute usage.
Private-repository figure per plan: unknown. Only page summaries were read for private repositories; a later one suggested dollar allowances, so re-read the page before relying on any number.

## Summary table
| Fact | Answer | Confidence | Relied on by |
|---|---|---|---|
| 1 CLAUDE_CODE_REMOTE | `"true"` in cloud, unset locally | quoted, and seen here | S12-T1, S13-T2 |
| 2 Stop hook | exit 2 blocks, stderr to Claude; `systemMessage` shown to user; `stop_hook_active` true when continuing; native cap 8 with no tool call between; `session_id` on stdin | quoted | S13-T2 |
| 3 Deny merge | lists combine; deny wins; `--settings` deny applies only when passed | quoted (not run) | S11-T1, S14-T1 |
| 4 Bash deny | `*` goes anywhere and spans spaces; a trailing ` *` matches the bare command only as the sole `*`; letter sets unknown; any subcommand matches; leading env vars skipped; `/bin/rm`, `bash -c`, `git -C . push` not matched | quoted; (b) unknown | S11-T1, S15-T2 |
| 5 REVIEW.md | root, from base or default branch; hosted service not available on the owner's plan; local /code-review only | quoted | S12-T1 |
| 6 Descriptions load | skill descriptions and agent descriptions load natively | quoted (summary) | S12-T1 |
| 7 pull_request_target | runs default-branch workflow, base token and secrets, checkout guard | quoted | S10-T4 |
| 8 Protection by plan | Free: public only; Pro and up: private too; admin bypass by default for classic rules | quoted; price unknown. "Pro" here means GitHub Pro, not the Claude plan | S10-T4, S10-T5, S14-T1 |
| 9 Actions billing | free for public, standard runners | quoted (summary) | S10-T4 |

## Settled and unknown points
- Nothing here blocks a later task. Hosted Code Review is settled: the owner is on Pro or Max, so S12-T1 uses local `/code-review` only.
- Pro price and private-repo Actions minutes: unknown, not blocking (docs only).
- Deny merge behaviour was read, not run (S11-T1 tests it on real files).
- Letter sets in a Bash rule: unknown, not blocking (S15-T2 lists push clusters one by one).
