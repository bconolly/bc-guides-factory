# Intent: prompt-injection defence and exit-code-only tests (parked)

Confirmed by the owner on 17/12/2026. Parked: the current approved plan (`docs/plan/intent.md`) is unchanged by this file. Design, planning and build start only after the owner approves a plan for this set. Source: comparison of Armature with the Vulnesis/belai harness, 17/12/2026.

What I intend to do is add two default-on protections to Armature: a defence against prompt injection from untrusted content, and test results judged only by exit code, with the test command never taken from a model.

## The user and who else is affected
The owner, anyone who installs Armature into a project, and readers of the guide.

## The problem being solved
- Untrusted content (web pages, tool output, files from outside the repo) can steer the agent, and Armature has no defence for that today.
- A model could report tests as passing, or choose the test command itself.

## Must-haves
All on by default.
1. Prompt-injection defence that works inside Claude Code through hooks and settings. It covers untrusted inputs such as web fetches, MCP results and external files, and fails closed.
2. Test results judged by exit code only. The test command comes from the `## Project` section of `CLAUDE.md` or a config file, never from the model. The result is recorded where the reviewers can read it.

## Out of scope
- Adopting belai, its classifier models or the Vulnesis CLI.
- Any promise that injection is fully blocked. The defence is a mitigation, not a guarantee.
- Changes to the live plan (S8/S9).
- New third-party dependencies: Bash, Python and jq only.
- Changes to which model reviews, or to the three-turn cap.
- The `sre` capability, except where these additions apply to it (owner, 17/12/2026).

## Platform
Bash and PowerShell, delivered through `template/` and picked up by existing installs with `--upgrade`.

## How success will be measured
1. Fixture injection payloads (instructions hidden in a web page, a file or tool output). The tests report the catch rate and list the misses. No threshold set; to be proposed in planning.
2. Tests show the model cannot change the test command, and that pass or fail follows the exit code even when the model claims "passed".
3. Both work on Bash and PowerShell, are on by default after `--upgrade`, and do not block normal work. The false-block threshold is not set; to be proposed in planning.
4. The existing test suite and lint stay green.
