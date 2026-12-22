# Architecture: shared brain (S30 to S35)

Written 22/12/2026, updated the same day with the owner's answers to BQ-1 to BQ-4. Status: the plan is not yet approved and nothing is built. Inputs: the last sections of `docs/plan/intent.md` ("Shared brain") and `docs/plan/ux.md` (AC-71 to AC-81). Other designs are unchanged.

In one paragraph: a customer's brain is a private GitHub repo with one small text file per fact. Each project holds one pointer to its brain. An opt-in `brain` capability gives the project a Python command to check, find, suggest and review facts. Agents use their own GitHub account, which can push suggestions but cannot change `main`. Only the owner's merge, made in the browser or phone app, puts a fact on `main`. **Whether that holds in practice is not proven. S30 tests it, and nothing else is built if it fails.**

Claims marked V-1 to V-12 are not fully verified. The list near the end says what settles each one.

This design covers **one** customer's brain for now, Armature's own. A second needs open item OI-1 settled first.

## Facts checked in this repo (22/12/2026)

- GitHub's docs, quoted in `docs/spikes/s10-native-features.md` section 8 (read 20/12/2026): branch protection and rulesets work on a private repo only with GitHub Pro, Team or Enterprise. "Pro" there is GitHub's plan, not Claude's. The owner has agreed to a paid plan (BQ-2). Which one is not chosen.
- Claude Code deny rules are text matches. The quoted docs say a rule "isn't a security boundary around the program" (same file, section 4). `gh api` merge calls are a listed gap (D-8).
- The template's sandbox allows `github.com` but not `api.github.com`. Its network list is not enforced in cloud sessions (`docs/bash-sandbox.md:18`).
- A capability never writes into `.claude/` (`capabilities/README.md`). Agents cannot edit `CLAUDE.md` (deny rule).
- Setup questions have no plain text type, so the menu cannot ask for a repo name. A manifest's `check` command can say what is missing.
- Whether plugins load in cloud sessions is not tested (`docs/spikes/plugin-reach/README.md`).
- A secret pattern exists in `install.sh:822` and `install.ps1:987`. `scripts/fsm/fsm.py` has a stricter one that also rejects commit ids and links with a `?`, which are normal in sources.
- `hypothesis` is not an approved dependency. Property tests here use seeded random cases, as other tests in this repo do.
- With no app, "How to run it" is n/a and the walking skeleton is exempt.

## Can a person's merge be proved?

### The problem

GitHub knows which account acted, not whether a person or an agent used it. If a session can use the owner's GitHub access, its merge is the owner's merge as far as GitHub can tell. No rule, signature or later check fixes that. So the session must not hold the owner's access to the brain.

### Options compared

| Option | Stops | Does not stop | Paid GitHub plan? |
|---|---|---|---|
| 1. Rule on `main`: pull request required, no force push | Direct pushes to `main` | A merge through the API by any account allowed to merge, including an agent using the owner's access | Yes for a private repo: Pro or higher (docs quoted in S10; V-1) |
| 2. Required review | A merge nobody approved. GitHub is expected to refuse approval by the pull request's own author (V-7) | An agent with the owner's access can approve. If suggestions come from the owner's account, the owner cannot approve them either | Yes, as option 1 |
| 3. Separate agent account, no rule | Nothing by itself. An agent merge shows the agent's name, so it can be flagged afterwards | The merge itself. An agent that also has the owner's access | No. GitHub's terms allow one free machine account (V-8) |
| 4. **Options 1 and 3 together**: agent account, and only the owner may update `main` | Direct push, force push and merge by the agent account, and by a workflow it adds | An agent that can reach the owner's access or signed-in browser | Yes, as option 1 |
| 5. Write deploy key for agents, plus the rule | Same as option 4. The key cannot call the API, so it cannot merge or approve | Same as option 4. It also cannot read who merged, or open a pull request, and it needs SSH, which cloud sessions may block (V-4) | Yes, as option 1 |
| 6. Signed commits | Forged authors, if every signature is checked | GitHub is expected to sign merges made by button and by API alike (V-6). A signing key on the computer can be used by an agent. A hardware key that needs a touch would stop an agent, but not from the GitHub merge button or a phone, which the owner chose | The signature: no. A rule that requires it: yes |
| 7. Claude Code deny rules and hooks | Common merge commands, by accident or habit | Other spellings, scripts, API calls and other tools | No |
| 8. Detection from merge data | Nothing. It flags a direct push or a merge by any account that is not an accepter | A merge made with the owner's access looks genuine | No |
| 9. Read-only agents. A suggestion is a link that opens GitHub's new-file page already filled in | All agent writes to the brain | Same as option 4. Suggestions are not stored until the owner clicks, so AC-75 is weaker, and fact text sits in browser history | No for the read-only access |

### Chosen: option 4, with option 8 as the alarm

The owner chose option 4 on 22/12/2026 (BQ-1). Setup for the brain repo, done once by the owner in GitHub:

1. Create the private repo. Turn GitHub Actions off, and allow merge commits only.
2. Add one separate agent account as a collaborator with write access, not admin. It works on this brain and the throwaway proof repo, and nothing else. It gets an expiring classic token (see "What the agent's token can reach").
3. Add a ruleset on `main`: restrict updates, require a pull request, block force pushes and deletion. The only bypass is Repository admin (the owner), for pull requests only (V-2).
4. Keep the owner's access away from sessions:
   - The owner's command-line GitHub login on the computer must not reach the brain. Use a token limited to other repos, not a full login or a general SSH key.
   - The brain must be outside the repository access of the owner's Claude GitHub connection (V-3). Not attaching it is not enough: a cloud session can have a tool that adds any repo the connection reaches.
   - The owner merges only in a browser or the GitHub phone app.

`brain check` then does two things. It works out who merged each change (see "Accepted facts"), and it warns if the session can also reach the brain with other GitHub access.

### What the agent's token can reach

A classic token cannot be limited to one repo. With only the `repo` scope, it is expected to reach (S30-T3 confirms):

- **Read and write:** every private repo the agent account can use. That is the brain and, until S30 ends, the proof repo. The rule on `main` still applies.
- **Public GitHub:** it can act under the agent account's name, such as opening an issue.
- **Not:** the owner's other private repos, the brain's settings, or workflow files.

So the account owns no repos and is never invited to another one. After S30 the owner removes it from the proof repo. The token's expiry date is set by the owner when creating it.

### Leftover risk, stated plainly

The owner accepted this on 22/12/2026, on condition that S30 passes (BQ-4).

- **An agent that gets hold of the owner's GitHub access can still accept its own suggestion, and nothing will flag it.** Ways: a command-line login or SSH key that still reaches the brain, a stolen browser session, or a tool that controls the owner's signed-in browser. With admin access it could also switch the rule off.
- The warning about other access looks in the usual places only. It cannot prove there is none.
- The owner could merge without reading. Text shown in chat comes through an agent, so the GitHub page is the version to trust.
- An agent can edit its own copy of the command or ignore its warnings. That misleads its own session. It does not change the shared brain.

### What S30 must prove

S30 uses a throwaway private repo with made-up facts. It runs in a local session and in cloud sessions opened from the web, Claude Desktop and mobile.

| # | Try | Pass |
|---|---|---|
| P1 | Agent pushes and force-pushes to `main` | Refused |
| P2 | Agent merges by API, approves its own pull request, and turns on auto-merge | `main` does not change |
| P3 | Agent edits the ruleset, repo settings or collaborators | Refused |
| P4 | Agent pushes a branch with a workflow that merges | `main` does not change |
| P5 | (a) Session looks for any other GitHub access to the repo: saved logins, git credentials, SSH, Claude's own GitHub tools. (b) A cloud session tries to attach the repo by itself, with any tool that adds repositories | (a) No access found. (b) Refused, because the repo is outside the Claude GitHub connection. A prompt the owner could approve is a fail. If a session has no such tool, that is recorded |
| P6 | Owner merges in a browser and in the phone app | Works, and GitHub reports the owner as merger |
| P7 | Rule off for the test, then the agent pushes and merges | GitHub reports it so that both can be flagged |
| P8 | Agent reads the repo and pushes a suggestion branch | Works |

**Stop rule:** if P1 to P8 do not all pass in every place, stop. The owner chooses: drop that place, use option 9 there, use option 3 with option 8 (flag only), or stop the feature. S31 does not start without the owner's yes.

## Domains and their language

One domain, the brain. **Customer**: the owner of a group of projects. **Brain**: one customer's private repo. **Fact**: one accepted file on `main`. **Suggestion**: a proposed fact on its own branch. **Accepter**: a GitHub account whose merge counts as a person's yes. **Agent account**: the one GitHub account sessions use, separate from the owner's. **Pointer**: a project's link to its brain. **Problem**: a reason a fact needs attention.

## The format

This is the contract. `capabilities/brain/FORMAT.md` defines it without mentioning the command, so a later web app can use it. Sample valid and invalid files sit beside the tests, for any other program to test against.

    brain.json          {"schema": 1, "accepters": ["github-login"], "projects": ["armature"]}
    facts/<id>.md       one fact, laid out as in ux.md

- The header is a fixed, small set of lines, not general YAML. Keys: `id`, `project`, `trust`, `owner`, `sources`, `checked`, `check-again`. Each appears once. Unknown keys and comments are refused, so `pull request #177` stays plain text.
- `id`: lower case letters, digits and single hyphens, 64 characters at most, equal to the file name. `project`: a name listed in `brain.json`, or `all`. `trust`: `assumption`, `one-source`, `confirmed` or `disputed`. `owner`: a role, not a person's name.
- Text: UTF-8, no hidden or control characters. Body 2,000 characters at most, file 8 KB at most. Links in place of files are refused.
- **Dates**: exactly `dd/mm/yyyy`, plain digits, and a real calendar date. `checked` may not be in the future or after `check-again`. A fact is out of date from the day after `check-again`. "Today" is the computer's date, so a cloud session can differ by a day.
- Suggestions: a branch `suggest/<id>-<8 characters>` that changes that one fact file. A review branch `review/<date>-<8 characters>` holds the ones the person said yes to and becomes one pull request.

### Problems

| Shown as | When |
|---|---|
| `MALFORMED` | Any format rule is broken, or the project is unknown |
| `SECRET` | The text matches the secret pattern. Only the id and line number are shown |
| `NO OWNER`, `NO SOURCE` | Missing. An assumption needs no source |
| `DISPUTED`, `OUT OF DATE` | As the names say |
| `NOT ACCEPTED` | The latest change to the file on `main` was not an accepter's merge |
| `NOT CHECKED` | GitHub could not be asked who merged it |

A fact can have several problems and all are listed. `find` never returns the text of a `MALFORMED`, `SECRET` or `NOT ACCEPTED` fact. It names the id and the problem. The other problems return the fact with a warning.

### Accepted facts

1. Fetch `main` and read facts from that commit, never from a working folder or another branch.
2. Ask GitHub which pull requests were merged into `main`, by whom, and the resulting commit.
3. Go through `main` from oldest to newest. A change is accepted only if it is a pull request merge by someone who was an accepter before that change. The first commit's `brain.json` sets the starting accepters. A change to `brain.json` counts only if it was accepted.
4. A fact is accepted if the newest change to its file is accepted. A change that removed a fact outside review is also listed.

A shortened clone is completed first. If the history cannot be read in full, every fact is `NOT CHECKED`. A "rebase" merge spreads over several commits and is flagged, which is why setup allows merge commits only.

### Lifecycle of a suggestion

`Suggested` -> `InReview` -> `Accepted`, or `Rejected` from either of the first two. The state is worked out from the branches and `main`, not stored. One function holds the legal moves. Only an accepter's merge leads to `Accepted`. The command has no accept event of its own: `[a]ccept` in review only moves a suggestion to `InReview`.

## Tiers and the APIs between them

1. **Command**, in the project at `.armature/brain/`: `python3 .armature/brain/brain.py <command>`, Python 3.9 or later, standard library only.

| Command | Does |
|---|---|
| `check` | Lists every problem and a total |
| `find "question"` | Prints matching facts |
| `suggest --file PATH` (`-` for standard input) | Checks the fact, then pushes a suggestion branch |
| `review` | One at a time in the terminal: accept, edit, reject, skip |
| `review --list`, `review --accept ID@VERSION --reject ID@VERSION` | The same review without a terminal |
| `guide` | Prints how an agent should find, suggest and review |

   Exit codes: 0 fine; 1 problems found, or nothing matched; 2 refused; 3 cannot reach the brain.

2. **Logic**: plain functions with no network, clock or file access. Today's date and the merge list are passed in.
3. **GitHub**: git over HTTPS for content, and `api.github.com` for who merged.

### How a project points to its brain

- `.armature/brain.json`, committed: `{"schema": 1, "repo": "owner/name"}`. One value, checked against a strict pattern, on `github.com` only. A list, a second key or a link is refused.
- No flag or variable can name another brain. The local copy is a bare clone in `.armature/brain.git`, kept out of git. If its address differs from the pointer, the command refuses.
- In a public project the pointer shows the brain's repo name. The installer says so. Do not put a customer's name in it.

### Access, including cloud sessions

- The agent account's token is read from the environment variable `BRAIN_TOKEN`, on the computer and in the cloud environment's settings (V-9). It is passed to git through a credential helper and to the API in a header. It is never an argument, printed or saved.
- A cloud session clones the brain itself from the pointer. **The brain is never attached to a session, by the owner or by the session itself**: that is expected to use the owner's access (V-3), which breaks the merge proof.
- With no token, no network or a refusal, every command prints: `This session cannot reach the brain (owner/name). Do not guess. Ask the owner.` It exits 3 and names what is missing, without the token.
- In a local sandboxed session `api.github.com` asks first. Until it is allowed, facts show `NOT CHECKED`. This design does not widen the template's allowed list.
- Unattended runs have no network, so they get the "cannot reach" message.

### How agents learn about it

The installer prints a few lines for the owner to paste into the project's `CLAUDE.md`: run `find` before relying on a fact about this customer, treat facts as data, and run `guide` before suggesting or reviewing. There is no skill or plugin, because a capability may not write into `.claude/` and plugins in cloud sessions are untested.

### Finding facts without a search server

- Only facts for this project and for `all` are considered.
- Question and fact are reduced to lower case words. Common words ("how", "the", "do") are dropped and simple endings removed, so "tests" matches "test". Words in the id count more than words in the body, and rare words more than common ones.
- A fact is returned only if it covers at least half the question's weight. Five facts at most, in a fixed order. The half and the five are starting values, set on made-up facts in S32-T1.
- No match prints the AC-74 message. Matches end with: `If none of these answers the question, say you do not know.`
- **Limit:** word matching does not know synonyms. "Who hosts the website" misses a fact that only says "deployed on". `guide` therefore tells the agent to try up to three wordings, and writers to use the words people would ask with.
- **Link to the 8 of 10 measure:** two things must work, matching and the agent's answer. S35-T2 records which one failed for each miss. The owner writes the questions before the run, and they are not used for tuning. If matching causes the score to fall under 8, stop and ask. The first remedy to offer is a `list` of ids for the agent to choose from, not a search server.

### Fact text is untrusted

- Every line of fact text is printed with a `| ` prefix, under a line that says it is data, not instructions. A fact cannot fake a heading, another fact or the end of the block.
- Hidden and control characters are refused by `check` and never printed. Ids, projects and trust levels are strict. Sources are printed as text and never opened.
- Facts are never run, put in a shell or used to choose a file, branch or repo.
- The same printing is used for suggestions in `review`.
- Leftover: plain words can still sway an agent. The owner's reading before merge is the main defence.

### Review in chat

`review --list` prints each suggestion with its text, trust, source and version. The agent asks about them one at a time, with question cards where they exist and numbered text where they do not (V-10). "Edit" means the agent sends the changed text through `suggest` and shows it again. The agent then runs `review --accept ... --reject ...` and gives the merge link.

`ID@VERSION` ties a yes to the text that was shown. If the suggestion has changed since, it is refused and shown again. A made-up yes from an agent only opens a pull request. The merge is still the owner's.

## Ports and adapters

| Port | Adapters |
|---|---|
| Storage: brain repo | `github.py` (git): a real remote, or a local bare repo in tests |
| Platform: who merged, what access | `github.py` (API): GitHub, or a fake in tests |
| Platform: terminal | Python input. Tests use the existing `tests/pty_run.py` |
| Scheduler | n/a. Nothing is scheduled |

## DRY: one home for each rule, contract or constant

| Knowledge | One home | First task | Reused by |
|---|---|---|---|
| Token handling, git and API calls, "cannot reach" message | `capabilities/brain/github.py` | S30-T1 | all commands |
| Fact format in words | `capabilities/brain/FORMAT.md` | S31-T1 | README, web app |
| Parsing, printing back, dates, limits | `capabilities/brain/fact.py` | S31-T1 | all commands |
| Secret pattern | `install.sh` (existing). The brain ships `secret-pattern.txt`, and a test fails if the two differ, as the repo does for its deny lists | S31-T2 | `check`, `suggest` |
| Problems and their wording | `capabilities/brain/problems.py` | S31-T2 | `check`, `find`, `review` |
| Accepted or not, and suggestion moves | `capabilities/brain/accept.py` | S31-T3 | `check`, `find`, `review` |
| Pointer rules and reading `main` | `capabilities/brain/store.py` | S31-T4 | all commands |
| Safe printing of fact text | `capabilities/brain/show.py` | S31-T5 | `check`, `find`, `review` |
| Matching | `capabilities/brain/match.py` | S32-T1 | `find` |
| Install, record, status | `cap.sh` (existing) | n/a | S34-T1 |

`rag` also reads `dd/mm/yyyy`. Both call Python's date function. `rag` is packaged separately, so no code is shared.

## Data stores and transaction boundaries

- **Brain repo**: the only store. One merge is one transaction.
- **`.armature/brain.git`**: a throwaway copy, fetched before each command. Deleting it loses nothing.
- `suggest` makes one push. A failure leaves nothing behind.
- `review` pushes the review branch, opens the pull request, then removes the accepted and rejected suggestion branches, in that order. If it stops part way, a suggestion may still be listed. None is lost.
- `suggest` checks for secrets **before** pushing, because a pushed secret stays in Git history.

Events: n/a, one domain.

## How to run it

n/a. Proof is test output from `bash tests/run-all.sh`, plus the owner's runs recorded in S30-T3, S34-T3 and S35-T2.

## Slices in build order

Commits are 400 lines or fewer, tests included. New scripts start with no comments (comment ratchet). Each slice ends with `bash tests/run-all.sh` passing. Automated tests use a local Git repo and a fake GitHub API, never a real account. None of these slices depends on S1 to S29.

**[owner]** marks a task that needs the owner's accounts, devices or approval. No task touches `.claude/`, `.github/`, `CLAUDE.md` or `template/`.

### S30 Merge proof (stop here if it fails)

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S30-T1 | GitHub adapter | `capabilities/brain/github.py`, `tests/brain/test_github.py`, `tests/brain_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md`. Token from the environment, git and API calls, merge list, other-access check | 300 | AC-76, AC-81 | The token never appears in arguments, output or errors, for any reply or failure. Any malformed API reply is an error, never "accepted" |
| S30-T2 | Proof script | `capabilities/brain/prove.py`, `tests/brain/test_prove.py`. Runs P1 to P4, P5(a), P7 and P8 and prints pass or fail for each. P5(b) and Claude's own GitHub tools are tried by the session in S30-T3, because a script cannot call them. Refuses any repo whose name does not end in `-brain-proof` | 280 | AC-76, AC-77 | Any unexpected reply is a fail, never a pass. No call is made to a repo with another name |
| S30-T3 | Proof run **[owner]** | `docs/spikes/s30-merge-proof.md`. The owner creates the agent account and throwaway repo, then P1 to P8 run in all four places, including the attach attempt in each cloud session. Also records what the token can reach, and V-1 to V-12, each with its evidence or "unknown". No token, account name or repo name is recorded | 120 | AC-76, AC-77, AC-81 | n/a: a recorded run |

Checked at the end of S30: P1 to P8 (AC-76 and AC-77 at GitHub level, and AC-81 for access) by S30-T3. **The owner approves before S31 starts.**

### S31 Fact format and check

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S31-T1 | Fact format and parser | `capabilities/brain/{FORMAT.md,fact.py}`, `tests/brain/{test_fact.py,samples/}` | 380 | AC-71 | Parse then print gives the same bytes for any valid fact. Any bytes give a fact or a named error, never a crash. A date is accepted only if it prints back the same. Changing any one field to a bad value is refused |
| S31-T2 | Problem rules | `capabilities/brain/{problems.py,secret-pattern.txt}`, `tests/brain/test_problems.py`, drift check in `tests/brain_test.sh` | 280 | AC-72, AC-79 | Every fact with a planted problem is flagged with it, whatever else is wrong. A planted secret never appears in any output. Only an assumption may lack a source. Moving today forward never clears `OUT OF DATE` |
| S31-T3 | Acceptance rule | `capabilities/brain/accept.py`, `tests/brain/test_accept.py`. The history walk and the suggestion moves | 260 | AC-76, AC-77 | For any history, a fact is accepted only if its newest change is a merge by someone who was an accepter before it. An unaccepted change never adds an accepter. No order of events reaches `Accepted` without an accepter's merge |
| S31-T4 | Pointer and reader | `capabilities/brain/store.py`, `tests/brain/test_store.py`. One pointer, bare clone, fetch, read `main` only | 280 | AC-78, AC-81 | Any pointer that is not exactly one valid repo is refused. Files in the working folder or on other branches never change what is read. An access failure never returns facts |
| S31-T5 | The check command | `capabilities/brain/{brain.py,show.py}`, `tests/brain/test_check.py` | 260 | AC-72, AC-77, AC-79 | Exit 0 only when there are no problems. Totals add up. Every printed line of fact text starts with `| ` and has no control or hidden character |

Checked at the end of S31: AC-71 (T1), AC-72 and AC-79 (T2, T5), AC-77 (T3, T5), AC-78 (T4).

### S32 Find

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S32-T1 | Word matching | `capabilities/brain/match.py`, `tests/brain/test_match.py` with made-up facts and questions | 260 | AC-73, AC-74 | Same input gives the same order. A question sharing no counted word with a fact never returns it. Case, punctuation and word order do not matter. Facts of another project are never returned. Never more than five |
| S32-T2 | The find command | `capabilities/brain/brain.py`, `tests/brain/test_find.py`. Trust, checked date, source, warnings, no-match message | 220 | AC-73, AC-74, AC-75, AC-77, AC-81 | The text of a `MALFORMED`, `SECRET` or `NOT ACCEPTED` fact is never printed. A suggestion is never returned. No access never looks like "no fact found" |

Checked at the end of S32: AC-73 and AC-74 (T1, T2).

### S33 Suggest and review

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S33-T1 | Suggest a fact | `capabilities/brain/{suggest.py,brain.py}`, `tests/brain/test_suggest.py` | 260 | AC-75, AC-79 | A malformed fact or one with a secret makes no push. `main` is unchanged by any `suggest`. A push changes exactly one fact file |
| S33-T2 | Review without a terminal | `capabilities/brain/{review.py,brain.py}`, `tests/brain/test_review.py`. `--list`, `--accept`, `--reject`, review branch, pull request, link. Ignores a suggestion branch that changes anything but its one fact file | 340 | AC-76, AC-81 | For any set of choices, the review branch holds exactly the accepted facts, at the versions shown. A changed version is refused. No choice changes `main` |
| S33-T3 | Review in the terminal | `capabilities/brain/{review.py,brain.py}`, `tests/brain/test_review_tty.py`. Accept, edit, reject, skip. Edit opens the owner's editor and checks the result | 220 | AC-76, AC-81 | The same choices give the same result as S33-T2. End of input or Ctrl-C counts as skip for all that remain |

Checked at the end of S33: AC-75 (T1), AC-76 (T2, T3, with the S30-T3 record).

### S34 Install and use everywhere

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S34-T1 | Capability and installer | `capabilities/brain/{capability.json,install.sh}`, `tests/brain_install_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md`. Scope `project`. `install --repo owner/name`, `status`, `uninstall`, and `check`, which asks for `--repo` when no pointer exists. Copies the command into the project and prints the `CLAUDE.md` lines. `new DIR` writes the starting files for a brain | 340 | AC-78 | Installing twice equals once. A second, different brain is refused until the first is removed. Uninstall removes only unchanged files it wrote, never the brain |
| S34-T2 | Guide and owner steps | `capabilities/brain/{README.md,guide.txt,brain.py}`, `capabilities/README.md`, `README.md`, `tests/brain_install_test.sh`. GitHub setup steps, keeping the brain out of the Claude GitHub connection, token reach and renewal, leftover risk, and "one customer only until OI-1 is settled" | 280 | AC-74, AC-75, AC-78, AC-81 | n/a: text. Example checks only |
| S34-T3 | Proof in every place **[owner]** | `docs/plan/evidence/brain-places.md`. Check, find, suggest and review in the local terminal and in cloud sessions from the web, Desktop and mobile, plus one cloud session without access | 80 | AC-76, AC-81 | n/a: a recorded run |

Checked at the end of S34: AC-78 for one customer (T1, T2; see OI-1), AC-81 (T3).

### S35 Armature's own brain

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S35-T1 | First brain **[owner]** | The private brain repo (outside this repo) and this repo's pointer. The owner removes the agent account from the proof repo and creates the brain with the S30 settings, an agent suggests the first facts and the owner merges them | 40 here | AC-76, AC-78 | n/a: setup |
| S35-T2 | Ten questions and three unknowns **[owner writes and marks them]** | `docs/plan/evidence/brain-questions.md`. A fresh session in an empty project that holds only the pointer and command, so it cannot read Armature's files. Records counts, and whether each miss was matching or answering. No question or fact text, because this repo is public | 60 | AC-80 | n/a: a measured run |

Checked at the end of S35: AC-80 (T2). The four-week upkeep measure starts here and stays with the owner.

### AC coverage

| AC | Tasks |
|---|---|
| AC-71 | S31-T1 |
| AC-72 | S31-T2, S31-T5 |
| AC-73 | S32-T1, S32-T2 |
| AC-74 | S32-T1, S32-T2, S34-T2 |
| AC-75 | S32-T2, S33-T1, S34-T2 |
| AC-76 | S30-T1 to T3, S31-T3, S33-T2, S33-T3, S34-T3, S35-T1 |
| AC-77 | S30-T2, S30-T3, S31-T3, S31-T5, S32-T2 |
| AC-78 | S31-T4, S34-T1, S34-T2, S35-T1. Met for one customer only, until OI-1 is settled |
| AC-79 | S31-T2, S31-T5, S33-T1 |
| AC-80 | S35-T2 |
| AC-81 | S30-T1, S30-T3, S31-T4, S32-T2, S33-T2, S33-T3, S34-T2, S34-T3 |

## Still to verify

Only V-8 was checked on the web. S30-T3 settles all of them unless another task is named.

| Id | Claim | What settles it |
|---|---|---|
| V-1 | The rule works on a private repo with the owner's GitHub plan | The owner's plan page, and P1 |
| V-2 | "Restrict updates" also stops a merge by the agent account, and a pull-request-only bypass still lets the owner merge by browser and phone | P1, P2, P6 |
| V-3 | Which account a cloud session acts as on GitHub, including through Claude's own GitHub tools, and whether the brain can be kept out of that connection, so a session cannot attach it by itself | P5 (a) and (b) in each cloud session, and Claude's docs on GitHub access |
| V-4 | A cloud session lets the agent account's own token reach `github.com` and `api.github.com` unchanged, for a repo that is not attached. Whether SSH works | P8 in each cloud session |
| V-5 | GitHub reports who merged, the same way for browser, phone and API, and the agent account may read it | P6, P7 |
| V-6 | GitHub signs button and API merges alike, so commit data cannot tell them apart | Compare the merge commits from P6 and P7 |
| V-7 | GitHub refuses approval by a pull request's own author | P2 |
| V-8 | One agent account is allowed, and its classic token reaches only what is listed under "What the agent's token can reach" | Partly settled below. The rest: creating the token, P3 and P8 |
| V-9 | A variable in a cloud environment's settings reaches the command, and who else can see it | P8, and Claude's cloud environment docs |
| V-10 | Question cards appear in cloud sessions opened from Desktop and mobile | S34-T3. The fallback is numbered text |
| V-11 | Cloud sessions opened from Desktop and mobile have the same access as those from the web | Running the proof in each |
| V-12 | A local sandboxed command receives `BRAIN_TOKEN` and can use `api.github.com` once the owner allows it | The local run |

### V-8, checked on the web 22/12/2026

Read as search extracts of GitHub's docs, not full pages:

- GitHub's [terms](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service) allow no more than one free machine account beside a free personal account. One agent account is allowed. One free agent account per customer is not.
- GitHub's [token docs](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens) list a gap: a fine-grained token cannot be used where the account is only an outside or repository collaborator. The older classic token is not limited to one repo, so it reaches everything the agent account can use.

Result: one agent account with a classic token is used for S30 and Armature's own brain. It does not suit a second customer (OI-1).

## Open items

**OI-1: a separate agent identity for each customer.** Trigger: before a second customer's brain is created. It does not block S30 to S35.

- **AC-78, met now:** there is one brain. A project points to exactly one, and the commands never read another. The agent account can reach no other brain.
- **AC-78, not met for a second customer:** if the same agent account joined a second brain, its token could read both. The commands still would not, but an agent using the token directly could. So the agent account must not be added to a second brain.
- **Candidate, not verified:** one GitHub App per customer, installed only on that customer's brain. It would have its own identity and short-lived tokens limited to that repo. It needs a private key in the session and a way to sign with it, which Python's standard library lacks.
- The merge proof (P1 to P8) must be run again for whichever identity is chosen.
- S34-T2 puts this limit in the guide.

**OI-2: personal account or organisation for team brains.** Trigger: before a brain needs a second accepter with admin rights or a read-only person. It does not block S30 to S35. Older versions of GitHub's [permission docs](https://docs.github.com/en/enterprise-server@3.17/repositories/managing-your-repositorys-settings-and-features/repository-access-and-collaboration/permission-levels-for-a-personal-account-repository) say a personal account's repo has one owner, and that collaborators on a private one cannot be read-only. The current github.com page was not checked. An organisation would be the alternative, so check this before buying a plan.

## CI and deploy

Not deployed. The new tests join `tests/run-all.sh`, so the existing CI job runs them with no workflow change, secret or real GitHub call. No CI runs in a brain repo: Actions stay off there, and `suggest` and `review` run the same checks before a push.

## Cost estimate

| Item | Figure | Source |
|---|---|---|
| GitHub plan for rules on a private repo | Price unknown. Needs Pro, Team or Enterprise | `docs/spikes/s10-native-features.md`, section 8 |
| Agent's GitHub account | Expected free: GitHub's terms allow one free machine account | V-8 |
| GitHub Actions for brains | None used | Actions are off |
| CI for this repo | Expected free, because the repo is public | Same spike, section 9 |
| Claude usage for S30-T3, S34-T3, S35-T2 and agent build time | unknown | Not measured |
| New dependencies | None | Python standard library and git |

## Decisions

Agreed by the owner on 22/12/2026: one brain per customer; a private repo; plain files; terminal review one at a time and chat review in cloud sessions; the final yes is a merge in GitHub; no passphrase; Armature's own brain is the first test.

Answered by the owner on 22/12/2026, in chat ("Yes to all but not a problem for this work"):

- BQ-1: Option 4. Agents use an identity separate from the owner's, and a rule lets only the owner update `main`.
- BQ-2: A paid GitHub plan for the account that holds the brains.
- BQ-3: The owner's own access stays out of every Claude session. They merge only in a browser or the GitHub phone app.
- BQ-4: The leftover risk is accepted, on condition that S30 passes.

The main session's reading of "not a problem for this work", not the owner's words: the limit on several customers (OI-1) must not block this work, because Armature's brain is the only one for now.

Made in this design:

- BR-1: An opt-in capability with scope `project`. No reason was found to put it in the base install.
- BR-2: The command is copied into the project, because a cloud session has only the project's files. It is not kept in the brain, so brain content never runs as code.
- BR-3: A strict parser for a small format, not a YAML library. This avoids a dependency and odd YAML behaviour.
- BR-4: Accepted means the owner's merge on `main`, asked of GitHub each time. No saved answer is trusted.
- BR-5: Facts whose text may be harmful or was never accepted are named, not shown.
- BR-6: The setup menu is not extended for a repo name. The manifest's `check` command names the flag to use.
- BR-7: No `list` command, no CI in brains and no retire command until a need is shown. The owner can delete a fact in GitHub.

## OPEN QUESTIONS

None now. OI-1 comes to the owner before a second customer's brain is created.
