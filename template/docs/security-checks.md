# Security checks in CI

These run in the `security` job of `.github/workflows/ci.yml`, plus one step in the `rust` job. Together they defend the project, and the agents that build it, against traditional and AI-based attacks. The design is in the factory's `docs/active-security-design.md` (layer L0).

| Check | Blocks the merge? | What it catches |
|---|---|---|
| `check-hidden-unicode.sh` | Yes | Bidi controls, tag characters and variation selector supplement characters in any tracked text file. In instruction files it also catches zero-width characters, soft hyphens and invisible operators. Instruction files are `CLAUDE.md`, `AGENTS.md`, `.mcp.json`, anything under `.claude/`, `.github/` or `docs/plan/`, and any `.md`, `.mdc` or `.txt` file. These characters can hide instructions from a human reviewer while an agent still reads them (the "Rules File Backdoor"), or make code read differently from how it compiles ("Trojan Source"). Each report is one line: a control, bidi, zero-width or other default-ignorable character in a file name is shown escaped, such as `\x0A` for a newline, and so is every `::` or `##[`, which could start a CI workflow command. A real PNG, JPEG, GIF, WebP or PDF is not checked for any of them, in any folder: both its name (`.png`, `.jpg`, `.jpeg`, `.gif`, `.webp` or `.pdf`, in any letter case) and its first bytes must say the same type. So a text behind those first bytes, in a file named to match, is not checked either. A file that `.gitattributes` gives a `working-tree-encoding` is not skipped as an image or PDF. An SVG is text and is checked. Outside instruction files, any other file is skipped as binary only when Perl counts it as binary and it has a NUL byte in its first 8000 bytes. |
| `check-hidden-unicode.sh`, what is read | Yes | The checkout. A tracked file that `.gitattributes` makes git check out in another encoding (`working-tree-encoding`) is read twice: from git's index, which is the text the commit holds, and from the checkout, which is what a tool on that machine reads. A character found at the same place in both is reported once. Attributes are read from both the index and the checkout. The checkout of such a file is read with its NUL bytes and any UTF-16 or UTF-32 byte order mark removed, so text stored in those encodings is checked as plain text, line breaks included. Non-English text, emoji and accented letters stored that way can then be reported by chance; if that happens, store the file as UTF-8. The check fails if it cannot read the index. A run with no file list does not check inside a submodule: it names each submodule under a folder named `.github` or `.claude` and still passes. |
| `check-hidden-unicode.sh`, line breaks | Yes | A carriage return (CR) with no line feed (LF) after it, U+0085, U+2028 and U+2029, only in files inside a folder named `.github` or `.claude`, at any depth. YAML readers and other tools can end a line at these while editors, diffs and line-based checks do not, so text after one can act as a line of its own that a reviewer reads as part of the line before. Windows line endings (CRLF) pass. A file that Perl counts as binary and that has a NUL byte in its first 8000 bytes is skipped for these four characters unless it is `.yml` or `.yaml`. Folder names are case-sensitive. One NUL byte near the start of a file is enough for Perl to count it as binary, so such a file, a script or an agent or skill `.md` file included, can go unchecked for them. A symbolic link is not followed: naming one prints a message, and the default run leaves it out silently. In a file committed as UTF-16 the other hidden characters and U+0085, U+2028 and U+2029 are missed. |
| gitleaks | Yes | Secrets anywhere in the git history, not only in the latest commit. Output is redacted. `gitleaks:allow` comments are ignored: to pass a made-up string, add its fingerprint to `.gitleaksignore`. |
| `check-new-deps.py` (pull requests only) | Yes | New direct dependencies in any `Cargo.toml` or `package.json` that the registry (crates.io or npm) does not have, or that were first published less than 30 days ago. An LLM can invent a package name, and an attacker can register it ("slopsquatting"). `npm ci` and `cargo` only check that a package exists. |
| `check-new-deps.py`, versions | Yes | Each version that `Cargo.lock`, `package-lock.json` or `npm-shrinkwrap.json` gains, transitive packages included, that was published less than 7 days ago, has no publish date, is not in the registry, or is not from crates.io or registry.npmjs.org. A hijacked maintainer can publish a bad version of a good package. |
| `check-new-deps.py`, sources | Yes | A URL, git or tarball source that a `package.json` newly gives a dependency or an override, because `npm ci` installs it even where the lock file shows the registry version. `jsr:` and protocols the script does not know are flagged too. |
| `cargo deny check bans licenses sources` | Yes | Crates from an unknown registry or a git source, `*` version requirements, and licences outside the allowlist in `deny.toml`. Vulnerability advisories stay with `cargo audit`. |
| Semgrep CE, `run-semgrep.py` (ruleset `p/default` and your own rules) | Fails the job: on a pull request for a new high-severity finding, and on every event for a scan that did not finish. | Common code flaws. High severity is `ERROR`, `HIGH`, `CRITICAL` or a severity the script does not know. A finding already on the base commit is not new. `INFO`, `LOW`, `MEDIUM` and `WARNING` are only listed. `nosemgrep` comments are ignored. Metrics are off. |

A failed `security` job does not stop a merge: only the `check` job is meant to be required (see Merge gate). So "Yes" above means the job goes red, as a warning to the person merging. If you edit `ci.yml`, keep the two Semgrep steps last in that job, and add no step there that runs after a failure: a scan stopped while it compares with the base can leave the checkout on the base commit. An event you add to the workflow, such as `merge_group`, gets the report-only step. An upgrade keeps a `ci.yml` you edited: until you replace the old Semgrep step with the two from the template, nothing blocks and your own rules do not run.

## When a check flags something

- **Hidden character.** Remove it. In code, write the character as an escape, such as `"\u{200D}"` in Rust or `"\u200D"` in TypeScript, so that it is visible. An emoji with a zero-width joiner is fine in code, but not in an instruction file. If a real case can't be written another way, leave that file out, as below.
- **Line break, also after an upgrade.** A project that passed before can start to fail if a file in `.github/` or `.claude/` holds one of these characters. The report gives the file, line, column and character; lines are counted by LF. For a lone CR in a text file, save it with LF or CRLF line endings (classic Mac files use CR alone). Do not do that to a binary file or a generated bundle, because it damages it: if you cannot edit a file, leave it out, as below. Delete U+0085, U+2028 or U+2029, or replace it with a space or a normal line break; in code, write it as an escape such as `"\u2028"`. A UTF-16 `.yml` or `.yaml` file with CRLF endings is reported too: save it as UTF-8. These are `.github/` and `.claude/` changes, so the owner reviews them.
- **Leaving a file out.** In the CI step that runs `check-hidden-unicode.sh`, use this command from the root of the repository, with your file in place of `path/to/file`. That is an owner-reviewed `.github/` change.

  ```sh
  set -o pipefail && git ls-files -z -- . ':(exclude,literal)path/to/file' | xargs -0 bash .github/scripts/check-hidden-unicode.sh --
  ```

  Add one `':(exclude,literal)…'` for each file to leave out; `literal` keeps `*`, `?` and `[...]` in a name from matching other files. A submodule is not a file the check can read, so exclude each submodule the same way or the command fails. The command exits non-zero when any file has a finding (`xargs` reports 123), and when git cannot list the files.
- **Secret.** Treat it as leaked: rotate it first, then remove it from the history. Deleting it in a new commit is not enough.
- **New dependency.** Check by hand that it is the package you meant: the name, the owner, the repository and the download count. Then add a line `cargo:<name>` or `npm:<name>` to `.github/new-dependency-allowlist.txt`. To change the 30-day limit, pass `--min-age-days N` in the CI step.
- **Version or source.** Wait until the day the check names, or have the owner add an exception to the same file. The failure message prints the line: fill in `<why>`.

  ```text
  npm:zod@3.99.0 | fixes CVE-2026-0000 | expires 02/01/2027 | remove when 3.99.0 is 7 days old
  ```

  - It clears that version only, for at most 30 days, until the pull request merges. It also clears the 7-day rule for the same version from the registry.
  - For another source, a missing `resolved` or a package's own shrinkwrap, the reason starts with the `from …` text printed.
  - Credentials and query strings print as `***`, so sources that differ only there match one line. Never write them in the file.
  - For a `package.json` source the spec stands for the version, wherever the file asks for it. A new package with a new version needs both kinds of line.
  - No line accepts, or is printed for, a tag beside a linked package (write a version range), an `integrity` that is not the registry's (fix the lock file), or an odd source that would print without its host or not read back.
- **No `resolved` in an npm lock file.** Delete the lock file and `node_modules`, then run `npm install --omit-lockfile-registry-resolved=false --before=<date 7 days ago>`. This resolves every version again and gives a large diff.
- **Semgrep finding** (`BLOCKED`, exit 1). The log gives the rule, severity, path and line, never the matched code. Fix it. For a false positive, the owner reads it and merges; it is then on the base and no longer counts as new.
- **Semgrep scan did not finish** (exit 2). This is not a finding, and not a pass. It fails on every event. Do what the message says: run the job again for a network or install failure.
  - `not checked  <path>`: Semgrep ran out of time or memory on the file, or a rule did not run. If it repeats, change the file, or have the owner list it in `.semgrepignore`, a protected file (see Merge gate). That file replaces Semgrep's built-in list of skipped paths, so other folders can start to be scanned. No rule then checks a listed file.
  - A rule that does not fit the pinned Semgrep version, such as one whose `min-version` is newer, makes every run exit 2. For a rule in `p/default`, this lasts until the version in `run-semgrep.py` is raised. A local rule like that can show as `test failed` on the rules beside it.
- **A local run that was killed** while it compared with the base can leave your branch on an older commit. When nothing is uncommitted or untracked, Semgrep moves the branch to the merge base with `git reset --hard` for that scan, then moves it back, so do not edit files during the run. `git reflog` shows your commit just below the `reset: moving to` line; `git reset --keep <that commit>` brings the branch back.
- **cargo-deny licence.** Add the licence to `allow` in `deny.toml` only if you accept its terms. For a git source, add it to `[sources] allow-git`.

## Your own Semgrep rules

Put rule files (`.yml` or `.yaml`) in `.github/semgrep/` at the top of the repository. The owner reviews them, as for everything under `.github/`. They run with `p/default`, and each rule needs a test beside it: a file with the same name and the language's ending, such as `no-eval.yml` and `no-eval.py`, with a `ruleid:` comment above a line that must match.

```yaml
rules:
  - id: no-eval
    languages: [python]
    severity: ERROR
    message: Do not use eval.
    pattern: eval(...)
```

```python
# ruleid: no-eval
eval(data)
```

The step fails, on every event, when a test fails, when a rule has no test or its test expects no match, or when Semgrep cannot load a rule. Where it can, the log names what to fix after `test failed`, `no test` or `not loaded`; a rule's name there starts with its folders, such as `github.semgrep.no-eval`. Each rule needs an id of its own: a repeated id is refused, in copies of a rule and in one rule written for two languages too. `mode: join` rules are not supported. Links in the folder are refused. Only files ending `.yml` or `.yaml` are read, and a rule in a file whose name starts with a dot can never pass. The log says how many rules were tested. Semgrep can also stop the tests without naming a rule; run `semgrep scan --test .github/semgrep` to see why. A YAML test file is named `<name>.test.yaml`. A test can pass for a rule that is wrong on your real code, for example through `paths`.

If `.github/semgrep/` is a Git submodule, the workflow's checkout leaves it empty, so your local rules do not run, and the only sign is that the line with the number of tested rules is missing.

A new rule blocks new matches only. Code already on the base that it matches is not counted as new, also in the pull request that adds the rule; runs on other events list it.

## Merge gate

The `check` workflow (`.github/workflows/check.yml`) runs `.github/scripts/check.sh` on every pull request, with a read-only token and no secrets. It fails a pull request that deletes, shortens or skips a test, or that adds a symlink pointing outside the repository (`no-outside-symlinks`) or a submodule. A pull request that changes a protected file waits for your approval (see below). The protected list is `PROTECTED` in `.github/scripts/check-patterns.sh`: anything under `.claude/` or `.github/`, `CLAUDE.md`, `CLAUDE.local.md`, `CODEOWNERS`, `REVIEW.md`, `.mcp.json`, `.gitmodules`, `.gitattributes`, `.semgrepignore` (at any depth), the Rust toolchain file, `docs/plan/plan.md` and `docs/plan/APPROVED`, and the same two files in each `docs/plan/items/<id>/` folder. A pull request that changes only unprotected docs passes. The workflow runs the base branch's copy of the script, so a pull request cannot weaken the check that judges it.

The workflow shows two results for each pull request:

- `tests-and-links` runs the check. It is red for a deleted, shortened or skipped test, an outside symlink or a submodule. When only protected files fail it, it stays green, and its log has the line `FAIL protected-untouched` naming them.
- `check` passes when `tests-and-links` passed and either no protected file changed or GitHub holds your approval for this run. When protected files changed, it first waits for you and shows as waiting. It fails otherwise, also when you reject, and its log or the run page says why.

On a pull request into any branch but the default one, the job is named `check (not the default branch)`, so a pass there never counts for the default branch. GitHub compares the two names ignoring case, so a branch that differs from the default only in case still gets the name `check`, and `check` fails there. A rule on such a branch must not require `check`, which never arrives there. Keep auto-merge off for a pull request that changes a protected file until you have approved it.

A green `tests-and-links` does not replace reading the protected files: it says only that tests and links are fine.

An upgrade never replaces your `CODEOWNERS`. If yours has no line for `.semgrepignore`, add `.semgrepignore @your-github-handle` by hand, with your own handle. The merge gate protects the file without that line.

**Public repositories: allow the check to start first.** Since 02/12/2026 GitHub blocks `pull_request_target` by default in public repositories unless an Actions policy allows it ([changelog](https://blog.github.com/changelog/2026-12-02-github-actions-will-block-pull-request-target-by-default-in-affected-public-repo/), [GitHub's documentation](https://docs.github.com/actions/how-tos/administer/control-workflow-execution)). While it is blocked, every "PR check" run on a pull request ends in `startup_failure` with no job, so there is no `check` result. Do these steps before you make `check` required, because a required check that never runs blocks every merge that does not use your bypass.

1. On GitHub, open the repository, then Settings, then Actions, then Policies.
2. Create a policy with any name, for example "Allow PR check".
3. Set enforcement to Active.
4. Limit the target to one workflow file, `.github/workflows/check.yml`.
5. Turn on "Restrict events" and allow only `pull_request_target`.
6. Leave "Restrict actors" and "Require lockfile" off.
7. Save.

**If you can't limit the policy to that one file, don't save it.** The event list is an allow list, so a policy that covers every workflow could block your project's other CI.

The changelog says that private and internal repositories aren't affected by this default.

A failing check blocks nothing until you make it required. The required job `check` is the one status check to name in the branch rule; set it once. `check` is still the only one of the two to require: `tests-and-links` is there to read, not to require. `check` is the only required job this guide names, so require your test jobs too, or a failed test does not block a merge.

1. On GitHub, open the repository, then Settings, then Rules, then Rulesets (or Branches, then Add branch protection rule, for a classic rule).
2. Target the default branch.
3. Turn on "Require status checks to pass" and add the job `check`. If it is not listed, open and close one pull request first: GitHub lists a check only after it has run once.
4. Turn on "Require a pull request before merging".
5. For a ruleset, the bypass list starts empty: add the Repository admin role to it, and nothing else. For a classic rule, leave "Do not allow bypassing the above settings" off, because turning it on stops even admins from merging a change that `check` fails.
6. Save.
7. Open `.github/CODEOWNERS` and replace the placeholder handle `@your-github-handle` on every line with your own GitHub handle or a team such as `@org/team`. Until you do, the file names nobody.

Whether a rule is enforced on a private repository depends on your GitHub plan: check GitHub's documentation for your plan.

**A project in a subfolder of a repository.** `check.sh` judges it like a project at the root, and also judges deleted or shortened tests, protected files and symlinks elsewhere in the repository. CI does not run it for you: GitHub loads workflows only from the root `.github/workflows/`, so the installed `<folder>/.github/workflows/check.yml` does not run and there is no `check` job from it. Copying that file to the root is not enough: it calls `.github/scripts/check.sh` from the root and passes no `--project`, so that project's `docs/plan/plan.md` and `docs/plan/APPROVED` would not be matched. Running the check from a root workflow has not been tested.

**Protected changes need your approval.** Set this up once, in the repository (check GitHub's [current steps](https://docs.github.com/actions/managing-workflow-runs-and-deployments/managing-deployments/managing-environments-for-deployment)):

1. Open Settings, then Environments, then New environment. Name it `protected-changes`.
2. Select **Required reviewers** and add yourself.
3. Leave **Prevent self-review** off if your own account also pushes the pull requests, or you cannot approve them.
4. Deselect **Allow administrators to bypass configured protection rules**, if offered.
5. Save the protection rules.

To approve: read the protected files in the pull request, open the waiting run for the newest commit (an older run may still show as waiting: reject it or leave it), choose **Review deployments**, tick `protected-changes`, then **Approve and deploy**. GitHub calls it a deployment; nothing is deployed. An approval belongs to one run, so a new push, or an edited title or description, needs a new one: approve last, just before you merge. Claude never approves.

Without this setup `check` stays red for protected changes: GitHub creates the missing environment with no reviewer, and `check` finds no approval. You then merge with admin bypass after reading the change: tick "Merge without waiting for requirements" (classic rule) or use your bypass entry in the ruleset. GitHub records each bypass. In private repositories, GitHub offers required reviewers only on some paid plans.

Agent sessions are denied the merge commands (`git merge`, `gh pr merge`) and force pushes; a plain `git push` is allowed, so the branch rule (steps 3 and 4) is what stops a direct push to the default branch. Those deny rules are prefix matches (see `docs/bash-sandbox.md`), so a session that holds your admin credentials could still bypass the rule or approve. Keep admin credentials out of agent sessions, and in a ruleset give bypass only to your own admin role, never to an app or bot.

**The first pull request that adds `check.yml` does not run it.** `pull_request_target` runs the workflow from the base branch, which does not have the file yet. Review that pull request by hand, then merge it; every pull request after it is checked.

## Limits

- The 30-day rule for new names covers direct dependencies only. Transitive versions get the 7-day rule from the lock files.
- A lock file in a submodule, or one the project does not commit, is not checked.
- A source that any `package.json` on the base already gives passes when another one adds it.
- `pnpm-workspace.yaml` (catalogs and overrides), `package.yaml` and `package.json5` are not read.
- A new package named with a plain range in `pnpm.packageExtensions` gets no 30-day lookup.
- The dependency check needs crates.io and registry.npmjs.org at CI time. If either cannot be reached, the step fails rather than passing.
- gitleaks is installed with `go install` at a pinned version, through the Go module proxy and checksum database. That needs Go on the runner. The GitHub-hosted Ubuntu image is expected to have it, and the step fails with a clear message if it doesn't. If the runner's Go is older than gitleaks needs, Go downloads the right toolchain itself.
- `p/default` comes from semgrep.dev and changes over time, so the same commit can get another answer on another day. If semgrep.dev cannot be reached, the step fails.
- A file Semgrep can only partly read is listed as `not fully checked` and does not fail the step. Semgrep also skips some paths and very large files by its own defaults.
- Semgrep can cut some data-flow analysis short on large code. The script does not say so.
- Semgrep and the rule tests share a limit of under 10 minutes. A repository too large for that fails the step.
- The allowlist and these scripts live under `.github/`, so the `inquisitor` always reports a change to them for the owner.
