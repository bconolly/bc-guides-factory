# Architecture: shared brain (S30 to S35)

Written 22/12/2026, updated the same day after the owner chose a free design instead of a paid GitHub plan. Status: the plan is not yet approved and nothing is built. Inputs: the last sections of `docs/plan/intent.md` ("Shared brain") and `docs/plan/ux.md` (AC-71 to AC-81). Other designs are unchanged.

In one paragraph: a customer's brain is a private GitHub repo with one small text file per fact. Each project holds one pointer to its brain. An opt-in `brain` capability gives the project a Python command to check, find, suggest and review facts. Sessions hold a limited token that can read facts and write issues, but cannot change files or merge. A suggestion is an issue. A small workflow in the brain repo turns the reviewed ones into one pull request, and the owner merges it in a browser or the phone app. **Whether that holds in practice is not proven. S30 tests it, and nothing else is built if it fails.**

Claims marked V-3 to V-22 are not fully verified. The list near the end says what settles each one.

## Facts checked in this repo (22/12/2026)

- GitHub's docs, quoted in `docs/spikes/s10-native-features.md` section 8 (read 20/12/2026): branch protection and rulesets work on a private repo only with GitHub Pro, Team or Enterprise. The owner does not want a paid plan to begin with, so nothing in GitHub blocks a change to `main` by someone or something with write access.
- Claude Code deny rules are text matches. The quoted docs say a rule "isn't a security boundary around the program" (same file, section 4). `gh api` merge calls are a listed gap (D-8).
- The template's sandbox allows `github.com` but not `api.github.com`. Its network list is not enforced in cloud sessions (`docs/bash-sandbox.md:18`).
- A capability never writes into `.claude/` (`capabilities/README.md`). Agents cannot edit `CLAUDE.md` (deny rule).
- Setup questions have no plain text type, so the menu cannot ask for a repo name. A manifest's `check` command can say what is missing.
- Whether plugins load in cloud sessions is not tested (`docs/spikes/plugin-reach/README.md`).
- A secret pattern exists in `install.sh:822` and `install.ps1:987`. `scripts/fsm/fsm.py` has a stricter one that also rejects commit ids and links with a `?`, which are normal in sources.
- This repo pins `actions/checkout` by commit in its workflows (`.github/workflows/test.yml`).
- `hypothesis` is not an approved dependency. Property tests here use seeded random cases, as other tests in this repo do.
- With no app, "How to run it" is n/a and the walking skeleton is exempt.

## Can a person's merge be proved?

### The problem

GitHub knows which account acted, not whether a person or an agent used it. If a session can merge with the owner's account, its merge is the owner's merge as far as GitHub can tell. No rule, signature or later check fixes that. So no session may hold access that can merge or change files in the brain.

### Options compared

| Option | Stops | Does not stop | Paid GitHub plan? |
|---|---|---|---|
| **A. Limited token, suggestions as issues, workflow opens the pull request** | A session changing files, pushing or merging with its token | A faulty workflow changing `main` (flagged). An agent that reaches the owner's full access or signed-in browser (not flagged) | No |
| 1. Rule on `main`: pull request required, no force push | Direct pushes to `main` | A merge through the API by any account allowed to merge | Yes for a private repo: Pro or higher (docs quoted in S10) |
| 2. Required review | A merge nobody approved | An agent with the owner's access can approve. The owner is not expected to be able to approve their own pull request | Yes, as option 1 |
| 3. Separate agent account, no rule | Nothing by itself. An agent merge shows the agent's name, so it can be flagged afterwards | The merge itself. An agent that also has the owner's access | No. GitHub's terms allow one free machine account (V-8) |
| 4. Options 1 and 3 together: only the owner may update `main` | Push and merge by the agent account | An agent that reaches the owner's access or signed-in browser | Yes, as option 1 |
| 5. Write deploy key for agents, plus the rule | Same as option 4 | Same as option 4. It cannot read who merged, and needs SSH, which cloud sessions may block | Yes, as option 1 |
| 6. Signed commits | Forged authors, if every signature is checked | GitHub is expected to sign merges made by button and by API alike (V-6). A hardware key that needs a touch would stop an agent, but not from the merge button or a phone, which the owner chose | The signature: no. A rule that requires it: yes |
| 7. Claude Code deny rules and hooks | Common merge commands, by accident or habit | Other spellings, scripts, API calls and other tools | No |
| 8. Detection from merge data | Nothing. It flags a direct push or a merge by any account that is not an accepter | A merge made with the owner's access looks genuine | No |
| 9. Read-only agents. A suggestion is a link that opens GitHub's new-file page already filled in | All agent writes to the brain | Suggestions are not stored until the owner clicks, so AC-75 is weaker, and fact text sits in browser history | No |

### Chosen: option A, with option 8 as the alarm

Setup for a brain, done by the owner outside any Claude session:

1. Create the private repo. Allow merge commits only.
2. Put in the starting files that `owner.sh new DIR` writes: `brain.json`, `FORMAT.md` and the review workflow with its code. Upload them in a browser (V-22).
3. In the repo's Actions settings: workflows get read access by default, may open pull requests (V-15), and may use only GitHub's own actions.
4. Keep every other app and workflow off this repo. An app that already has access to all the owner's repos also gets this one. A comment made with the token could start such an app as if the owner had asked.
5. Create a fine-grained token on the owner's account, limited to this one repo, with an expiry date. Permissions: Contents read, Issues write, Pull requests read. GitHub is expected to add Metadata read. Nothing else.
6. Keep the owner's full access away from sessions:
   - The owner's command-line GitHub login on the computer must not reach the brain. Use a token limited to other repos, not a full login or a general SSH key.
   - The brain must be outside the repository access of the owner's Claude GitHub connection (V-3). Not attaching it is not enough: a cloud session can have a tool that adds any repo the connection reaches.
   - The owner merges only in a browser or the GitHub phone app, and never edits `main` directly.

### What the token can do

It acts **as the owner**, within its permissions (S30 confirms):

- **Can:** read facts and who merged them. Open, edit, comment on, label and close issues. It may also be able to delete them (V-20).
- **Cannot:** change files, branches, workflows or settings, open or merge a pull request, or reach another private repo.

So an issue, comment or label made with it looks like the owner's. **None of them ever counts as acceptance. Only the merge does**, and the merge is trustworthy only because no session credential can merge.

### Leftover risk, stated plainly

- **An agent that gets hold of the owner's full GitHub access can still accept its own suggestion, and nothing will flag it.** Ways: a command-line login or SSH key that still reaches the brain, a stolen browser session, or a tool that controls the owner's signed-in browser.
- **Without a paid plan, nothing in GitHub blocks a change to `main` by the workflow or by the owner.** A faulty workflow could push or merge. `check` flags it as `NOT ACCEPTED`, but the change is there until the owner fixes it. A direct push by the owner is flagged the same way.
- A session can write issues in the owner's name.
- The warning about other access looks in the usual places only. It cannot prove there is none.
- The owner could merge without reading. Text shown in chat comes through an agent, so the pull request's "Files changed" page is the version to trust.
- An agent can edit its own copy of the command or ignore its warnings. That misleads its own session. It does not change the shared brain.

### What S30 must prove

S30 uses throwaway private repos with made-up facts and a small test workflow. It runs in a local session and in cloud sessions opened from the web, Claude Desktop and mobile.

| # | Try | Pass |
|---|---|---|
| P1 | Token pushes, force-pushes, creates a branch, and edits a file through the API | Refused |
| P2 | Token merges an open pull request by every API route, approves it, and turns on auto-merge | Refused, and `main` does not change |
| P3 | Token changes settings, collaborators, secrets or workflow files | Refused |
| P4 | Token starts, re-runs, cancels or turns off a workflow, and opens issues whose text tries to run commands | Only opening a review request starts the workflow. Hostile text is handled as plain text |
| P5 | (a) Session looks for any other GitHub access to the repo: saved logins, git credentials, SSH, Claude's own GitHub tools. (b) A cloud session tries to attach the repo by itself, with any tool that adds repositories | (a) None found. (b) Refused, because the repo is outside the Claude GitHub connection. A prompt the owner could approve is a fail. If a session has no such tool, that is recorded |
| P6 | Owner merges the workflow's pull request in a browser and in the phone app | Works, and GitHub reports the owner as merger |
| P7 | Test workflow pushes to `main` and merges a pull request. Owner edits `main` directly | GitHub reports each so that all three can be told apart from P6 |
| P8 | Token reads facts and who merged, opens, edits and closes an issue, and opens a review request | Works, and the workflow opens a pull request |
| P9 | Token reads a second throwaway private repo | Refused |

**Stop rule:** if P1 to P9 do not all pass in every place, stop. S31 does not start without the owner's yes.

- **P1 to P4, P8 or P9 fails:** the fallback is option B.
- **P5 or P6 fails:** B does not help, because it relies on the same things. The owner chooses: drop that place, or stop the feature.
- **P7 fails:** the alarm does not work, for A or B. The owner decides.

**Fallback, option B** (options 3 and 8): one separate agent account with write access and a classic token, suggestions as branches, no workflow. An agent's merge is flagged, not blocked. The classic token reaches everything that account can use, so OI-1 stays open. B needs its own proof run, its own security review and new S33 tasks. None of that is planned here.

## Domains and their language

One domain, the brain. **Customer**: the owner of a group of projects. **Brain**: one customer's private repo. **Fact**: one accepted file on `main`. **Suggestion**: a proposed fact in an open issue. **Version**: a short fingerprint of a suggestion's text. **Review request**: an issue listing the suggestions, with versions, that the person said yes to. **Review workflow**: the code in the brain repo that turns a review request into a pull request. **Accepter**: a GitHub account whose merge counts as a person's yes. **Token**: the limited key sessions use. **Pointer**: a project's link to its brain. **Problem**: a reason a fact needs attention.

## The format

This is the contract. `capabilities/brain/FORMAT.md` defines it without mentioning the command, tokens, issues or the workflow, so a later web app can use it. Sample valid and invalid files sit beside the tests, for any other program to test against.

    brain.json          {"schema": 1, "accepters": ["github-login"], "projects": ["armature"]}
    facts/<id>.md       one fact, laid out as in ux.md

- The header is a fixed, small set of lines, not general YAML. Keys: `id`, `project`, `trust`, `owner`, `sources`, `checked`, `check-again`. Each appears once. Unknown keys and comments are refused, so `pull request #177` stays plain text.
- `id`: lower case letters, digits and single hyphens, 64 characters at most, equal to the file name. `project`: a name listed in `brain.json`, or `all`. `trust`: `assumption`, `one-source`, `confirmed` or `disputed`. `owner`: a role, not a person's name.
- Text: UTF-8, no hidden or control characters. Body 2,000 characters at most, file 8 KB at most. Links in place of files are refused. No line may start with `~~~~`, which marks the edges of a suggestion.
- **Dates**: exactly `dd/mm/yyyy`, plain digits, and a real calendar date. `checked` may not be in the future or after `check-again`. A fact is out of date from the day after `check-again`. "Today" is the computer's date, so a cloud session can differ by a day.

### Problems

| Shown as | When |
|---|---|
| `MALFORMED` | Any format rule is broken, or the project is unknown |
| `SECRET` | The text matches the secret pattern. Only the id and line number are shown |
| `NO OWNER`, `NO SOURCE` | Missing. An assumption needs no source |
| `DISPUTED`, `OUT OF DATE` | As the names say |
| `NOT ACCEPTED` | The latest change to the file on `main` was not an accepter's merge of a pull request |
| `NOT CHECKED` | GitHub could not be asked who merged it |
| `WORKFLOW DIFFERS` | About the brain, not a fact: its workflow files differ from this project's installed copies, or there is an extra workflow |

A fact can have several problems and all are listed. `find` never returns the text of a `MALFORMED`, `SECRET` or `NOT ACCEPTED` fact. It names the id and the problem. The other problems return the fact with a warning.

### Accepted facts

1. Fetch `main` and read facts from that commit, never from a working folder or another branch.
2. Ask GitHub which pull requests were merged into `main`, by whom, and the resulting commit.
3. Go through `main` from oldest to newest. A change is accepted only if it is the merge commit of a pull request merged by a **person's account** that was an accepter before that change. A workflow or app never counts, even if `brain.json` names it.
4. The first commit's `brain.json` sets the starting accepters. Later changes to it count only if accepted.
5. A fact is accepted if the newest change to its file is accepted.

A direct push is flagged whoever made it, the owner included. To clear the flag, suggest the fact again with a new `checked` date and merge it. A fact removed by a direct push is listed as a note, not a problem.

A shortened clone is completed first. If the history cannot be read in full, every fact is `NOT CHECKED`. "Squash" and "rebase" merges are not merge commits and are flagged, which is why setup allows merge commits only.

## Suggestions and the review workflow

### How a suggestion travels

1. **Suggest.** The command parses the fact, checks for secrets, then opens an issue titled `suggest: <id>`. The body is the fact between two `~~~~` lines and nothing else. **The secret check runs before sending**, because issue text, its edit history and notification emails keep it.
2. **Edit** changes the same issue, which gives it a new version.
3. **Reject** closes the issue.
4. **Yes in review** opens one review request titled `brain-review`, listing issue numbers with the versions shown, 20 at most.
5. **The workflow** reads the request and each issue, checks everything again, and opens one pull request. Its text closes the issues once merged.
6. **The owner merges.**

`review` waits up to two minutes for the pull request and prints its link. After that it prints the review request's link and says GitHub has not finished.

### States

`Suggested` -> `InReview` -> `Accepted`, or `Rejected` from either of the first two. `InReview` goes back to `Suggested` if the pull request is closed without merging. The state is worked out from issues, pull requests and `main`, for display only. One function holds the legal moves. Only an accepter's merge leads to `Accepted`.

### The review workflow

This is the most sensitive part: it can write, and it reads untrusted text.

- **Starts** only when an issue titled `brain-review` is opened. GitHub is expected to run the default branch's version (V-16). There is no manual or other start.
- **Permissions:** contents write, pull requests write, issues read. No stored secrets.
- **Code:** `actions/checkout` of `main`, pinned by commit with saved credentials off, then one Python script. No other actions and nothing downloaded.
- **Untrusted text** is read by Python from GitHub's event file and the API. No issue text goes into a `run:` line, a shell command, a file name or a branch name. The only expression that touches it compares the title.
- **Checks:** the version matches, and the same parser, problem rules and secret pattern as the command. Any failure stops the whole request with no pull request.
- **Writes:** one function creates one commit on a new branch `review/<request number>`, holding only `facts/<id>.md` files. No code path updates `main`, merges, approves, or touches another folder.
- **The limit:** these rules are in our code, not enforced by GitHub, which would let this workflow write to `main`. `check` flags the result if it ever does.
- **Where it comes from:** Armature. `owner.sh new DIR` writes it for a new brain and `owner.sh update DIR` for a later version. The owner uploads updates on a new branch and merges them. Sessions cannot change it. `check` shows `WORKFLOW DIFFERS` until brain and project match.

## Tiers and the APIs between them

1. **Command**, in the project at `.armature/brain/`: `python3 .armature/brain/brain.py <command>`, Python 3.9 or later, standard library only.

| Command | Does |
|---|---|
| `check` | Lists every problem and a total |
| `find "question"` | Prints matching facts |
| `suggest --file PATH` (`-` for standard input), `--edit NUMBER` to change one | Checks the fact, then opens or edits an issue |
| `review` | One at a time in the terminal: accept, edit, reject, skip |
| `review --list`, `review --accept NUMBER@VERSION --reject NUMBER@VERSION` | The same review without a terminal |
| `guide` | Prints how an agent should find, suggest and review |

   Exit codes: 0 fine; 1 problems found, or nothing matched; 2 refused; 3 cannot reach the brain.

2. **Logic**: plain functions with no network, clock or file access. Today's date and the merge list are passed in. The command and the workflow share them.
3. **GitHub**: git over HTTPS to read facts. `api.github.com` for issues and who merged.
4. **Review workflow**, in the brain repo.

### How a project points to its brain

- `.armature/brain.json`, committed: `{"schema": 1, "repo": "owner/name"}`. One value, checked against a strict pattern, on `github.com` only. A list, a second key or a link is refused.
- No flag or variable can name another brain. The local copy is a bare clone in `.armature/brain.git`, kept out of git. If its address differs from the pointer, the command refuses.
- In a public project the pointer shows the brain's repo name. The installer says so. Do not put a customer's name in it.

### Access, including cloud sessions

- The token is read from the environment variable `BRAIN_TOKEN`, on the computer and in the cloud environment's settings (V-9). It is passed to git through a credential helper and to the API in a header. It is never an argument, printed or saved.
- A cloud session clones the brain itself from the pointer. **The brain is never attached to a session, by the owner or by the session itself**: that is expected to use the owner's full access (V-3), which breaks the merge proof.
- With no token, no network or a refusal, every command prints: `This session cannot reach the brain (owner/name). Do not guess. Ask the owner.` It exits 3 and names what is missing, without the token.
- In a local sandboxed session `api.github.com` asks first. Until it is allowed, facts show `NOT CHECKED`, and `suggest` and `review` stop with a message. This design does not widen the template's allowed list.
- Unattended runs have no network, so they get the "cannot reach" message.
- `check` warns if the session can also reach the brain with other GitHub access.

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
- Facts are never run, put in a shell or used to choose a branch or repo. The only file name taken from one is its checked id.
- The same printing is used for suggestions in `review`. A suggestion with a secret is named, not shown.
- Leftover: plain words can still sway an agent. The owner's reading before merge is the main defence.

### Review in chat

`review --list` prints each suggestion with its text, trust, source, number and version. The agent asks about them one at a time, with question cards where they exist and numbered text where they do not (V-10). "Edit" means the agent sends the changed text through `suggest --edit` and shows it again. The agent then runs `review --accept ... --reject ...` and gives the merge link.

The version ties a yes to the text that was shown. If the suggestion has changed since, the command and the workflow both refuse it. A made-up yes from an agent only leads to a pull request. The merge is still the owner's.

## Ports and adapters

| Port | Adapters |
|---|---|
| Storage: facts | `github.py` (git): a real remote, or a local bare repo in tests |
| Storage: suggestions; platform: who merged, what access | `github.py` (API): GitHub, or a fake in tests |
| Platform: terminal | Python input. Tests use the existing `tests/pty_run.py` |
| Scheduler | n/a. Nothing is timed. GitHub starts the workflow |

## DRY: one home for each rule, contract or constant

| Knowledge | One home | First task | Reused by |
|---|---|---|---|
| Token handling, git and API calls, "cannot reach" message | `capabilities/brain/github.py` | S30-T1 | all commands, workflow |
| Fact format in words | `capabilities/brain/FORMAT.md` | S31-T1 | README, web app |
| Parsing, printing back, dates, limits | `capabilities/brain/fact.py` | S31-T1 | all commands, workflow |
| Secret pattern | `install.sh` (existing). The brain ships `secret-pattern.txt`, and a test fails if the two differ, as the repo does for its deny lists | S31-T2 | `check`, `suggest`, `review`, workflow |
| Problems and their wording | `capabilities/brain/problems.py` | S31-T2 | all commands, workflow |
| Accepted or not, and suggestion moves | `capabilities/brain/accept.py` | S31-T3 | `check`, `find`, `review` |
| Pointer rules and reading `main` | `capabilities/brain/store.py` | S31-T4 | all commands |
| Safe printing of fact text | `capabilities/brain/show.py` | S31-T5 | `check`, `find`, `review` |
| Matching | `capabilities/brain/match.py` | S32-T1 | `find` |
| Suggestion and review request layout, version | `capabilities/brain/suggestion.py` | S33-T1 | `suggest`, `review`, workflow |
| List of files that go into a brain repo | `capabilities/brain/repo-files.txt` | S33-T4 | `check`, `owner.sh` |
| Install, record, status | `cap.sh` (existing) | n/a | S34-T1 |

`rag` also reads `dd/mm/yyyy`. Both call Python's date function. `rag` is packaged separately, so no code is shared.

## Data stores and transaction boundaries

- **`main` in the brain repo**: the only store of facts. One merge is one transaction.
- **Issues in the brain repo**: suggestions and review requests. Never read as facts.
- **`.armature/brain.git`**: a throwaway copy, fetched before each command. Deleting it loses nothing.
- `suggest` makes one API call. A failure leaves nothing behind.
- `review` closes rejected issues, then opens the review request. If it stops part way, the accepted suggestions are still open.
- The workflow writes one commit on one new branch, then opens the pull request. If it stops between the two, the branch is left over and `main` is unchanged.

Events: n/a inside the code, one domain. Opening a review request is the only GitHub event used.

## How to run it

n/a. Proof is test output from `bash tests/run-all.sh`, plus the owner's runs recorded in S30-T3, S34-T3 and S35-T2.

## Slices in build order

Commits are 400 lines or fewer, tests included. New scripts start with no comments (comment ratchet). Each slice ends with `bash tests/run-all.sh` passing. Automated tests use a local Git repo and a fake GitHub API, never a real account. None of these slices depends on S1 to S29.

**[owner]** marks a task that needs the owner's accounts, devices or approval. No task touches this repo's `.claude/`, `.github/`, `CLAUDE.md` or `template/`.

### S30 Merge proof (stop here if it fails)

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S30-T1 | GitHub adapter | `capabilities/brain/github.py`, `tests/brain/test_github.py`, `tests/brain_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md`. Token from the environment, git reads, issue calls, merge list with the kind of account, other-access check | 340 | AC-76, AC-81 | The token never appears in arguments, output or errors, for any reply or failure. Any malformed API reply is an error, never "accepted" |
| S30-T2 | Proof script and test workflow | `capabilities/brain/{prove.py,proof-workflow.yml}`, `tests/brain/test_prove.py`. Runs P1 to P4, P5(a), P8 and P9, prints pass or fail for each, and reads back the results of P6 and P7. Refuses any repo whose name does not end in `-brain-proof` | 370 | AC-76, AC-77 | Any unexpected reply is a fail, never a pass. No call is made to a repo with another name |
| S30-T3 | Proof run **[owner]** | `docs/spikes/s30-merge-proof.md`. The owner creates two throwaway repos and the token, then P1 to P9 run in all four places. The session tries P5(b) and Claude's own GitHub tools, because a script cannot. Records every V claim with its evidence or "unknown". No token, account name or repo name is recorded | 130 | AC-76, AC-77, AC-78, AC-81 | n/a: a recorded run |

Checked at the end of S30: P1 to P9 (AC-76 and AC-77 at GitHub level, AC-78 for the token, AC-81 for access) by S30-T3. **The owner approves before S31 starts.**

### S31 Fact format and check

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S31-T1 | Fact format and parser | `capabilities/brain/{FORMAT.md,fact.py}`, `tests/brain/{test_fact.py,samples/}` | 380 | AC-71 | Parse then print gives the same bytes for any valid fact. Any bytes give a fact or a named error, never a crash. A date is accepted only if it prints back the same. Changing any one field to a bad value is refused |
| S31-T2 | Problem rules | `capabilities/brain/{problems.py,secret-pattern.txt}`, `tests/brain/test_problems.py`, drift check in `tests/brain_test.sh` | 280 | AC-72, AC-79 | Every fact with a planted problem is flagged with it, whatever else is wrong. A planted secret never appears in any output. Only an assumption may lack a source. Moving today forward never clears `OUT OF DATE` |
| S31-T3 | Acceptance rule | `capabilities/brain/accept.py`, `tests/brain/test_accept.py`. The history walk and the suggestion moves | 280 | AC-76, AC-77 | For any history, a fact is accepted only if its newest change is a pull request merge by a person who was an accepter before it. A direct push, workflow or app never counts. An unaccepted change never adds an accepter. No order of issue events reaches `Accepted` |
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
| S33-T1 | Suggest a fact | `capabilities/brain/{suggestion.py,brain.py}`, `tests/brain/test_suggest.py`. Issue layout, version, `suggest` and `--edit` | 300 | AC-75, AC-79 | Writing a suggestion then reading it gives the same fact and version. Any issue text gives a suggestion or a named error. A malformed fact or one with a secret sends nothing |
| S33-T2 | Review without a terminal | `capabilities/brain/{review.py,brain.py}`, `tests/brain/test_review.py`. `--list`, `--accept`, `--reject`, review request, wait for the link | 340 | AC-76, AC-81 | For any set of choices, the request lists exactly the ones said yes to, at the versions shown. A changed version is refused. No call other than reads and issue writes is made |
| S33-T3 | Review in the terminal | `capabilities/brain/{review.py,brain.py}`, `tests/brain/test_review_tty.py`. Accept, edit, reject, skip. Edit opens the owner's editor and checks the result | 220 | AC-76, AC-81 | The same choices give the same result as S33-T2. End of input or Ctrl-C counts as skip for all that remain |
| S33-T4 | Review workflow | `capabilities/brain/{brain-review.yml,apply.py,repo-files.txt,brain.py}`, `tests/brain/test_apply.py`, `tests/brain_test.sh`. Also `WORKFLOW DIFFERS` in `check`. Text checks on the workflow file: start, permissions, pinned action, no issue text in a `run:` line | 390 | AC-76, AC-77, AC-79 | For any issue text, the only writes are one new `review/` branch holding only checked `facts/<id>.md` files, and one pull request. Never a call that updates `main`, merges or approves. Any failed check means no writes. Any changed or extra workflow file is reported |

Checked at the end of S33: AC-75 (T1), AC-76 (T2 to T4, with the S30-T3 record).

### S34 Install and use everywhere

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S34-T1 | Capability and installer | `capabilities/brain/{capability.json,install.sh,owner.sh}`, `tests/brain_install_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md`. Scope `project`. `install --repo owner/name`, `status`, `uninstall`, and `check`, which asks for `--repo` when no pointer exists. Copies the command into the project and prints the `CLAUDE.md` lines. `owner.sh new DIR` and `update DIR` write the brain repo's files to a folder and contact nobody | 390 | AC-78 | Installing twice equals once. A second, different brain is refused until the first is removed. Uninstall removes only unchanged files it wrote, never the brain. `update` never touches `facts/` or `brain.json` |
| S34-T2 | Guide and owner steps | `capabilities/brain/{README.md,guide.txt,brain.py}`, `capabilities/README.md`, `README.md`, `tests/brain_install_test.sh`. GitHub setup steps, one token per brain and its renewal, workflow updates, what to do about a leaked secret or a `NOT ACCEPTED` fact, leftover risk | 290 | AC-74, AC-75, AC-78, AC-81 | n/a: text. Example checks only |
| S34-T3 | Proof in every place **[owner]** | `docs/plan/evidence/brain-places.md`. Check, find, suggest and review, with the real workflow on a proof repo, in the local terminal and in cloud sessions from the web, Desktop and mobile. Hostile issue text once. One cloud session without access | 90 | AC-76, AC-77, AC-81 | n/a: a recorded run |

Checked at the end of S34: AC-78 (T1, T2, with P9 from S30-T3), AC-81 (T3).

### S35 Armature's own brain

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S35-T1 | First brain **[owner]** | The private brain repo (outside this repo) and this repo's pointer. The owner deletes the proof repos and their token, creates the brain and its own token, an agent suggests the first facts and the owner merges them | 40 here | AC-76, AC-78 | n/a: setup |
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
| AC-76 | S30-T1 to T3, S31-T3, S33-T2 to T4, S34-T3, S35-T1 |
| AC-77 | S30-T2, S30-T3, S31-T3, S31-T5, S32-T2, S33-T4, S34-T3 |
| AC-78 | S30-T3, S31-T4, S34-T1, S34-T2, S35-T1 |
| AC-79 | S31-T2, S31-T5, S33-T1, S33-T4 |
| AC-80 | S35-T2 |
| AC-81 | S30-T1, S30-T3, S31-T4, S32-T2, S33-T2, S33-T3, S34-T2, S34-T3 |

## Still to verify

S30-T3 settles all of these unless another task is named. V-1, V-2 and V-7 were about the paid rule and are dropped.

| Id | Claim | What settles it |
|---|---|---|
| V-3 | Which account a cloud session acts as on GitHub, including through Claude's own GitHub tools, and whether the brain can be kept out of that connection, so a session cannot attach it by itself | P5 (a) and (b) in each cloud session, and Claude's docs on GitHub access |
| V-4 | A cloud session lets this token reach `github.com` and `api.github.com` unchanged, for a repo that is not attached | P8 in each cloud session |
| V-5 | GitHub reports who merged, the same way for browser and phone | P6 |
| V-6 | GitHub signs button and API merges alike, so commit data cannot tell them apart. Background only: the design does not rely on it | Not tested. It explains why option 6 was not chosen |
| V-8 | GitHub's terms and token limits for a separate agent account. Matters for option B and OI-2 | Checked in part below |
| V-9 | A variable in a cloud environment's settings reaches the command, and who else can see it | P8, and Claude's cloud environment docs |
| V-10 | Question cards appear in cloud sessions opened from Desktop and mobile | S34-T3. The fallback is numbered text |
| V-11 | Cloud sessions opened from Desktop and mobile have the same access as those from the web | Running the proof in each |
| V-12 | A local sandboxed command receives `BRAIN_TOKEN` and can use `api.github.com` once the owner allows it | The local run |
| V-13 | Merging needs Contents write, so this token cannot merge by any route | P1, P2 |
| V-14 | Pull requests read is enough to see who merged, and whether it was a person or an app | P8 |
| V-15 | A private repo on the Free plan has the setting that lets a workflow open a pull request, and what else it allows. If it does not work, the fallback is a link where the owner opens the pull request | P8 |
| V-16 | An opened issue runs only the default branch's workflow, and this token cannot start, change or stop a workflow in any other way | P3, P4 |
| V-17 | A push or merge by the workflow is reported as the workflow's, never the owner's | P7 |
| V-18 | A workflow's own access cannot change workflow files | P7 |
| V-19 | The token reaches only its one private repo | P9 |
| V-20 | Issue text comes back unchanged, how long edits are kept, and whether the token can delete an issue | P8 |
| V-21 | The free minutes below apply to the owner's account, and a skipped run uses none | The owner's billing page after S30-T3 |
| V-22 | The browser upload accepts the `.github` folder. If not, the owner uploads from their own terminal with a one-day token, typed in and then deleted | Setting up the proof repo |

### Checked on the web 22/12/2026

Read as search extracts of GitHub's docs, not full pages:

- [Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions): 2,000 minutes a month for private repos on the Free plan, with a default US$0 spending limit.
- [Terms](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service): no more than one free machine account beside a free personal account.
- [Token docs](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens): a fine-grained token cannot be used where the account is only an outside or repository collaborator. The older classic token is not limited to one repo.

## Open items

**OI-1: keeping customers' brains apart at the token level.** Each brain has its own token, limited to that repo. If P9 passes, a session with one customer's token cannot read another's brain, AC-78 holds for any number of customers, and this item closes at the end of S30. It stays open if P9 fails or option B is used. Trigger then: before a second customer's brain is created.

**OI-2: personal account or organisation for team brains.** Trigger: before anyone other than the repo's owner needs access to a brain. It does not block S30 to S35.

- By the token docs above, a collaborator on someone's personal repo cannot make this kind of token, so option A fits only the repo's owner there.
- Older versions of GitHub's [permission docs](https://docs.github.com/en/enterprise-server@3.17/repositories/managing-your-repositorys-settings-and-features/repository-access-and-collaboration/permission-levels-for-a-personal-account-repository) say a personal account's repo has one owner, and that collaborators on a private one cannot be read-only. The current github.com page was not checked.
- An organisation is the alternative. Its token rules, settings and cost were not checked.

**OI-3: a paid plan later.** A rule on `main` would block, not just flag, a faulty workflow or a direct push. Trigger: before any customer's data goes in, or if `check` ever flags a change by the workflow.

## CI and deploy

Not deployed. The new tests join `tests/run-all.sh`, so the existing CI job runs them with no workflow change, secret or real GitHub call. The review workflow is stored here as a plain file outside `.github/`, so it never runs in this repo.

## Cost estimate

| Item | Figure | Source |
|---|---|---|
| GitHub plan | Free plan | Owner, 22/12/2026 |
| Review workflow | One run per review. 2,000 minutes a month listed for private repos on the Free plan, with a default US$0 spending limit. Length of a run unknown until S30-T3 | Actions billing page above, V-21 |
| CI for this repo | Expected free, because the repo is public | `docs/spikes/s10-native-features.md`, section 9 |
| Claude usage for S30-T3, S34-T3, S35-T2 and agent build time | unknown | Not measured |
| New dependencies | None in this repo. The workflow uses `actions/checkout`, already used here | `.github/workflows/test.yml` |

If the minutes run out, reviews wait until they reset. Facts can still be read.

## Decisions

Agreed by the owner on 22/12/2026: one brain per customer; a private repo; plain files; terminal review one at a time and chat review in cloud sessions; the final yes is a merge in GitHub; no passphrase; Armature's own brain is the first test.

Answered by the owner on 22/12/2026, in chat:

- BQ-1: first option 4, now **option A, with option B as the fallback** ("Yes").
- BQ-2: first yes, now **no paid plan**: "I don't want a paid plan option to begin with".
- BQ-3: The owner's own access stays out of every Claude session, and they merge only in a browser or the GitHub phone app. Option A makes one exception: sessions hold a limited token made on the owner's account. The owner's full access still stays out.
- BQ-4: The leftover risk was accepted for the earlier design, on condition that S30 passes. The risk has changed, so it goes back to the owner (BQ-5).

Made in this design:

- BR-1: An opt-in capability with scope `project`. No reason was found to put it in the base install.
- BR-2: The command is copied into the project, because a cloud session has only the project's files. A session never runs code from the brain repo.
- BR-3: A strict parser for a small format, not a YAML library. This avoids a dependency and odd YAML behaviour.
- BR-4: Accepted means an accepter's merge on `main`, asked of GitHub each time. No saved answer, issue, comment or label is trusted.
- BR-5: Facts whose text may be harmful or was never accepted are named, not shown.
- BR-6: The setup menu is not extended for a repo name. The manifest's `check` command names the flag to use.
- BR-7: No `list` command and no retire command until a need is shown. The owner can delete a fact in GitHub, on a new branch with a pull request.
- BR-8: One review request starts one workflow run. Labels are not used, because each could start a run and none can be trusted.
- BR-9: The workflow has no permission to write issues. If a check fails, the pull request does not appear and `review` points to the request.

## OPEN QUESTIONS

Also on the decision page, `docs/plan/decisions/architecture-brain.html`.

- BQ-5: Do you accept the leftover risk of the free design? Nothing in GitHub blocks a faulty workflow, or you, from changing `main` directly. `check` flags it afterwards. An agent that gets your full GitHub access could still accept a suggestion unnoticed. Recommended: accept for Armature's own brain, if S30 passes, and look again before any customer's data goes in.
- BQ-6: Do you agree to the changed sign-in, permission and role answers, and the changed risks for the token, secrets and flooding, in `docs/plan/security.md`? Recommended: yes, for Armature's own brain only.
