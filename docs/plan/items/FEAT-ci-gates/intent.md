# Intent: stricter CI gates (FEAT-ci-gates)

Status: approved by the owner, 26/12/2026. The eval file work was dropped on the owner's yes, 27/12/2026, and is on the backlog.

What the owner intends: make Armature's CI checks harder to pass by accident. Source: item 1 of `docs/plan/repo-review-proposal.md`, whose decisions the owner accepted on 25/12/2026.

## Users and who is affected
- Projects that install or upgrade Armature. Their pull requests get the stricter checks.
- The owner, who reviews exceptions and Semgrep rules.

## Problem
- `check-new-deps.py` checks only when a package was first published, and only for new direct names. A version published an hour ago passes, and so does any transitive package.
- The allowlist holds names only: no version, reason or expiry.
- Semgrep has never blocked anything. `continue-on-error` hides findings and failed scans alike.
- A `# nosemgrep` comment or a `.semgrepignore` file hides a finding. Tried on 26/12/2026 with Semgrep 1.189.0: both turn a finding into a pass.

## Must-haves
- A locked version must be at least 7 days old (D-1).
- New high-severity Semgrep findings block. Old ones do not (D-2).
- A Semgrep scan that did not run fails (D-3).

## Out of scope
- Running these checks in this repo's own CI.
- Protecting `docs/eval-tasks.md`, and moving eval results to their own file (D-4, dropped 27/12/2026).
- `yarn`, `pnpm` and Python lock files. The template's CI uses `cargo` and `npm ci`.
- Risk levels, automatic updates and new paid services.
- Fixing findings a project already has.

## Platform
GitHub Actions on Ubuntu, Python standard library and Bash. No screens and no new dependency: Semgrep is already pinned at 1.189.0.

## Success measures
- Each hole in the Problem list has a test that fails when the hole is put back.
- Replaying recent merges of this repo blocks none. On 26/12/2026: 0 of 24.
- An installed project keeps its existing allowlist lines after an upgrade.
