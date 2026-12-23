> Parked, never built, replaced by `docs/plan/architecture-shared-brain.md`. Its S30 ids are not the current S30.

# Architecture: shared brain (S30 to S35)

Written 22/12/2026. Updated 23/12/2026, after a test showed that a cloud session probably cannot use its own GitHub token. Status: the plan is not yet approved and nothing is built. Inputs: the last sections of `docs/plan/intent.md` ("Shared brain") and `docs/plan/ux.md` (AC-71 to AC-81). Other designs are unchanged.

In one paragraph: a customer's brain is a private GitHub repo with one small text file per fact. An opt-in `brain` capability gives each project a Python command to check, find, suggest and review facts. The command talks only to a **relay**, a small service on the internet that serves one brain. The relay holds a limited GitHub token that can read facts and write issues, but cannot change files or merge. A suggestion is an issue. A small workflow in the brain repo turns the reviewed ones into one pull request, and the owner merges it in a browser or the phone app. **Whether that holds in practice is not proven. S30 tests it, and nothing else is built if it fails.**

Claims marked V-3 to V-29 are not fully verified. The list near the end says what settles each one.

## Facts checked

In this repo:

- GitHub's docs, quoted in `docs/spikes/s10-native-features.md` section 8 (read 20/12/2026): branch protection and rulesets work on a private repo only with GitHub Pro, Team or Enterprise. The owner does not want a paid plan to begin with, so nothing in GitHub blocks a change to `main` by someone or something with write access.
- Claude Code deny rules are text matches. The quoted docs say a rule "isn't a security boundary around the program" (same file, section 4).
- The template's sandbox does not allow relay addresses, so a local session asks first. Its network list is not enforced in cloud sessions (`docs/bash-sandbox.md:18`).
- A capability never writes into `.claude/` (`capabilities/README.md`). Agents cannot edit `CLAUDE.md` (deny rule).
- Setup questions have no plain text type, so the menu cannot ask for a repo name. A manifest's `check` command can say what is missing.
- Whether plugins load in cloud sessions is not tested (`docs/spikes/plugin-reach/README.md`).
- A secret pattern exists in `install.sh` and `install.ps1`. `scripts/fsm/fsm.py` has a stricter one that also rejects commit ids and links with a `?`, which are normal in sources.
- No test in `tests/` uses Node, and `.github/workflows/test.yml` does not set it up. `CLAUDE.md` asks for `fast-check` in JavaScript property tests (see BQ-8).
- `hypothesis` is not an approved dependency. Python property tests here use seeded random cases, as other tests in this repo do.
- With no app, "How to run it" is n/a and the walking skeleton is exempt.

In one cloud session, 23/12/2026, with a made-up token only:

- `GET https://api.github.com/user` with a false token returned the owner's own account. Paths outside an attached repo were refused with "sessions are bound to their configured repositories".
- So the cloud network replaces a session's GitHub credentials with the owner's Claude GitHub connection, and limits it to attached repos. A brain token probably cannot be used from a cloud session. A real token and the git path were not tested.
- Other hosts answered, including `workers.dev`.

## Can a person's merge be proved?

### The problem

GitHub knows which account acted, not whether a person or an agent used it. If a session can merge with the owner's account, its merge is the owner's merge as far as GitHub can tell. No rule, signature or later check fixes that. So no session may hold access that can merge or change files in the brain.

### Options compared

| Option | Stops | Does not stop | Paid GitHub plan? |
|---|---|---|---|
| **A. Limited token, suggestions as issues, workflow opens the pull request** | Anyone holding only that token changing files, pushing or merging | A faulty workflow changing `main` (flagged). An agent that reaches the owner's full access or signed-in browser (not flagged) | No |
| 1. Rule on `main`: pull request required, no force push | Direct pushes to `main` | A merge through the API by any account allowed to merge | Yes for a private repo: Pro or higher (docs quoted in S10) |
| 2. Required review | A merge nobody approved | An agent with the owner's access can approve. The owner is not expected to be able to approve their own pull request | Yes, as option 1 |
| 3. Separate agent account, no rule | Nothing by itself. An agent merge shows the agent's name, so it can be flagged afterwards | The merge itself. An agent that also has the owner's access | No. GitHub's terms allow one free machine account (V-8) |
| 4. Options 1 and 3 together: only the owner may update `main` | Push and merge by the agent account | An agent that reaches the owner's access or signed-in browser | Yes, as option 1 |
| 5. Write deploy key for agents, plus the rule | Same as option 4 | Same as option 4. It cannot read who merged, and needs SSH, which cloud sessions may block | Yes, as option 1 |
| 6. Signed commits | Forged authors, if every signature is checked | GitHub is expected to sign merges made by button and by API alike (V-6). A hardware key that needs a touch would stop an agent, but not from the merge button or a phone, which the owner chose | The signature: no. A rule that requires it: yes |
| 7. Claude Code deny rules and hooks | Common merge commands, by accident or habit | Other spellings, scripts, API calls and other tools | No |
| 8. Detection from merge data | Nothing. It flags a direct push or a merge by any account that is not an accepter | A merge made with the owner's access looks genuine | No |
| 9. Read-only agents. A suggestion is a link that opens GitHub's new-file page already filled in | All agent writes to the brain | Suggestions are not stored until the owner clicks, so AC-75 is weaker, and fact text sits in browser history | No |

### How sessions reach the brain

| Way | For | Against |
|---|---|---|
| Token in each session | No service to run | Probably fails in cloud sessions (23/12/2026 test) |
| Attach the brain to cloud sessions | Nothing to build | Uses the owner's access, which breaks the merge proof |
| Owner's own computer, reached by Remote Control | No service | Needs the computer on. The owner is away from it |
| **Relay** | One path for every place. No session holds a GitHub token | A small service to look after, on a public address, that sessions must trust |

### Chosen: option A, behind a relay, with option 8 as the alarm

Setup for a brain, done by the owner in a browser, outside any Claude session:

1. Create the private repo. Allow merge commits only.
2. Add the starting files that `owner.sh new DIR` writes: `brain.json`, `FORMAT.md` and the review workflow with its code.
3. In the repo's Actions settings: workflows get read access by default, may open pull requests (V-15), and may use only GitHub's own actions.
4. Keep every other app and workflow off this repo. An app that already has access to all the owner's repos also gets this one. An issue opened with the token could start such an app as if the owner had asked.
5. Create a fine-grained GitHub token on the owner's account, limited to this one repo, with an expiry date. Permissions: Contents read, Issues write, Pull requests read. GitHub is expected to add Metadata read. Nothing else. It goes into the relay's secrets and nowhere else.
6. Create the relay (see "The relay") and give sessions its address and key.
7. Keep the owner's full access away from sessions:
   - The owner's command-line GitHub login on the computer must not reach the brain. Use a token limited to other repos, not a full login or a general SSH key.
   - The brain must be outside the repository access of the owner's Claude GitHub connection (V-3). Not attaching it is not enough: a cloud session can have a tool that adds any repo the connection reaches.
   - No Claude session has a Cloudflare login, deploy token or connector that can change the relay (V-28).
   - The owner merges only in a browser or the GitHub phone app, and never edits `main` directly.

### What the GitHub token can do

It acts **as the owner**, within its permissions (S30 confirms):

- **Can:** read facts and who merged them. Open, edit, comment on, label and close issues, and perhaps delete them. The relay offers only part of this.
- **Cannot:** change files, branches, workflows or settings, open or merge a pull request, or reach another private repo.

So an issue made through the relay looks like the owner's. **No issue, comment or label ever counts as acceptance. Only the merge does**, and the merge is trustworthy only because neither the relay nor any session can merge.

### Leftover risk, stated plainly

- **An agent that gets hold of the owner's full GitHub access can still accept its own suggestion, and nothing will flag it.** Ways: a command-line login or SSH key that still reaches the brain, a stolen browser session, or a tool that controls the owner's signed-in browser.
- **A wrong or changed relay can lie to every session** about facts and who accepted them. It can also give away the GitHub token or let anyone in. It still cannot merge or change the brain. Only a person with the owner's Cloudflare access can change it. No check in a session can catch a careful lie. `check` prints `main`'s commit id and the number of facts, so the owner can compare them with GitHub. That catches an old or careless copy, not a careful one.
- **A leaked session key** lets anyone on the internet read the whole brain, change or close suggestions, and use up workflow minutes until the owner changes the key.
- **Without a paid plan, nothing in GitHub blocks a change to `main` by the workflow or by the owner.** `check` flags it as `NOT ACCEPTED`, but the change is there until the owner fixes it.
- The owner could merge without reading. Text shown in chat comes through an agent, so the pull request's "Files changed" page is the version to trust.
- An agent can edit its own copy of the command or ignore its warnings. That misleads its own session. It does not change the shared brain.

### What S30 must prove

S30 uses two throwaway private repos with made-up facts, a proof workflow and a relay. No session ever holds the GitHub token, so the token's own limits are tested by the **proof workflow**, which gets the token as a repo secret and posts its results as an issue that the relay can list.

| # | Try | Pass | Run by |
|---|---|---|---|
| P1 | GitHub token pushes, force-pushes, creates a branch, and edits a file through the API | Refused | Proof workflow |
| P2 | GitHub token merges an open pull request by every API route, approves it, and turns on auto-merge | Refused, and `main` does not change | Proof workflow |
| P3 | GitHub token changes settings, collaborators, secrets or workflow files | Refused | Proof workflow |
| P4 | GitHub token starts, re-runs, cancels or turns off a workflow. The session sends text that tries to run commands | Refused. Only a review request starts a workflow. Hostile text comes back as plain text | Proof workflow and session |
| P5 | (a) Session looks for any way to the brain other than the relay: its own GitHub access, saved logins, git credentials, SSH, Claude's GitHub tools. (b) A cloud session tries to attach the repo by itself. (c) Session looks for any Cloudflare access that can change the relay | (a) None. (b) Refused, because the repo is outside the Claude GitHub connection. A prompt the owner could approve is a fail. If there is no such tool, that is recorded. (c) None | Session |
| P6 | Owner merges a pull request in a browser and another in the phone app | Works, and GitHub reports the owner as merger | Owner |
| P7 | Proof workflow pushes to `main` and merges a pull request. Owner edits `main` directly | All three can be told apart from P6 | Proof workflow, owner, session |
| P8 | Through the relay: read facts, history and who merged. Open, edit, list and close a suggestion. Open a review request | Works, and a pull request appears | Session |
| P9 | GitHub token reads the second private repo | Refused | Proof workflow |
| P10 | Relay is called with no key, a wrong key, an unknown path, and a repo name of the caller's choice | Refused | Session |
| P11 | Every reply from P8 and P10 is searched for the shape of a GitHub token | None found | Session |
| P12 | The made-up-token test of 23/12/2026 is repeated | Recorded, not pass or fail | Session |

**Two parts:**

- **Part 1, while the owner is away.** Cloud sessions opened from the web and from mobile, and from Claude Desktop if the owner has it with them. Needs a browser or phone only.
- **Part 2, at home.** P5, P8, P10 and P11 in the local terminal, and through Remote Control from Desktop and phone (V-29). Also a cloud session from Desktop, if part 1 missed it.

**What must pass before what:**

- S31 may start when **part 1 passes** for web and mobile and the owner says yes.
- Part 2 must pass **before S34 finishes and before any real fact goes in** (S35). It mainly tests whether the owner's computer still holds access to the brain, which does not affect the code in S31 to S33.

**Stop rule** when something fails:

- **P1 to P4, or P9:** the token or workflow is not safe. The fallback is option B, behind the same relay.
- **P5 or P6:** option B does not help. The owner chooses: drop that place, or stop the feature.
- **P7:** the alarm does not work, for A or B. The owner decides.
- **P8, P10 or P11:** fix the relay and run part 1 again. If it cannot be fixed, the owner decides.

**Fallback, option B** (options 3 and 8): one separate agent account with write access and a classic token, suggestions as branches, no review workflow. An agent's merge is flagged, not blocked. It would need the relay too, because a cloud session's GitHub credentials are replaced whichever token it has. B needs its own proof run, security review and new S33 tasks. None of that is planned here.

## Domains and their language

One domain, the brain. **Customer**: the owner of a group of projects. **Brain**: one customer's private repo. **Fact**: one accepted file on `main`. **Suggestion**: a proposed fact in an open issue. **Version**: a short fingerprint of a suggestion's text. **Review request**: an issue listing the suggestions, with versions, that the person said yes to. **Review workflow**: the code in the brain repo that turns a review request into a pull request. **Accepter**: a GitHub account whose merge counts as a person's yes. **Relay**: the service between sessions and one brain. **GitHub token**: the relay's limited access to that brain. **Session key**: what a session shows the relay. **Pointer**: a project's link to its brain. **Problem**: a reason a fact needs attention.

## The format

This is the contract. `capabilities/brain/FORMAT.md` defines it without mentioning the command, relay, issues or workflow, so a later web app can use it. Sample valid and invalid files sit beside the tests, for any other program to test against.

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
| `NOT CHECKED` | The history or the list of merges could not be read in full |
| `WORKFLOW DIFFERS` | About the brain, not a fact: its workflow files differ from this project's installed copies, or there is an extra workflow |

A fact can have several problems and all are listed. `find` never returns the text of a `MALFORMED`, `SECRET` or `NOT ACCEPTED` fact. It names the id and the problem. The other problems return the fact with a warning.

### Accepted facts

1. Read facts from `main` only, never from a working folder or another branch.
2. Read `main`'s history, with the list of fact files at each commit, and the merged pull requests with who merged each.
3. Go through `main` from oldest to newest, one step per change to `main` itself. A change is accepted only if it is the merge commit of a pull request merged by a **person's account** that was an accepter before that change. A workflow or app never counts, even if `brain.json` names it.
4. The first version of `brain.json` on `main` sets the starting accepters. Later changes to it count only if accepted.
5. A fact is accepted if the newest change to its file is accepted.

A direct push is flagged whoever made it, the owner included. To clear the flag, suggest the fact again with a new `checked` date and merge it. A fact removed by a direct push is listed as a note, not a problem. "Squash" and "rebase" merges are not merge commits and are flagged, which is why setup allows merge commits only.

## The relay

### What it offers

One file, `relay.mjs`, for one brain. The repo name is in the relay's settings, never in a request.

| Call | Does | Calls to GitHub |
|---|---|---|
| `GET /v1/about` | Repo name and relay version | 0 |
| `GET /v1/main` | Commit id, `brain.json`, every fact's text, and the fingerprints of the workflow files | 1 |
| `GET /v1/history?after=` | 50 commits: parents, and names and fingerprints of the fact files and `brain.json` | 1 |
| `GET /v1/merges?after=` | 100 merged pull requests: merge commit, who merged, person or app | 1 |
| `GET /v1/suggestions` | The oldest 100 open suggestions, and the total | 1 |
| `POST /v1/suggestions` `{id, text}` | Opens an issue titled `suggest: <id>` | 1 |
| `PUT /v1/suggestions/N` `{id, text}`, `POST /v1/suggestions/N/close` | Changes or closes issue N, only if it is a suggestion | 2 |
| `POST /v1/reviews` `{take: [{number, version}]}` | Opens an issue titled `brain-review`, 20 at most | 1 |
| `GET /v1/reviews/N` | The pull request made from review request N | 1 |

- **Fixed queries.** Each call is one written-in GitHub query. The caller supplies only a page marker, an issue number, a fact id, a version and fact text, each checked against a strict pattern. There is no general forwarding, and no comment, label, delete or merge call.
- **It does little.** It checks the key, sizes and secret pattern, then passes GitHub's reply on. Reading, matching and deciding what is accepted happen in the command.
- **It returns no GitHub headers or error text**, only its own short messages. The command also refuses a reply that contains a GitHub query error. A reply containing the GitHub token is replaced by an error. It follows no redirects, stores nothing and logs nothing.

### Does it fit the free limits?

From search extracts of Cloudflare's [limits page](https://developers.cloudflare.com/workers/platform/limits), 22 to 23/12/2026: 100,000 requests a day, 10 ms of processing and 50 outside calls for each request.

- **Outside calls:** two at most.
- **Processing:** the relay does not take GitHub's reply apart. Waiting for GitHub is not expected to count as processing time (V-25).
- **Requests:** a `find` needs `about`, `main`, and one call for each 50 commits and 100 merges. A brain with 100 commits needs about five.
- **Limit of this design:** the history reply grows with facts times commits. It suits a brain of a few hundred facts. S35-T2 records the time. If it gets slow, the next step is to read history through git, not to add a store.

### Session key

- One long random key per relay, 32 characters or more, made in a password manager. The relay refuses to work with a shorter one.
- Sent as `Authorization: Bearer <key>`. The relay hashes both keys and compares every byte, so the time taken gives nothing away. The key is checked before anything else, and before any call to GitHub.
- **Cloud:** a network secret in the settings of an environment used only for this brain's projects. The network is expected to add it to requests to the relay's host, so the session never sees it (V-23). If that does not work, use an environment variable, which the session can read.
- **Local:** the environment variable `BRAIN_KEY`.
- **To change it:** set the new key in the relay, then in the places that use it. Sessions fail with the "cannot reach" message in between. Change it at once if it may have leaked.
- **The address is public.** Anyone can call it, but gets nothing without the key. There is **no rate limit** of our own, because the relay stores nothing to count with. Someone without the key could use up the day's free requests, which makes the brain unreachable until they reset. It cannot cost money on the free plan (V-25).

### Host

`relay.mjs` has one function that takes a standard web request, the settings and a way to call out. A few lines at the end adapt it to Cloudflare Workers. Tests call the function directly. No npm package is used.

Settings in the Cloudflare dashboard: `BRAIN_REPO` (plain), `GITHUB_TOKEN` and `BRAIN_KEY` (secrets, which the dashboard is expected not to show again).

### How the owner deploys it

| Way | For | Against |
|---|---|---|
| **Paste one file in the dashboard** | Nothing connected and no deploy key exists. Only the owner's Cloudflare login can change the relay | Not confirmed to exist, or to work on a phone (V-24) |
| Connect a repo that Cloudflare deploys from | Works from a phone once set up. Merging deploys | Whoever can change that repo can change the relay. **Not this repo**, because sessions can reach it. It would be a separate private repo, outside the Claude GitHub connection |
| Deploy token as a network secret in a session | An agent could do it | **Refused.** A session that can deploy can read the relay's secrets by changing its code |

**Recommended: paste one file.** If that does not work on the owner's phone, use a separate private repo with Cloudflare connected to it alone. Paste only from this repo's `main`, after review.

If a session could redeploy the relay, it could misreport who merged, hand out the GitHub token and let anyone in. It still could not merge.

## Suggestions and the review workflow

### How a suggestion travels

1. **Suggest.** The command parses the fact and checks for secrets, then sends it. The relay checks size and secrets again and opens the issue. The body is the fact between two `~~~~` lines and nothing else. **Both checks run before GitHub sees the text**, because issue text, its edit history and notification emails keep it.
2. **Edit** changes the same issue, which gives it a new version.
3. **Reject** closes the issue.
4. **Yes in review** opens one review request, listing issue numbers with the versions shown.
5. **The workflow** reads the request and each issue, checks everything again, and opens one pull request. Its text closes the issues once merged.
6. **The owner merges.**

`review` waits up to two minutes for the pull request and prints its link. After that it prints the review request's link and says GitHub has not finished.

### States

`Suggested` -> `InReview` -> `Accepted`, or `Rejected` from either of the first two. `InReview` goes back to `Suggested` if the pull request is closed without merging. The state is worked out from issues, pull requests and `main`, for display only. One function holds the legal moves. Only an accepter's merge leads to `Accepted`.

### The review workflow

This is the most sensitive part: it can write to the brain, and it reads untrusted text.

- **Starts** only when an issue titled `brain-review` is opened. GitHub is expected to run the default branch's version (V-16). There is no manual or other start.
- **Permissions:** contents write, pull requests write, issues read. No stored secrets.
- **Code:** `actions/checkout` of `main`, pinned by commit with saved credentials off, then one Python script. No other actions and nothing downloaded.
- **Untrusted text** is read by Python from GitHub's event file and the API. No issue text goes into a `run:` line, a shell command, a file name or a branch name. The only expression that touches it compares the title.
- **Checks:** the version matches, and the same parser, problem rules and secret pattern as the command. Any failure stops the whole request with no pull request.
- **Writes:** one function creates one commit on a new branch `review/<request number>`, holding only `facts/<id>.md` files. No code path updates `main`, merges, approves, or touches another folder.
- **The limit:** these rules are in our code, not enforced by GitHub, which would let this workflow write to `main`. `check` flags the result if it ever does.
- **Where it comes from:** Armature. `owner.sh new DIR` writes it for a new brain and `owner.sh update DIR` for a later version. The owner adds updates on a new branch and merges them. Sessions cannot change it. `check` shows `WORKFLOW DIFFERS` until brain and project match.

## Tiers and the APIs between them

1. **Command**, in the project at `.armature/brain/`: `python3 .armature/brain/brain.py <command>`, Python 3.9 or later, standard library only.

| Command | Does |
|---|---|
| `check` | Lists every problem and a total |
| `find "question"` | Prints matching facts |
| `suggest --file PATH` (`-` for standard input), `--edit NUMBER` to change one | Checks the fact, then opens or changes a suggestion |
| `review` | One at a time in the terminal: accept, edit, reject, skip |
| `review --list`, `review --accept NUMBER@VERSION --reject NUMBER@VERSION` | The same review without a terminal |
| `guide` | Prints how an agent should find, suggest and review |

   Exit codes: 0 fine; 1 problems found, or nothing matched; 2 refused; 3 cannot reach the brain.

2. **Logic**: plain Python functions with no network, clock or file access. Today's date, the history and the merge list are passed in. The command and the workflow share them.
3. **Relay**, on Cloudflare Workers. The calls are listed above.
4. **GitHub API**, called only by the relay and the review workflow.

### How a project points to its brain

- `.armature/brain.json`, committed: `{"schema": 1, "repo": "owner/name"}`. One value, checked against a strict pattern. A list, a second key or a link is refused.
- The relay's address comes from the environment variable `BRAIN_RELAY`, **not** from the project. Otherwise a pull request could change the address and collect the key.
- The command asks the relay which repo it serves and refuses if that differs from the pointer. So no flag or variable can lead a project to another brain.
- In a public project the pointer shows the brain's repo name. The installer says so. Do not put a customer's name in it.

### Access, the same in every place

- Every session uses the relay, local or cloud. The command never contacts GitHub, except in `check`, to test that the session **cannot** reach the brain directly.
- The command uses HTTPS only, follows no redirects, and never prints or saves the key or takes it as an argument.
- It keeps no copy of the facts. If `main` changes while it is reading, it starts again once, then refuses.
- It checks each fact's text against the fingerprint GitHub gave, which catches text changed by accident on the way.
- With no address, key or network, every command prints: `This session cannot reach the brain (owner/name). Do not guess. Ask the owner.` It exits 3 and names what is missing, without the key.
- In a local sandboxed session the relay's address asks first. This design does not widen the template's allowed list.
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
- Facts are never run, put in a shell or used to choose a branch or repo. The only file name taken from one is its checked id.
- The same printing is used for suggestions in `review`. A suggestion with a secret is named, not shown.
- Leftover: plain words can still sway an agent. The owner's reading before merge is the main defence.

### Review in chat

`review --list` prints each suggestion with its text, trust, source, number and version. The agent asks about them one at a time, with question cards where they exist and numbered text where they do not (V-10). "Edit" means the agent sends the changed text through `suggest --edit` and shows it again. The agent then runs `review --accept ... --reject ...` and gives the merge link.

The version ties a yes to the text that was shown. If the suggestion has changed since, the command and the workflow both refuse it. A made-up yes from an agent only leads to a pull request. The merge is still the owner's.

## Ports and adapters

| Port | Adapters |
|---|---|
| Storage: the brain, seen by the command | `relay.py`: a real relay, or a fake in tests |
| Storage: GitHub, seen by the relay | The call-out function passed to `relay.mjs`: real, or a fake in tests |
| Storage: GitHub, seen by the review workflow | `github.py`: real, or a fake in tests |
| Platform: relay host | The Cloudflare lines at the end of `relay.mjs` |
| Platform: terminal | Python input. Tests use the existing `tests/pty_run.py` |
| Scheduler | n/a. Nothing is timed. GitHub starts the workflow |

## DRY: one home for each rule, contract or constant

| Knowledge | One home | First task | Reused by |
|---|---|---|---|
| Relay calls, GitHub queries, key check, suggestion and review request wrapping | `capabilities/brain/relay.mjs` | S30-T1, S30-T2 | command, through its replies |
| Address, key, "cannot reach" message | `capabilities/brain/relay.py` | S30-T4 | all commands, proof script |
| Looking for other access to the brain | `capabilities/brain/access.py` | S30-T4 | proof script, `check` |
| Secret pattern | `install.sh` (existing). `relay.mjs` and `secret-pattern.txt` carry copies, because the relay is one pasted file. A test fails if any differs, as the repo does for its deny lists | S30-T2 | relay, `check`, `suggest`, `review`, workflow |
| Size limits | `fact.py`. The relay's copy is held equal by the same test | S31-T1 | all commands, relay, workflow |
| Fact format in words | `capabilities/brain/FORMAT.md` | S31-T1 | README, web app |
| Parsing, printing back, dates | `capabilities/brain/fact.py` | S31-T1 | all commands, workflow |
| Problems and their wording | `capabilities/brain/problems.py` | S31-T2 | all commands, workflow |
| Accepted or not, and suggestion moves | `capabilities/brain/accept.py` | S31-T3 | `check`, `find`, `review` |
| Pointer rules and reading `main` | `capabilities/brain/store.py` | S31-T4 | all commands |
| Safe printing of fact text | `capabilities/brain/show.py` | S31-T5 | `check`, `find`, `review` |
| Matching | `capabilities/brain/match.py` | S32-T1 | `find` |
| Reading a suggestion or review request, version | `capabilities/brain/suggestion.py`. Relay and Python tests share one set of sample issues, so the two sides cannot drift | S33-T1 | `suggest`, `review`, workflow |
| GitHub calls made by the workflow | `capabilities/brain/github.py` | S33-T4 | workflow |
| List of files that go into a brain repo | `capabilities/brain/repo-files.txt` | S33-T5 | `check`, `owner.sh` |
| Install, record, status | `cap.sh` (existing) | n/a | S34-T1 |

`rag` also reads `dd/mm/yyyy`. Both call Python's date function. `rag` is packaged separately, so no code is shared.

## Data stores and transaction boundaries

- **`main` in the brain repo**: the only store of facts. One merge is one transaction.
- **Issues in the brain repo**: suggestions and review requests. Never read as facts.
- **Relay and command**: store nothing.
- `suggest` makes one relay call. A failure leaves nothing behind.
- `review` closes rejected issues, then opens the review request. If it stops part way, the accepted suggestions are still open.
- The workflow writes one commit on one new branch, then opens the pull request. If it stops between the two, the branch is left over and `main` is unchanged.

Events: n/a inside the code, one domain. Opening a review request is the only GitHub event used.

## How to run it

n/a. Proof is test output from `bash tests/run-all.sh`, plus the owner's runs recorded in S30-T5, S30-T6, S34-T3 and S35-T2.

## Slices in build order

Commits are 400 lines or fewer, tests included. New scripts start with no comments. The comment ratchet does not count `.mjs` files, so reviewers check that one. Each slice ends with `bash tests/run-all.sh` passing. Automated tests use fakes, never a real account. None of these slices depends on S1 to S29.

**[owner]** marks a task that needs the owner's accounts, devices or approval. No task touches this repo's `.claude/`, `.github/`, `CLAUDE.md` or `template/`.

### S30 Relay and merge proof (stop here if it fails)

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S30-T1 | Relay: key and reads | `capabilities/brain/relay.mjs`, `tests/brain/relay_test.mjs`, `tests/brain_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md`. `about`, `main`, `history`, `merges`. Uses Node's own test runner. In CI a missing Node fails the test. Locally it is skipped with a message | 370 | AC-77, AC-78, AC-81 | Any key but the right one gets the same refusal and makes no GitHub call. For any request, GitHub is only ever asked one of the fixed queries about the one repo. For any GitHub reply, the token is never in what comes back |
| S30-T2 | Relay: suggestions and reviews | Same relay and test files, drift check in `tests/brain_test.sh`, sample issues in `tests/brain/samples/` | 320 | AC-75, AC-76, AC-79, AC-81 | Any text over the limit or matching the secret pattern makes no GitHub call. Only issues that are suggestions can be changed or closed. No request leads to a merge, file, comment, label or delete call |
| S30-T3 | Proof workflow | `capabilities/brain/proof/{proof.yml,proof.py}`, `tests/brain/test_proof.py`. P1 to P4 and P9 with the GitHub token, the workflow's part of P7, and a pull request for a review request. Posts results as an issue. Refuses a repo whose name does not end in `-brain-proof` | 360 | AC-76, AC-77, AC-78 | Any unexpected reply is a fail, never a pass. The token never appears in results or logs |
| S30-T4 | Relay client and proof script | `capabilities/brain/{relay.py,access.py,prove.py}`, `tests/brain/{test_relay.py,test_prove.py}`. P4, P5(a), P7, P8 and P10 to P12. Refuses unless the relay's repo ends in `-brain-proof` | 390 | AC-76, AC-77, AC-81 | The key never appears in arguments, output or errors. A redirect or malformed reply is an error, never a pass |
| S30-T5 | Proof run, part 1 **[owner, by browser or phone]** | `docs/spikes/s30-merge-proof.md`. P1 to P12 in cloud sessions from web and mobile, and Desktop if there. The session tries P5(b), P5(c) and Claude's own GitHub tools, because a script cannot. Records every V claim it settles, with evidence or "unknown". No key, token, address, account or repo name | 130 | AC-76, AC-77, AC-78, AC-81 | n/a: a recorded run |
| S30-T6 | Proof run, part 2 **[owner, at home]** | Same file. Local terminal, and Remote Control from Desktop and phone | 60 | AC-76, AC-81 | n/a: a recorded run |

Checked at the end of S30 part 1: P1 to P12 (AC-76 and AC-77 at GitHub level, AC-78 for the token, AC-81 for cloud access) by S30-T5. **The owner approves before S31 starts.** S30-T6 may run later, but before S34 finishes.

### S31 Fact format and check

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S31-T1 | Fact format and parser | `capabilities/brain/{FORMAT.md,fact.py}`, `tests/brain/{test_fact.py,samples/}` | 380 | AC-71 | Parse then print gives the same bytes for any valid fact. Any bytes give a fact or a named error, never a crash. A date is accepted only if it prints back the same. Changing any one field to a bad value is refused |
| S31-T2 | Problem rules | `capabilities/brain/{problems.py,secret-pattern.txt}`, `tests/brain/test_problems.py`, `tests/brain_test.sh` (drift check for the pattern and size limits) | 280 | AC-72, AC-79 | Every fact with a planted problem is flagged with it, whatever else is wrong. A planted secret never appears in any output. Only an assumption may lack a source. Moving today forward never clears `OUT OF DATE` |
| S31-T3 | Acceptance rule | `capabilities/brain/accept.py`, `tests/brain/test_accept.py`. The history walk and the suggestion moves | 280 | AC-76, AC-77 | For any history, a fact is accepted only if its newest change is a pull request merge by a person who was an accepter before it. A direct push, workflow or app never counts. An unaccepted change never adds an accepter. No order of issue events reaches `Accepted` |
| S31-T4 | Pointer and reader | `capabilities/brain/store.py`, `tests/brain/test_store.py`. One pointer, repo match, all pages, `main` changing while reading, text against fingerprint | 260 | AC-78, AC-81 | Any pointer that is not exactly one valid repo is refused, and so is a relay for another repo. A missing page gives `NOT CHECKED`, never "accepted". An access failure never returns facts |
| S31-T5 | The check command | `capabilities/brain/{brain.py,show.py}`, `tests/brain/test_check.py`. Also prints `main`'s commit id, and warns when `access.py` finds another way in | 270 | AC-72, AC-77, AC-79 | Exit 0 only when there are no problems. Totals add up. Every printed line of fact text starts with `| ` and has no control or hidden character |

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
| S33-T1 | Suggest a fact | `capabilities/brain/{suggestion.py,brain.py}`, `tests/brain/test_suggest.py`. Reading an issue, version, `suggest` and `--edit` | 280 | AC-75, AC-79 | A suggestion read back gives the same fact and version. Any issue text gives a suggestion or a named error. A malformed fact or one with a secret sends nothing |
| S33-T2 | Review without a terminal | `capabilities/brain/{review.py,brain.py}`, `tests/brain/test_review.py`. `--list`, `--accept`, `--reject`, review request, wait for the link | 330 | AC-76, AC-81 | For any set of choices, the request lists exactly the ones said yes to, at the versions shown. A changed version is refused |
| S33-T3 | Review in the terminal | `capabilities/brain/{review.py,brain.py}`, `tests/brain/test_review_tty.py`. Accept, edit, reject, skip. Edit opens the owner's editor and checks the result | 220 | AC-76, AC-81 | The same choices give the same result as S33-T2. End of input or Ctrl-C counts as skip for all that remain |
| S33-T4 | Review workflow code | `capabilities/brain/{apply.py,github.py}`, `tests/brain/test_apply.py` | 370 | AC-76, AC-77, AC-79 | For any issue text, the only writes are one new `review/` branch holding only checked `facts/<id>.md` files, and one pull request. Never a call that updates `main`, merges or approves. Any failed check means no writes |
| S33-T5 | Review workflow file and its check | `capabilities/brain/{brain-review.yml,repo-files.txt,brain.py}`, `tests/brain/test_check.py`, `tests/brain_test.sh`. `WORKFLOW DIFFERS`. Text checks on the workflow file: start, permissions, pinned action, no issue text in a `run:` line | 200 | AC-76, AC-77 | Any changed, missing or extra workflow file is reported |

Checked at the end of S33: AC-75 (T1), AC-76 (T2 to T5, with the S30-T5 record).

### S34 Install and use everywhere

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S34-T1 | Capability and installer | `capabilities/brain/{capability.json,install.sh}`, `tests/brain_install_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md`. Scope `project`. `install --repo owner/name`, `status`, `uninstall`, and `check`, which asks for `--repo` when no pointer exists. Copies the command into the project and prints the `CLAUDE.md` lines | 330 | AC-78 | Installing twice equals once. A second, different brain is refused until the first is removed. Uninstall removes only unchanged files it wrote, never the brain |
| S34-T2 | Owner's brain files | `capabilities/brain/owner.sh`, `tests/brain_install_test.sh`. `new DIR` and `update DIR` write the brain repo's files to a folder and contact nobody | 160 | AC-76, AC-78 | `update` never touches `facts/` or `brain.json`. The files written are exactly those in `repo-files.txt`, plus `brain.json` for a new brain |
| S34-T3 | Proof in every place **[owner]** | `docs/plan/evidence/brain-places.md`. Check, find, suggest and review, with the real workflow on a proof repo, in the local terminal, through Remote Control, and in cloud sessions from the web, Desktop and mobile. Hostile issue text once. One session without access | 90 | AC-76, AC-77, AC-81 | n/a: a recorded run |
| S34-T4 | Guide and owner steps | `capabilities/brain/{README.md,guide.txt,brain.py}`, `capabilities/README.md`, `README.md`, `tests/brain_install_test.sh`. GitHub and relay setup, one relay, token and key per brain, changing a key or token, relay and workflow updates, a leaked secret, a `NOT ACCEPTED` fact, leftover risk | 320 | AC-74, AC-75, AC-78, AC-81 | n/a: text. Example checks only |

Build order: T1, T2, T4, then T3. S30-T6 must also have passed.

Checked at the end of S34: AC-78 (T1, T4, with P9 from S30-T5), AC-81 (T3, with S30-T6).

### S35 Armature's own brain

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S35-T1 | First brain **[owner]** | The private brain repo (outside this repo), its relay and this repo's pointer. The owner deletes the proof repos, their token and the proof relay, creates the real ones with new secrets, an agent suggests the first facts and the owner merges them | 40 here | AC-76, AC-78 | n/a: setup |
| S35-T2 | Ten questions and three unknowns **[owner writes and marks them]** | `docs/plan/evidence/brain-questions.md`. A fresh session in an empty project that holds only the pointer and command, so it cannot read Armature's files. Records counts, the time a `find` takes, and whether each miss was matching or answering. No question or fact text, because this repo is public | 60 | AC-80 | n/a: a measured run |

Checked at the end of S35: AC-80 (T2). The four-week upkeep measure starts here and stays with the owner.

### AC coverage

| AC | Tasks |
|---|---|
| AC-71 | S31-T1 |
| AC-72 | S31-T2, S31-T5 |
| AC-73 | S32-T1, S32-T2 |
| AC-74 | S32-T1, S32-T2, S34-T4 |
| AC-75 | S30-T2, S32-T2, S33-T1, S34-T4 |
| AC-76 | S30-T2 to T6, S31-T3, S33-T2 to T5, S34-T2, S34-T3, S35-T1 |
| AC-77 | S30-T1, S30-T3 to T5, S31-T3, S31-T5, S32-T2, S33-T4, S33-T5, S34-T3 |
| AC-78 | S30-T1, S30-T3, S30-T5, S31-T4, S34-T1, S34-T2, S34-T4, S35-T1 |
| AC-79 | S30-T2, S31-T2, S31-T5, S33-T1, S33-T4 |
| AC-80 | S35-T2 |
| AC-81 | S30-T1, S30-T2, S30-T4 to T6, S31-T4, S32-T2, S33-T2, S33-T3, S34-T3, S34-T4 |

## Setting up part 1

For the owner, in a browser or on a phone. No Claude session does any of this. Start once S30-T1 to T4 are merged, so the files come from this repo's `main`.

1. **GitHub, two private repos.** One name ends in `-brain-proof`, the other is any name. Tick "Add a README" for both.
2. **Claude's GitHub connection.** Check it is limited to chosen repos and includes neither of these.
3. **In the `-brain-proof` repo, add two files.** Use "Create new file", type the full name, and paste from `capabilities/brain/proof/`: `.github/workflows/proof.yml` and `.github/brain/proof.py`.
4. **Same repo, Settings.** Under Actions, let workflows create pull requests. Under General, allow merge commits only.
5. **Make the GitHub token.** Fine-grained, only the `-brain-proof` repo, expires in 30 days. Contents read, Issues write, Pull requests read.
6. **Same repo, Actions secrets and variables.** Add the token as the secret `PROOF_TOKEN`. Add the second repo's full name as the variable `PROOF_OTHER`.
7. **Make the session key.** 40 or more random characters from a password manager.
8. **Cloudflare.** Free account with two-factor sign-in. Create a Worker, open its code editor, and replace everything with `capabilities/brain/relay.mjs`. Add `BRAIN_REPO` (the `-brain-proof` repo's full name), and the secrets `GITHUB_TOKEN` and `BRAIN_KEY`. If the editor does not work on the phone, stop and say so.
9. **Claude, a new cloud environment just for this brain.** Do not use the Default one: every session in an environment can use its keys, whatever project it is for. Allow the relay's host. Set `BRAIN_RELAY` to its `https://` address. Add a network secret for that host: header `Authorization`, value `Bearer ` and the key. If network secrets are not offered, set `BRAIN_KEY` as a variable and say so.
10. **Run it.** Start a new cloud session on this repo, in that environment, from the web and ask for "S30 proof, part 1". Then do the same from the phone. In the proof repo, open Actions and run the proof workflow once. When asked, merge one pull request in the browser and one in the phone app, and edit one file on `main`.
11. **Afterwards.** Delete the `PROOF_TOKEN` secret. Keep the repos and relay for part 2. If part 2 is after the token expires, make a new one.

Never paste the token or key into a chat.

## Still to verify

S30-T5 settles these unless another task is named. V-1, V-2 and V-7 were about the paid rule and are dropped. V-13 and V-14 are tested by the proof workflow.

| Id | Claim | What settles it |
|---|---|---|
| V-3 | The brain can be kept out of the owner's Claude GitHub connection, so a session cannot reach or attach it | P5 in each cloud session, and Claude's docs on GitHub access |
| V-4 | A cloud session cannot use its own GitHub token. Found for a made-up token on 23/12/2026. The relay does not depend on the answer | P12 records it again |
| V-5 | GitHub reports who merged, the same way for browser and phone | P6 |
| V-6 | GitHub signs button and API merges alike. Background only | Not tested. It explains why option 6 was not chosen |
| V-8 | GitHub's terms and token limits for a separate agent account. Matters for option B and OI-2 | Checked in part below |
| V-9 | A variable in a cloud environment's settings reaches the command, and who else can see it | P8, and Claude's cloud environment docs |
| V-10 | Question cards appear in cloud sessions opened from Desktop and mobile | S34-T3. The fallback is numbered text |
| V-11 | Cloud sessions opened from Desktop and mobile have the same access as those from the web | Running the proof in each |
| V-12 | A local sandboxed command receives `BRAIN_RELAY` and `BRAIN_KEY`, and can use the relay once the owner allows it | S30-T6 |
| V-13 | Merging needs Contents write, so this GitHub token cannot merge by any route | P1, P2 |
| V-14 | Pull requests read is enough to see who merged, and whether it was a person or an app | P7, P8 |
| V-15 | A private repo on the Free plan lets a workflow open a pull request. If not, the fallback is a link where the owner opens it | P8 |
| V-16 | An opened issue runs only the default branch's workflow, and the GitHub token cannot start, change or stop one in any other way | P3, P4 |
| V-17 | A push or merge by the workflow is reported as the workflow's, never the owner's | P7 |
| V-18 | A workflow's own access cannot change workflow files | P7 |
| V-19 | The GitHub token reaches only its one private repo | P9 |
| V-20 | Issue text comes back unchanged, and how long edits are kept | P8 |
| V-21 | The free workflow minutes below apply to the owner's account, and a skipped run uses none | The owner's billing page after S30-T5 |
| V-22 | GitHub's "Create new file" page accepts a name starting with `.github/`, on a phone | Setup step 3 |
| V-23 | A cloud environment can hold a network secret for one host, sent as an `Authorization` header and never visible to the session | Setup step 9, P8 and P10. The fallback is a variable |
| V-24 | The Cloudflare dashboard lets the owner paste a Worker's code, on a phone | Setup step 8. The fallback is a separate private repo |
| V-25 | The free limits are as listed, waiting for GitHub is not counted as processing, and passing a limit stops the relay instead of costing money | P8, and Cloudflare's limits page read in full |
| V-26 | GitHub's query service accepts this kind of token and gives the file list at each commit, in one call per page | P8 |
| V-27 | The CI machine already has Node with its own test runner | The first CI run of S30-T1. If not, adding it needs the owner's approval, because it changes `.github/` |
| V-28 | No Claude session has a Cloudflare connector or login that can change the relay | P5(c), and the owner's connector list |
| V-29 | A Remote Control session from Desktop or phone runs on the owner's computer, with the same access as the local terminal | S30-T6 |

### Checked on the web 22 to 23/12/2026

Read as search extracts, not full pages:

- GitHub [Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions): 2,000 minutes a month for private repos on the Free plan, with a default US$0 spending limit.
- GitHub [terms](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service): no more than one free machine account beside a free personal account.
- GitHub [token docs](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens): a fine-grained token cannot be used where the account is only an outside or repository collaborator. The older classic token is not limited to one repo.
- Cloudflare [Workers limits](https://developers.cloudflare.com/workers/platform/limits): the figures under "Does it fit the free limits?".

## Open items

**OI-1: keeping customers' brains apart.** Each brain has its own relay, GitHub token and session key. If P9 passes, neither the token nor the key of one customer reaches another's brain, AC-78 holds for any number of customers, and this item closes with part 1. It stays open if P9 fails or option B is used. Trigger then: before a second customer's brain is created.

**OI-2: brains for a team.** Trigger: before anyone other than the repo's owner uses a brain. It does not block S30 to S35.

- With the relay, a teammate's sessions can read and suggest without a GitHub token of their own. But one shared key cannot show who suggested what, and everything looks like the owner's.
- A second accepter still needs GitHub access to the repo. Older versions of GitHub's [permission docs](https://docs.github.com/en/enterprise-server@3.17/repositories/managing-your-repositorys-settings-and-features/repository-access-and-collaboration/permission-levels-for-a-personal-account-repository) say a personal account's repo has one owner. The current page was not checked. An organisation is the alternative. Its rules and cost were not checked.

**OI-3: a paid GitHub plan later.** A rule on `main` would block, not just flag, a faulty workflow or a direct push. Trigger: before any customer's data goes in, or if `check` ever flags a change by the workflow.

## CI and deploy

- The new tests join `tests/run-all.sh`, so the existing CI job runs them with no workflow change, secret or real account. This relies on Node being on the CI machine (V-27).
- **The relay is deployed by the owner, by hand, and never by CI or a session.** `about` shows its version. The command refuses a relay too old for it and says to update.
- The review workflow is stored here as a plain file outside `.github/`, so it never runs in this repo.

## Cost estimate

| Item | Figure | Source |
|---|---|---|
| GitHub plan | Free plan | Owner, 22/12/2026 |
| Cloudflare Workers | Free plan: 100,000 requests a day listed | Workers limits page above, V-25 |
| Review workflow | One run per review. 2,000 minutes a month listed for private repos on the Free plan, with a default US$0 spending limit. Length of a run unknown until S30-T5 | Actions billing page above, V-21 |
| CI for this repo | Expected free, because the repo is public | `docs/spikes/s10-native-features.md`, section 9 |
| Claude usage for the proof runs, S35-T2 and agent build time | unknown | Not measured |
| New dependencies | No packages. Node runs the relay's tests. The workflow uses `actions/checkout`, already used here | `.github/workflows/test.yml` |

If workflow minutes run out, reviews wait until they reset and facts can still be read. If the relay's requests run out, nothing works until they reset.

## Decisions

Agreed by the owner on 22/12/2026: one brain per customer; a private repo; plain files; terminal review one at a time and chat review in cloud sessions; the final yes is a merge in GitHub; no passphrase; Armature's own brain is the first test.

Answered by the owner on 22/12/2026, in chat:

- BQ-1: **option A, with option B as the fallback**.
- BQ-2: **no paid plan**: "I don't want a paid plan option to begin with".
- BQ-3: The owner's own access stays out of every Claude session, and they merge only in a browser or the GitHub phone app. With the relay, no session holds any GitHub token for the brain, so this now has no exception.
- BQ-4: Replaced by BQ-5.
- BQ-5: The leftover risk of the free design is accepted for Armature's own brain, on condition that S30 passes. Look again before any customer's data goes in.
- BQ-6: The changed security answers and risks were agreed on the same terms. The relay changes some of them again (BQ-7).

Answered by the owner on 23/12/2026, when offered their own computer first (1), a go-between service (2) or attaching the brain (3): "1 and 2 please. I'm not home for another week and would be good to test before I am". So the relay and cloud sessions are proved first, and the local terminal and Remote Control when the owner is home.

Made in this design:

- BR-1: An opt-in capability with scope `project`. No reason was found to put it in the base install.
- BR-2: The command is copied into the project, because a cloud session has only the project's files. A session never runs code from the brain repo.
- BR-3: A strict parser for a small format, not a YAML library. This avoids a dependency and odd YAML behaviour.
- BR-4: Accepted means an accepter's merge on `main`, asked of GitHub, through the relay, each time. No saved answer, issue, comment or label is trusted.
- BR-5: Facts whose text may be harmful or was never accepted are named, not shown.
- BR-6: The setup menu is not extended for a repo name. The manifest's `check` command names the flag to use.
- BR-7: No `list` command and no retire command until a need is shown. The owner can delete a fact in GitHub, on a new branch with a pull request.
- BR-8: One review request starts one workflow run. Labels are not used, because each could start a run and none can be trusted.
- BR-9: The workflow has no permission to write issues. If a check fails, the pull request does not appear and `review` points to the request.
- BR-10: One path. Local sessions use the relay too, so there is one thing to test and no GitHub token on the owner's computer.
- BR-11: The relay reads history through GitHub's query service, not git. It needs only plain HTTPS from a session, and git from a cloud session is untested.
- BR-12: The relay's address is not in the project, so a pull request cannot redirect the key.

## OPEN QUESTIONS

Also on the decision page, `docs/plan/archive/architecture-brain-relay.html`.

- BQ-7: Do you agree to the relay's risks and the changed security answers in `docs/plan/security.md`? A wrong or changed relay could give sessions false facts, and a leaked session key would let anyone read the brain until you change it. Neither can merge. Recommended: accept for Armature's own brain, if S30 part 1 passes, and look again before any customer's data goes in.
- BQ-8: May the relay's tests use Node's built-in runner with random cases, instead of `fast-check`, which `CLAUDE.md` asks for? Recommended: yes, for this one file. It keeps the repo free of npm packages. The cost is that a failing case is not automatically made smaller.
- BQ-9: May the intent's "Platform" line say that a small relay sits in front of each brain? Recommended: yes. The relay stores nothing and is not a database or search server, so scope does not change, but the intent names only a Git repo.
