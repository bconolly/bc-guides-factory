# Intent: stricter CI gates (FEAT-ci-gates)

Status: draft, 26/12/2026. Not approved. No code until the owner approves `plan.md`.

What the owner intends: make Armature's CI checks harder to pass by accident. Source: item 1 of `docs/plan/repo-review-proposal.md`, whose decisions the owner accepted on 25/12/2026.

## Users and who is affected
- Projects that install or upgrade Armature. Their pull requests get the stricter checks.
- The owner, who reviews exceptions, Semgrep rules and eval tasks.

## Problem
- `check-new-deps.py` checks only when a package was first published, and only for new direct names. A version published an hour ago passes, and so does any transitive package.
- The allowlist holds names only: no version, reason or expiry.
- Semgrep has never blocked anything. `continue-on-error` hides findings and failed scans alike.
- A `# nosemgrep` comment or a `.semgrepignore` file hides a finding. Tried on 26/12/2026 with Semgrep 1.189.0: both turn a finding into a pass.
- An agent can edit `docs/eval-tasks.md`, the list that judges the harness.

## Must-haves
- A locked version must be at least 7 days old (D-1).
- New high-severity Semgrep findings block. Old ones do not (D-2).
- A Semgrep scan that did not run fails (D-3).
- The eval task list is protected, and recording a result is not (D-4).

## Out of scope
- Running these checks in this repo's own CI, except the protected path for the eval list.
- `yarn`, `pnpm` and Python lock files. The template's CI uses `cargo` and `npm ci`.
- Risk levels, automatic updates and new paid services.
- Fixing findings a project already has.

## Platform
GitHub Actions on Ubuntu, Python standard library and Bash. No screens and no new dependency: Semgrep is already pinned at 1.189.0.

## Success measures
- Each hole in the Problem list has a test that fails when the hole is put back.
- Replaying recent merges of this repo blocks none. On 26/12/2026: 0 of 24.
- An installed project keeps its eval results and its existing allowlist lines after an upgrade.
