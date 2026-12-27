# Proposal: bring main into a feature from a cloud session

Status: the owner answered D-1 to D-5 on 25/12/2026 (question cards). This is not an approved plan: no code until the item has its own approved plan. It changes no approved file.

## Intent

Let the owner finish closing a feature from a Claude Code cloud session, without a terminal of their own.

- The owner's words, 25/12/2026: "Hmm we need to be able to manage in the cloud sessions if possible."
- Affected: the owner first, then every project that installs Armature.
- Out of scope: merging anything into main, approving anything, and unattended runs.

Words used here:
- **main**: the shared, finished copy of the project. **Branch**: a separate copy where one feature is built.
- **Merge**: combine two copies. **Conflict**: both copies changed the same lines, so someone must choose.
- **Commit**: a saved step in the history. **Fetch**: download the latest history without changing any working file.
- **Hook**: a script that Claude Code runs by itself at set moments, for example before a command.
- **Plan gate**: the hook that refuses code edits until the owner's approval, kept in `docs/plan/APPROVED`, matches the plan.

## Problem

When two features close at about the same time, the second needs main merged into its own branch. The template denies the agent `git merge`. The stopgap is that the owner types `git merge --no-ff --no-commit origin/main` in their own terminal. A cloud session has no such terminal, so the new `close-feature` skill stops there.

`close-feature` is on another branch and was not read for this proposal. Its steps after the merge, as briefed: keep both sides of `docs/plan/` conflicts, remove `docs/plan/APPROVED` in the merge commit so the plan gate stays shut, commit, then close with a new yes from the owner.

## Why the rule exists

- Added 20/12/2026 (S11-T1). `docs/plan/security.md` records it at the boundary "agent session to merge on GitHub": it keeps an agent from merging work into main. No row discusses bringing main into a feature branch, which is the safer direction.
- It stops only the usual spelling. `template/docs/bash-sandbox.md` says the rules "stop the usual spelling, not a determined or injected agent". The owner accepted that gap on 20/12/2026.
- **`git pull` is not denied.** `git pull --no-rebase --no-ff --no-commit origin main` did exactly the same merge in a throwaway repo (git 2.43.0). No template rule matches it, going by the rule text; it was not tried in a live session. This gap is not in our documents yet.
- `git rebase`, `git cherry-pick` and `gh api` are not denied either.
- In a cloud thread inside a claude.ai project, the rule does not load at all (see option 2), so an agent there can already run `git merge`.
- The rule also blocks the way back: `git merge --abort` starts with the same words, and `git reset --hard` has its own deny.
- The real protection for main is a rule on GitHub. This repo has none in force now (see D-3).

## Options

| Option | Cloud | Local | Safety compared with today | What a confused or hostile agent could do with it | Effort | Installed projects | What the owner does |
|---|---|---|---|---|---|---|---|
| 1. Small checked script | yes in the trial | yes, with one sandbox limit | about the same: every deny stays | run it early: main lands uncommitted and the plan gate shuts | about 860 lines with tests (estimate) | arrives with the next upgrade | nothing extra |
| 1b. Option 1 as a skill the owner types | yes in the trial | yes | same as 1 | same as 1: the agent can still call the script itself | option 1 plus about 40 lines (estimate) | same as 1 | types `/merge-main` each time |
| 2. Narrower deny, or a hook that decides | yes, except project threads | yes | weaker: the deny must go | any merge the hook misreads, or every merge if the hook does not load | not estimated; the guard tests must change too | each must loosen its settings | accepts a looser rule |
| 3. GitHub's Update branch or web editor | yes, in a browser | yes | the merge is finished before `APPROVED` can be removed | call the same API through `gh api`, as it can today | none to build, some guide text | none | clicks, and edits conflicts by hand |
| 4. Owner types `!` | no (owner, 25/12/2026) | yes | same as the stopgap | nothing new | none | none | types the command |
| 5. Avoid the merge | partly | partly | same | nothing new | small for taking turns, larger for a new close order | guide text, or a changed skill | keeps the order |

### Notes

**1. Script.** Deny rules match the text Claude writes. The documentation says a rule "doesn't match the same program invoked in a different form" ([permissions](https://code.claude.com/docs/en/permissions)). The trial confirmed that the deny does not stop a script that runs `git merge` inside, and that Auto mode let it through (see Trial results).

**1b. Owner-typed skill.** `disable-model-invocation: true` is for "workflows you want to trigger manually with `/name`" ([skills](https://code.claude.com/docs/en/skills)). It stops Claude loading the skill by itself. It does not stop an agent running the script with Bash, so it is a reminder, not a lock. It is the fallback if the agent is ever refused.

**2. Rule or hook.**
- "Allow everything denied except origin/main" cannot be written: "An allow rule can't carve an exception out of a deny rule." ([permissions](https://code.claude.com/docs/en/permissions))
- A narrower deny would have to list every bad form of `git merge`, and that list has no end.
- A hook cannot open the deny: "Deny and ask rules are still evaluated regardless of what the hook returns." ([hooks](https://code.claude.com/docs/en/hooks)) So the deny must be removed first, and the hook becomes the only check.
- In project threads neither works: "In a cloud thread in a project, none of a repository's `.claude/settings.json` permission rules, hooks, or `env` apply" ([settings](https://code.claude.com/docs/en/settings)).
- `tests/harness_guard_test.sh` and `tests/autonomous_settings_test.sh` fail today if the rule is removed.

**3. GitHub.** The button appears "when there are no merge conflicts and the branch is behind the base branch" ([keeping in sync](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/proposing-changes-to-your-work-with-pull-requests/keeping-your-pull-request-in-sync-with-the-base-branch)). It is also switched off as a standing offer in this repo. The web editor handles "simple competing line change conflicts"; "For other conflicts, use the command line." ([web editor](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/addressing-merge-conflicts/resolving-a-merge-conflict-on-github)). The API works "by merging HEAD from the base branch" ([REST](https://docs.github.com/en/rest/pulls/pulls#update-a-pull-request-branch)). All three put a finished commit on the branch. The session must then `git pull --ff-only` and remove `APPROVED` in a later commit.

**4. `!`.** It runs commands "directly without going through Claude" ([interactive mode](https://code.claude.com/docs/en/interactive-mode)). It does not work in a cloud session (owner, 25/12/2026), so this option is ruled out there. On the owner's own computer it is only another way to do the stopgap. Whether deny rules apply to it is not stated: UNVERIFIED.

**5. Avoiding it.**
- Taking turns helps only if the second feature branches from main after the first has merged. Otherwise it still needs main.
- Closing after the merge, in its own pull request, avoids most of this. The owner chose closing before the merge (`second-feature-proposal.md`, D-2) so that main always matches the code.
- S50 already splits the plan, progress and harness-changes files. The root `APPROVED` holds one hash of the shared files, so two closes will still clash there.
- The cloud guide suggests: "open the session and ask Claude to rebase" ([cloud sessions](https://code.claude.com/docs/en/claude-code-on-the-web)). A rebase rewrites the branch and then needs a force push, which the template denies.

## Trial results (25/12/2026)

Run inside a cloud session's machine, in throwaway repos holding the template's permission rules, with Claude Code 2.1.358 started from the command line (`claude -p`). It was not run in the cloud app's own chat, where a refused command may show a prompt instead.

| Question | Result |
|---|---|
| Is the direct `git merge` still denied? | yes, in Auto and in Accept edits |
| Does the script run in Auto? | yes, in all 5 runs that started it with `bash`. A sixth run started the file directly, which failed because it was not marked executable |
| Does the script run in Accept edits? | not by itself: "This command requires approval". An allow rule in the repo's settings did not help (one run, cause unknown) |
| What fixes Accept edits? | one line in the skill's header, `allowed-tools`, naming that exact command. It ran (one run). It also ran in Auto (one run) |
| Does an owner-typed `/merge-main` work? | yes, when the skill tells Claude to run the script. No, when the skill runs it by itself before Claude reads the page: it failed in both modes |
| Is the cloud copy shallow? | yes. Fetching the rest of this repo's history took about 2 seconds in a test copy |
| Does fetching main work? | yes |

In one failed run Claude declined because it read the script as a way round the deny. So the skill must say that the owner approved this script as the one way to bring main in. Each result is from one to five runs, so T7's real cloud close is still needed.

## Recommendation: option 1

Build the script. Keep every deny rule. Taking turns stays as advice in the guide, because it makes conflicts rarer.

**This is a guard rail, not a fence.** A confused agent can already run `git pull` and get the same merge with no checks. The script gives the honest path a safe, tested shape. It does not stop a hostile agent.

### Where it lives

`template/.claude/skills/close-feature/merge-main.sh`, beside `close-check.sh`. In an installed project `Edit(/.claude/skills/**)` denies agents' edit tools there, and the pull request check fails on any change under `.claude/` until the owner merges it. A Bash command could still change the local copy, as with every harness file today. In project threads the edit deny does not load.

### What the caller can pass

Nothing, or exactly `--back-out`. Anything else is refused. There is no option for a branch, address or commit. The script always fetches `refs/heads/main` from `origin`, and it works on the project it is installed in, not on a folder named by the caller.

It clears git's own location variables (`GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE` and the like). One hole stays: an agent that changes where `origin` points can feed it other content. That agent could pull the same content today. The pull request on GitHub still shows it, because GitHub compares with the real main (inferred).

### Refusals, checked in this order, before anything changes

1. An unknown argument.
2. No git repository, or a detached HEAD (no branch checked out).
3. The branch is `main` or `master`.
4. The branch does not belong to an item. The script loads `item-dir.sh` and calls `item_resolve`. If the item is already archived by a first close, it calls the same file's `item_named` on `docs/plan/archive`. It never reads branch names its own way. A linked plan or archive folder is refused.
5. A merge, rebase, cherry-pick or revert is already open.
6. The working copy is not clean, untracked files included.
7. The branch has git's `mergeOptions` setting, which could quietly change how the merge is done.
8. The copy holds only part of the history (a shallow clone) and the rest cannot be fetched. Cloud copies start this way, so the script fetches the rest itself and refuses only if that fails.
9. The fetch fails, or `origin` has no `main`. An old local copy of main is never used instead.
10. The branch and main share no history.
11. On the owner's own computer only: main changes a file the local sandbox will not let git write, such as `.claude/settings.json`. The message says to use the owner's terminal. Cloud sessions skip this check, because they do not use that sandbox.

### What it does

1. Fetch main, and the rest of the history if the copy is shallow, without tags or submodules. Note its exact commit id. From here it uses that id, not the name, so a later fetch cannot swap it.
2. If the branch already holds that commit, stop: nothing to do.
3. Print the branch's current commit, as the way back.
4. Run `git merge --no-ff --no-commit` on that id. Git's local hooks, remembered conflict answers (`rerere`) and autostash are off.
5. Remove the root `docs/plan/APPROVED` from the merge, as part of the same step. The plan gate is then shut during conflict work, not only after the agent remembers to do it.
6. Print main's commit id, the number of conflicts and the next step. It prints no file names, commit messages or remote address: the first two are text from main, and an address can hold a token.

It never commits and never pushes.

| Exit | Meaning | State |
|---|---|---|
| 0 | merged, no conflicts, waiting for review | merge open, `APPROVED` removed |
| 1 | conflicts to resolve | merge open, `APPROVED` removed |
| 2 | refused, with one reason | working files and branch unchanged |
| 3 | already up to date | unchanged |
| 4 | something failed part-way | says what is open; the skill stops |

Exits 0 and 1 are given only after checking that a merge of that exact commit is open. Any other result from git is 4.

### Backing out

`merge-main.sh --back-out` runs `git merge --abort`, only when the open merge is a commit from origin's main as last fetched. It brings back `APPROVED` as it was. It throws away conflict work, so the skill asks the owner first. That yes is a written instruction, not something the script can check. If a file has edits made after it was staged, git refuses, and the script exits 4 and changes nothing. Both results were seen in a throwaway repo with `APPROVED` already removed (git 2.43.0).

### The owner's yes

One yes, at close, as now. The merge is not saved, can be backed out and leaves the plan gate shut. A second yes comes only before backing out.

### Conflicts

- `docs/plan/`: keep both sides, then fold the feature's changes in again. Never pick a side of the `APPROVED` conflict.
- Code: take main's version of each conflicted file, then restore the feature's lines in a reviewed fix task. `git checkout --theirs -- <file>` works in git and matches no deny rule; `git restore --theirs` is denied.
- That fix task needs an open plan gate, and the merge shuts it. `close-feature` must say when the owner re-approves for the fix, and that the feature is not archived before the fix is done. Check this when its branch lands.

### What still needs the owner's terminal

- Undoing the merge after it is committed.
- On the owner's own computer, a merge refused at check 11. The documentation says a sandboxed command's writes to some configuration files "can fail" ([sandbox](https://code.claude.com/docs/en/sandbox-reference)). Cloud sessions do not use that sandbox.
- A project whose main branch has another name.

## Acceptance criteria

- AC-1: On an item branch with a clean copy, the script fetches main and leaves an uncommitted merge of exactly that commit. It makes no commit and no push.
- AC-2: Each refusal above exits 2, gives one reason and leaves the branch, index and working files unchanged.
- AC-3: No argument, setting for git's location, or stale local copy of main changes which commit is merged. A failed fetch never falls back.
- AC-4: The branch is matched only through `item-dir.sh`, for a live item and for one already archived.
- AC-5: After exit 0 or 1, `docs/plan/APPROVED` is absent from the working copy and the index, and the plan gate refuses a code edit.
- AC-6: Exit codes match the table. A git failure is never reported as 0, 1 or 3.
- AC-7: No git hook from the project runs. Output holds no remote address and no text taken from main.
- AC-8: `--back-out` restores the state before the merge, `APPROVED` included. It refuses any other open merge.
- AC-9: `close-feature` uses the script, handles every exit code and stops if the command is refused. It never tries another spelling.
- AC-10: The guides explain the script, name the `git pull` gap and say what needs the owner's terminal.
- AC-11: Unattended runs cannot run the script. No existing deny rule is removed or narrowed.
- AC-12: Two features closing together finish in the scripted test, and once in a real cloud session.

## Tasks

One item, `FEAT-cloud-merge`, on its own branch. It is a script with no app, so there is no walking skeleton. Line counts are estimates and include tests.

| Task | Name | AC | Files | Lines (estimate) | Properties |
|---|---|---|---|---|---|
| T1 | Cloud trial | none: enables the rest | done 25/12/2026, see Trial results | 0 | n/a |
| T2 | Merge script | AC-1 to AC-7 | new `merge-main.sh`, new `tests/merge_main_test.sh`, `tests/run-all.sh` | 380 | for generated repo states, the commit id never moves, exit 2 or 3 changes nothing, and exit 0 or 1 means that exact merge is open with no `APPROVED` |
| T3 | Back out | AC-8 | the same script and test | 140 | for generated conflicts, merge then back out gives the starting state |
| T4 | Skill and guides | AC-9, AC-10 | `template/.claude/skills/close-feature/SKILL.md` (with the `allowed-tools` line and the owner-approved wording), `template/docs/{parallel-items,bash-sandbox}.md`, `tests/template_test.sh` | 130 | n/a: prose with static checks |
| T5 | Unattended stays shut | AC-11 | `capabilities/autonomous/settings.unattended.json` (an extra deny), `tests/autonomous_settings_test.sh` | 30 | n/a: static list |
| T6 | Two features, one merge | AC-5, AC-12 | `tests/two_features_test.sh` | 120 | n/a: one scripted scenario |
| T7 | Upgrade and one real cloud close **[owner]** | AC-12 | root `.claude/` through `install.sh --upgrade`, `docs/evals.md` | 20 | n/a |

Every task that changes the harness adds its row to `docs/harness-changes/FEAT-cloud-merge.md`, the per-item file from S50-T3.

T5 is a second lock. Unattended runs already refuse any command not on their allow list, have no network and cannot write to `.claude`.

**Order.** S50 (one folder per feature) lands first, then `close-feature` (P2-T1 to P2-T3), then this. T1 is done.

**Until it is built:** use the owner's terminal. In a cloud-only case, use GitHub's button or web editor where it is offered.

## Security

| Threat | Handling |
|---|---|
| Spoofing: `origin` points somewhere else | the source name is fixed and the exact commit id is printed to compare with GitHub. Not prevented; wrong content shows in the pull request |
| Tampering: a hostile change is already on main | the script trusts main, as every new branch does. The fence is owner review plus a GitHub rule, which is missing here (D-3) |
| Tampering: main is stale | a fresh fetch every time, and no fallback. Main can move again before the pull request merges; then the close check and the merge are repeated |
| Tampering: main brings new hooks, settings or skills into the session | same trust as opening a new session on main. Local git hooks are off during the merge. Git reads a merge driver's command only from `.git/config`, so main cannot supply one ([gitattributes](https://git-scm.com/docs/gitattributes)) |
| Elevation: text in main tells the agent what to do (prompt injection) | the script prints no text from main, and the skill treats conflict text as data. Not prevented once the agent reads the files. The owner's yes and the reviews are the check |
| Denial of service: an agent runs it at the wrong time | item branches only, clean copy only, no commit. The cost is a shut plan gate until it is backed out |
| Elevation: `APPROVED` survives the merge and opens code edits | the script removes it and checks it is gone. Failure is exit 4. The gate also refuses a marker that does not match the shared files |
| Elevation: a Bash command edits code while the gate is shut | not prevented: the gate covers edit tools only, as today |
| Repudiation: nobody knows what was merged | a real merge commit names main's exact commit. The size check skips merge commits, so reviewers must read the conflict choices |
| Information disclosure: a token in the remote address | the address is never printed, and fetch errors are reported without git's raw text |
| Elevation: project threads, where settings and hooks do not load | the script's own checks still run. The denies and plan gate do not, so removing `APPROVED` protects nothing there. The guide says to close features in a session opened on this one repository |
| Elevation: unattended runs | stay denied (AC-11) |

## Cost and deployment

No paid service and no new package. Agent token cost: unknown. Not deployed; installed projects get it when they upgrade.

## Not adopted

| Idea | Why |
|---|---|
| Removing or narrowing the `git merge` deny | loosens every installed project, and gives nothing in project threads |
| A script that takes a branch name | that is `git merge` with another name |
| Committing inside the script | removes the pause for conflicts and review |
| Rebase | needs a force push |
| Choosing one side of conflicts automatically | loses a feature's work without anyone seeing it |
| Update branch as the normal path | not offered when there are conflicts, and two closes will usually have one |

## Owner decisions (25/12/2026)

The owner took the recommendation on D-1, D-2, D-4 and D-5. On D-3 the owner chose "Yes, later", so main has no GitHub rule until then.

1. **D-1, which option?** Recommended: option 1, the checked script, starting with the T1 trial (done, it works). Fallback: 1b, then option 3.
2. **D-2, deny `git pull` as well?** Recommended: no, list it as a known gap in `bash-sandbox.md`. A deny would break normal pulls. It would also block `git pull --ff-only`, the safe form that only moves forward and never merges, because a deny rule cannot have exceptions. With `git merge` also denied, a session would lose the usual ways to catch up with its own branch. Other spellings would still get through.
3. **D-3, turn on the GitHub rule for main?** **Decided: yes, later.** Recommended was: now. Read from GitHub on 25/12/2026: the ruleset `bc-guides-factories-rules` is active but covers no branch, so main has no rule. Only you can fix it: GitHub, Settings, Rules, Rulesets, open it, add the default branch as target. That alone stops only deletion and force pushes. To stop direct pushes, also turn on "Require a pull request before merging" and the required checks. `template/docs/security-checks.md` has the steps, but this repo has no `check` job: name `bash`, `fsm` and `suites (1)` to `suites (5)` instead (`fsm` is already asked for in `deferred.md`, S14-fix2-sec-2).
4. **D-4, is your yes needed before the merge, or only at close?** Recommended: only at close, plus a yes before backing out. The merge is not saved and leaves the plan gate shut. Asking before as well adds a stop each time, and the script could not check that you said it.
5. **D-5, when?** Recommended: the T1 trial now (done), and the build straight after `close-feature` lands.
