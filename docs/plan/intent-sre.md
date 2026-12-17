# Intent: the `sre` capability (parked)

Confirmed by the owner on 13/12/2026. Parked: the current approved plan is "unhobbling the harness" (`docs/plan/intent.md`), and this file does not change it. Design, planning and build for `sre` start only after that plan is finished and archived. Research briefing: "SRE loop options", 12/12/2026.

What I intend to do is add an opt-in sre capability to Armature that runs a continuous improvement loop from production performance, checks that the right monitoring is in place and that evals and RAG are effective, and proposes changes only as pull requests.

## Users and who is affected
- The owner, on projects built with Armature and on this factory repo.
- People who install Armature and choose to add the capability.
- Collaborators on a project's repo, who review the pull requests the loop opens.
- End users of the deployed apps, indirectly through reliability. Their data may appear in logs and traces.

## Problem
- The loop stops at merge. Nothing checks how the result performs once deployed.
- Projects ship with no monitoring, SLOs or alerts, and nothing prompts for them.
- There is no evidence the evals catch real failures, and production problems do not become eval tasks.
- Whether the `rag` capability, and RAG inside apps, helps has not been measured from real use.

## Must-haves
- An on-demand run that reads harness records and writes a dated findings report with evidence.
- A monitoring baseline: each user flow has a signal, an SLO and an alert, and the loop proposes what is missing.
- Proposed changes go out as pull requests through the developer and both reviewers. It starts in shadow (report only).
- Runs start on demand, on a schedule (GitHub Actions cron), after a deploy, and on an alert once alerts exist.
- It watches both the deployed apps and the harness itself (evals, `rag` use, reviewer misses).
- A read-only diagnose stage between a finding and `bugfix`: it takes a production symptom and its evidence, and hands over a diagnosis and a proposed failing test. It covers infrastructure as code as well as app code. Agreed by the owner on 14/12/2026.

## Out of scope
- Changing production directly: live systems, alerts, dashboards or config. Pull requests only.
- Not in the first version, not permanently excluded: hosting an observability platform, paging and on-call, auto-merge or auto-fix. The owner still merges every pull request.

## Platform
- Bash, Python and jq in this repo, installed through `cap.sh` as an opt-in capability.
- The agent and skill ship only in the capability's Claude Code plugin, not in the template.
- Scheduled runs use GitHub Actions.
- Telemetry is vendor-neutral first: files and OpenTelemetry exports. GitHub (deploy events, workflow runs, issues) is the first live source. No project has telemetry today. Cloudflare is the first platform adapter (owner, 14/12/2026); others are chosen when a project deploys elsewhere. On Cloudflare the first version treats the Wrangler config as the only infrastructure as code source of truth; Terraform is not in the first version.

## Success measures
- Findings acted on: findings the owner accepts and merges against findings reported, per run.
- Monitoring coverage: the share of user flows in the acceptance criteria with a signal, an SLO and an alert, rising over runs.
- Change verdicts: each merged change gets a verdict on the next run (helped, hurt, no observed effect or confounded).
- Failures become evals: each production failure or reviewer miss the loop finds ends as an approved eval task or a recorded decision not to add one.

## Reuse from the parked belai-additions set
If `docs/plan/architecture-belai-additions.md` is built first, `sre` reuses its `run-tests.sh` for "fails before, passes after" verdicts and adds its log, trace and GitHub issue reads to the untrusted-source list. Added 17/12/2026 at the owner's request.
