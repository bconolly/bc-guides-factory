# Proposal: Armature for product team redesign

Status: draft for the owner, 22/12/2026. Research only. No code until an intent interview and an approved plan.

Companion playbook (private to the owner until shared): https://claude.ai/artifact/TE4vML6iLp7tXqKmgYQfvP

## Conclusion

Armature can already support the pilot stage of a redesign, where teams build software with agents. It has almost nothing for the stages before it: gathering evidence about an organisation, designing teams, and deciding with several stakeholders. Close the people data and decision rights gaps first, then build a shared context layer, because the other work depends on them.

Assumption: "support org redesign" means helping a consultant run the engagement. Rolling Armature out to the client's teams is treated as one part of the pilot. If you meant only the rollout, gaps 3 to 6 matter much less, except the shared context.

## What carries over

| Already in Armature | Use in a redesign | Source |
|---|---|---|
| One-question-at-a-time interview covering problem, scope and success | Week 1 mandate | `.claude/skills/intent-interview/SKILL.md` |
| Software domains and their language | An input to team boundaries | `.claude/agents/architect.md` |
| Approval in the owner's own words before work starts | Phase gates | `.claude/skills/plan-approval/SKILL.md` |
| Shadow, then sample, then live | Pilot, then rollout in waves | `.claude/skills/new-factory/SKILL.md` |
| Decision page with options, for and against | Option comparison | `docs/plan/decisions/decision-page.html` |
| State tables with allowed moves, roles and history | An engagement lifecycle | `docs/machines/task.json`, `scripts/fsm/` |

## Gaps

Depth: **deep** needs new design, **medium** extends something that exists, **light** is wording or packaging.

| # | Gap | What Armature does now | What a redesign needs | Depth |
|---|---|---|---|---|
| 1 | People data | Skills forbid personal data in plan files, but nothing covers how to collect, de-identify, retain or delete it | A data handling agreement, team-level reporting, a deletion date, and people data kept out of the repository and out of prompts | Deep, first |
| 2 | Decision rights | One owner approves everything (`docs/plan/intent.md`: "The owner is the only user, owner and reviewer") | A named decision maker each for structure, funding, people and technology, with dissent recorded | Deep, first |
| 3 | Evidence about the organisation | `existing-code` reads source files only, about 30 at most | Interviews, flow of work, waiting between teams, team load, and at least two sources per finding | Deep |
| 4 | Tool and data discovery, and a shared context | `rag` holds code snippets, and learnings hold one owner's corrections. Neither describes an organisation | A register of tools and access, and linked facts with a source, owner, check date and level of trust | Deep |
| 5 | Team design | The architect describes domains, tiers and slices. It says nothing about teams | Team types, boundaries, interaction modes and ownership, tested against real work | Deep |
| 6 | Consultation and harm to people | No such step. Security planning covers software threats only | A hard stop before changes to jobs until the client's adviser clears it. Armature should prompt and record, never advise on the law | Deep |
| 7 | Outcome measures | `docs/evals.md` and the judge score the harness and software slices | Baseline before the change, then customer, flow, delivery and team load measures compared with it | Medium |
| 8 | Checking work that is not code | The judge wants tests or screenshots as evidence | Criteria for documents and decisions: sources cited, criteria fixed before scoring, responses answered | Medium |
| 9 | Several teams at once | Parallel items cover branches in one repository | Dependencies and progress across teams and repositories | Medium, later |
| 10 | How agents fit into a team | Agent roles exist, but for one developer and one owner | A team agreement: agent tasks, human reviewer, access and stop rule | Medium |
| 11 | Client delivery | Output is Markdown for the builder. The licence covers "software projects" and one purchaser | Client-ready status and handover, and licence wording for consulting use and client staff | Light |
| 12 | Client technology | Rust and React first. CI for other stacks is not built (`docs/plan/backlog.md`, 17/12/2026) | Works on the client's existing stack during a pilot | Light to medium |

## Where to go deeper, and why

**People data and consultation (1, 6).** These carry the consequences that cannot be undone. The Fair Work Ombudsman says a redundancy is not genuine if required consultation did not happen, and Safe Work Australia lists poor change management as a psychosocial hazard. The Fair Work Commission reviewed the consultation terms in 2024 and 2025, so the current text must be checked for each client.

**Decision rights (2).** The approval gate is Armature's strongest idea, but it recognises one person. Its rule that only the owner's own message counts is sound. Extending it needs a way to record who decided without treating a relayed answer as proof. `docs/plan/deferred.md` already lists relayed answers as an open question.

**Shared context (4).** Discovery starts from eight questions, such as who waits on whom, and finds the tool that answers each. The context then holds short facts that point to those tools. A well-formed record has:

- one fact, linked to the team or system it concerns
- a source, an owner and the date it was last checked
- how far to trust it: assumption, one source, confirmed or disputed
- who may see it, with people data left out

Start with plain files in a repository the client owns, exported from the playbook. `rag` is not a drop-in: its schema expects Rust, TypeScript or approved learnings. Its `source_ref`, `source_quote` and stale check (`capabilities/rag/rag/stale.py`) are the right idea to reuse. Add search only when plain files stop being enough.

Notion's "A new shape for work" supports this order: shared context first, then shared agent workflows. Two of its points need care here. It recommends syncing everything into one system, which it also sells. For a 13-week engagement with sensitive data, point to sources first and sync only what is used repeatedly. It also suggests adoption spreads without change management, which does not remove Australian consultation duties.

**Team design (5).** Team Topologies supplies a shared vocabulary of four team types and three interaction modes. Its boundary checklist and team template are CC BY-SA 4.0, so copying them into a commercial template would bring share-alike terms. Link to them and write our own questions, as the playbook does.

**Measures (7).** DORA names five delivery measures, applies them to one application or service at a time, and warns against using them as goals or to compete between teams. They need customer and team load measures beside them. DORA also finds that AI amplifies existing strengths and weaknesses, so diagnosis should come before an agent rollout.

## Suggested shape

An opt-in capability with its own plugin, leaving the base template unchanged. Build it in this order, one approved slice at a time:

1. **Mandate:** intake, decision rights, data handling and consultation checkpoints (gaps 1, 2, 6).
2. **Diagnose:** tool register, shared context and evidence intake from de-identified files (gaps 3, 4).
3. **Design:** team map, boundary test and option scoring (gaps 5, 8).
4. **Pilot:** baseline and comparison, plus the team's agent agreement (gaps 7, 10).

Leave gap 9 until a real engagement needs it. Try the playbook by hand on one engagement before building past slice 1, so real failures shape the skills. That matches the `new-factory` rule against fixing failures nobody has seen.

## Questions for the owner

1. Is Armature the consultant's tool, something the client keeps, or both? This settles gap 11 and the licence.
2. May agents ever read de-identified interview notes, or should people evidence stay outside Armature entirely?
3. Is Australia the only jurisdiction for now?
4. Where should a client's context live after handover: a repository, or the workspace they already use?
5. Is there a real engagement to use as the first trial?

## Evidence and its limits

Repository claims were checked in the files named above. No Armature run was tested on a redesign.

Read in full:

- [Team Topologies key concepts](https://teamtopologies.com/key-concepts), [boundary heuristics](https://github.com/TeamTopologies/Independent-Service-Heuristics) and [team template](https://github.com/TeamTopologies/Team-API-template)
- [SVPG product operating model](https://svpg.com/the-product-operating-model-an-introduction)
- [DORA delivery metrics](https://dora.dev/guides/dora-metrics-four-keys/) [2025 research](https://dora.dev/dora-report-2025/) and [AI capabilities](https://cloud.google.com/blog/products/ai-machine-learning/from-adoption-to-impact-putting-the-dora-ai-capabilities-model-to-work), which include AI-accessible internal data

Read in part, the rest as a machine summary: [Notion, A new shape for work](https://www.notion.com/a-new-shape-for-work).

Seen only as search extracts, because the sites refused automated access. Open them before relying on them:

- [Fair Work Ombudsman on redundancy](https://www.fairwork.gov.au/ending-employment/redundancy)
- [Safe Work Australia on poor change management](https://www.safeworkaustralia.gov.au/safety-topic/hazards/psychosocial-hazards/poor-organisational-change-management)
- [Fair Work Commission decision, 2025 FWCFB 39](https://fwc.gov.au/documents/sites/ag2024-3500/2025fwcfb39.pdf)

The gap depths, build order and 13-week shape are judgement, not research findings. This is not legal advice.
