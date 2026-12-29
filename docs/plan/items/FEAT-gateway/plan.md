# Plan

Status: postponed by the owner on 29/12/2026 ("Maybe later"). Look again after the first real unattended run.

## Intent

Item `FEAT-gateway`. Its unfinished tasks and their criteria, ids and wording unchanged, from `docs/plan/archive/root-20261225/plan.md`.

Third intent, confirmed by the owner on 22/12/2026: a guided setup menu for capabilities, and a `gateway` capability that runs LiteLLM locally to cap spending on unattended runs billed to an API key (S16 to S20). Cloud sessions and subscription usage are out of scope.

## UX and acceptance criteria

Mockups and the owner's answers: `docs/plan/ux.md`. Agreed by the owner on 22/12/2026.

- AC-43: The gateway listens on the local computer only. Its images are pinned by digest, and installation stops if the LiteLLM image's signature check fails.
- AC-46: `opus`, `sonnet` and `haiku` each reach their pinned Claude model. Any other model is refused. No failure or spent cap moves a request to a different model.
- AC-44: The API key is typed hidden. It never appears in arguments, output, logs, the project or git, and unattended runs cannot see it. A run sees only its own key, which expires and is revoked when the run ends, including after a timeout or interruption.
- AC-45: A request over the run, project or monthly cap is refused, shown separately for each cap against a fake provider. `--max-budget-usd` still applies.
- AC-47: In a project with the gateway added, the autonomous runner uses it and refuses to start if it is unhealthy. It never falls back to direct billing. In a project without it, the runner behaves as today. Normal `claude` sessions are unchanged.
- AC-42: On a clean macOS or Linux machine with the required tools, setup leaves the gateway healthy with no file edited by hand.
- AC-50: Automated tests make no paid call and use no real API key. A paid check runs only after the owner approves it.
- AC-48: `cap.sh status gateway` shows proxy health, and spend against the monthly, project and last run caps. It exits non-zero when the proxy is unhealthy.
- AC-49: Uninstalling removes the project's key and settings and leaves the project's files as they were. When the last project is removed, the shared containers and the stored API key go too, after a warning. The spend history stays until uninstall is run with `--wipe`.
- AC-40: Setup asks each capability's own questions with defaults, shows a summary, and changes nothing until the owner says yes. The questions come from the capability, so adding a capability needs no change to the menu. `rag`, `active-security` and `gateway` all have guided setup.

## Architecture

S16 to S20: `docs/plan/architecture-gateway.md`. `cap.sh setup` reads each capability's questions from its manifest. One LiteLLM proxy and its Postgres run in Docker on the owner's computer, with the real key in the system keychain. The unattended runner gets a new capped key for each run.

## Security

S16 to S20: 14 rows in section "Capability setup menu and gateway (S16 to S20) security" of `docs/plan/security.md`. One accepted by the owner, and 13 open (planned), three of them with a residual risk the owner accepted. All on 22/12/2026.

## Cost

- S16 to S20: tests, spikes and the self-test use a fake provider and cost nothing in model use. Gateway runs are limited by the owner's caps, with possible slight overshoot. Unknown: Claude prices and the live check cost (until S17-T1), Docker's licence terms for the owner's Mac, and container disk and memory use. Agent tokens and time to build: unknown.

## CI and deployment

S16 to S20: the stub tests join `tests/run-all.sh`. S18-T5 adds a Linux Docker job and a macOS job to `.github/workflows/test.yml`, with no secrets, and needs the owner's approval. Not deployed.

## Slices and tasks

Waits for `FEAT-close` (P2), which is built before S17. No row of the root `docs/plan/deferred.md` is planned in these tasks. Before each task, also check that file's `open` rows that name one of the task's files. Close them there, not in this folder.

Full design: `docs/plan/architecture-gateway.md`. Build order S16 to S20; S17 can run beside S16. If an S17 result breaks an agreed criterion, work stops and the owner decides before S18. No app, so the walking skeleton is exempt. **[owner]** marks a task that needs the owner's approval or their Mac.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S17-T1 | Image and model pins | S17 Gateway spikes | AC-43, AC-46 | `docs/spikes/s17-pins.md`. Newest stable LiteLLM release that is at least 30 days old on the pin date, has no open advisory against it, and passes the signature check on its digest. (v1.114.2, dated 19/12/2026, is too new today.) A Postgres digest. Both must cover amd64 and arm64. Exact `opus`, `sonnet` and `haiku` ids and every price field from Anthropic's pages, with URL and date | 80 | n/a: research note |
| S17-T2 | LiteLLM behaviour | S17 Gateway spikes | AC-43, AC-44, AC-45, AC-46 | `docs/spikes/s17-litellm.md` and throwaway scripts kept in the note. (a) Messages route: headers, system array, streaming and error bodies pass unchanged. (b) Each cap refuses separately and the fake server gets no request. (c) Team = project works without a paid licence. (d) Calendar month or rolling 30 days. (e) Stopping Postgres makes requests fail, not pass. (f) A deleted or expired key is refused at once, or how long it lingers. (g) A run key is refused on key, team, model, config and spend routes, and on any provider pass-through route that skips the model list or pricing. (h) Real key, admin key and a marked prompt are absent from logs, database and `docker inspect`. (i) How soon spend is final after a run, and whether it survives key deletion and a crash. (j) Changing a cap keeps spend. (k) JSON config, telemetry off, prices taken from our file and not fetched. (l) Entry script works in the image. (m) What cached, long-context and server-tool tokens cost in LiteLLM compared with Anthropic's price page | 250 | n/a: research note |
| S17-T3 | Isolation **[owner: runs the Mac part]** | S17 Gateway spikes | AC-44, AC-47 | `docs/spikes/s17-isolation.md`. Real `claude`, unattended settings and a fake server that scripts an allowed command, so no paid call. From inside the sandbox, try the keychain command, the Docker socket, the gateway port, the container's address and other processes' environments. Also: storing a secret with no value in the arguments; keychain prompts on macOS, over SSH and when locked; which model claude asks for when no model is set; whether a saved subscription login is ignored | 200 | n/a: research note |
| S18-T1 | Pins and config generator | S18 Local gateway | AC-43, AC-46 | `capabilities/gateway/{images.json,models.json,config.jq}`, `tests/gateway_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 250 | Any generated config has exactly the three pinned models, no fallback, prices above zero and the given caps. Any missing or zero price, floating tag, provider other than `anthropic`, or release under 30 days old at its pin date is refused |
| S18-T2 | Keychain adapter | S18 Local gateway | AC-44 | `capabilities/gateway/secrets.sh`, `tests/gateway_test.sh`, with stub `security` and `secret-tool` | 220 | Set then get returns the same bytes for any printable secret. No stub ever sees a secret in its arguments. A missing or locked keychain is an error, never an empty value |
| S18-T3 | Start, stop and health | S18 Local gateway | AC-42, AC-43 | `capabilities/gateway/{compose.yml,entry.sh,lib.sh,gateway.sh}`, `tests/gateway_test.sh`. Order: verify signature on the pinned digest, pull, start, pass secrets, wait for health. `cosign` is a listed requirement | 340 | A failed or missing signature check never reaches a `docker` pull or start. Every published port starts with `127.0.0.1`. Start twice equals start once |
| S18-T4 | Fake provider and self-test | S18 Local gateway | AC-43, AC-44, AC-45, AC-46, AC-50 | `capabilities/gateway/{fake_upstream.py,selftest.sh}`, `tests/gateway_e2e_test.sh`. A separate throwaway Compose project with a fake key, using the LiteLLM image's own Python for the fake server. Checks run, project and monthly caps one at a time, three models, an unknown model, no switch on failure or spent cap, database loss, revocation and "key not visible" | 380 | For any order of the three caps, the lowest remaining one refuses. The self-test never reads the keychain and never contacts Anthropic |
| S18-T5 | End-to-end CI jobs **[owner approves `.github/` edit]** | S18 Local gateway | AC-43, AC-45, AC-50 | `.github/workflows/test.yml`, `tests/ci_test.sh`. Linux job: real Docker, signature check and `gateway_e2e_test.sh`. macOS job: menu, prompt and keychain tests without Docker. No secrets, read-only, pinned actions | 90 | n/a: config. Example checks only |
| S19-T1 | Enrol a project | S19 Unattended runs use the gateway | AC-42, AC-47 | `capabilities/_lib/{record.sh,gateway-enrolled.sh}`, `cap.sh` (uses `record.sh`), `capabilities/gateway/install.sh` (`install`), `tests/{gateway_test.sh,capabilities_test.sh}` | 380 | Enrolling twice gives the same state. Run, project and monthly caps out of order are refused. A project in either list counts as enrolled. A damaged record is refused, not read as "no" |
| S19-T2 | Run keys | S19 Unattended runs use the gateway | AC-44, AC-45 | `capabilities/gateway/run-key.sh`, `tests/gateway_test.sh` | 250 | Lifetime is never longer than the time cap plus five minutes. Any failure before minting prints no key. `end` can be called twice |
| S19-T3 | Runner uses the gateway | S19 Unattended runs use the gateway | AC-44, AC-45, AC-47 | `capabilities/autonomous/{run.sh,README.md}`, `capabilities/_lib/claude-run.sh`, `capabilities/benchmark/run-pilot.sh` (copy list), `tests/{autonomous_test.sh,benchmark_pilot_test.sh}`, `docs/harness-changes.md` (harness path, reasoned row) | 330 | Not enrolled: claude gets the same arguments and environment as before, for any caller environment. Enrolled: no `ANTHROPIC_*` or `CLAUDE_CODE_*` value from the caller gets through. Done, stop, error, timeout and signal all end with a revoke call. An unhealthy gateway never starts claude |
| S20-T1 | Status | S20 Gateway in the menu | AC-48 | `capabilities/gateway/install.sh` (`status`), `tests/gateway_test.sh`. Unknown spend is shown as `unknown`, never as zero | 150 | Exit 0 only when healthy. Any API answer, however malformed, gives plain text and no secret |
| S20-T2 | Removal | S20 Gateway in the menu | AC-49 | `capabilities/gateway/install.sh` (`uninstall`, `--wipe`, `--yes`), `cap.sh` (drops an empty local record and its folder), `tests/{gateway_test.sh,capabilities_test.sh}`. Asks before removing the last project. Refuses, with nothing changed, when Docker is not running or `--wipe` would delete other projects' history. The one existing check that reads the emptied record is changed to accept its absence, with the reason in the commit | 280 | For any sequence of add and remove, the containers and real key exist exactly while at least one project is enrolled. The volume goes only with `--wipe`. Project files are the same before and after |
| S20-T3 | Menu entry and live check | S20 Gateway in the menu | AC-40, AC-42, AC-50 | `capabilities/gateway/{capability.json,README.md,gateway.sh}` (`check`, `current`, `check-live`), `capabilities/README.md`, `README.md`, `tests/gateway_test.sh`. Setup runs the self-test before it finishes. `check-live` sends one small request per model through a capped key, and only after a typed yes. It is refused without a terminal | 300 | `current` never prints a secret. `check-live` makes no request without a yes |
| S20-T4 | Clean-machine proof **[owner runs the Mac part and approves any live check]** | S20 Gateway in the menu | AC-42, AC-44, AC-48, AC-49 | `tests/gateway_e2e_test.sh`, `docs/plan/evidence/gateway-setup.md`. Linux in CI: setup by flags, run, status, removal. macOS: the owner runs the menu once and keeps the transcript, because no CI coverage of Docker on macOS is assumed | 180 | n/a: end-to-end examples |

## Deferred acceptance criteria

## Planning gate checklist

- [ ] Intent framed through the interview
- [ ] UX mocked up
- [ ] Goals and acceptance criteria written from the mockups
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [ ] ACID transactions wherever there is a data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [ ] Authentication answered, including social logins and MFA
- [ ] Authorisation and roles answered
- [ ] NIST and OWASP guidance applied
- [ ] STRIDE table filled in for each trust boundary
- [ ] SBOM kept, and trusted libraries only
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [ ] Plan approved
