# Intent

Item `FEAT-cloud-merge`. Source: `docs/plan/cloud-merge-proposal.md`, option 1, chosen by the owner on 25/12/2026. The owner chose "Start the plan now" on 26/12/2026.

What I intend to do is let the owner finish closing a feature from a Claude Code cloud session, when another feature has reached `main` first, without needing a terminal of their own.

- The owner's words, 25/12/2026: "Hmm we need to be able to manage in the cloud sessions if possible."
- Affected: the owner first, then every project that installs Armature.
- Today: `close-feature` stops in a cloud session and says the step needs a local session.
- Out of scope: merging anything into `main`, approving anything, unattended runs, removing or narrowing any deny rule, and bringing `main` into an item that is not approved yet.
- Success: AC-1 to AC-13 in `ux.md`.
