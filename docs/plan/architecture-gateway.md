# Architecture: capability setup menu and gateway (S15 to S19)

Written 22/12/2026. Status: slices and open questions agreed by the owner on 22/12/2026; the plan is not yet approved. Inputs: `docs/plan/intent.md` ("Capability setup menu and gateway") and `docs/plan/ux.md` (AC-32 to AC-44, agreed 22/12/2026). Other designs in `docs/plan/architecture.md` are unchanged.

In one paragraph: `cap.sh setup` is a numbered menu that reads each capability's questions from its manifest. The `gateway` capability runs one LiteLLM proxy and its Postgres in Docker on the owner's computer. The real Anthropic key sits in the system keychain and goes to the proxy, never to a run. The unattended runner gets a new short-lived key for each run, with that run's cap, and stops if the proxy is not healthy.

## Facts checked in this repo (22/12/2026)

- `claude_env` (`capabilities/_lib/claude-run.sh:11`) passes every exported `ANTHROPIC_*` and `CLAUDE_CODE_*` variable to claude, including a real `ANTHROPIC_API_KEY`. `ARMATURE_PASS_ENV` can add more. `tests/autonomous_test.sh:234` checks that the key is kept, so projects without the gateway must keep that behaviour.
- The unattended sandbox denies Bash all network (`settings.unattended.json`). Reads are not limited, and hooks and file tools run outside the sandbox (`capabilities/autonomous/README.md:51,60`). No secret may therefore sit in a file.
- The run may edit files in the project (`Edit(./**)`), and that includes `.armature/capabilities.local.json`. A run could delete the record that says the gateway is on, so that record cannot be the only proof.
- `run.sh` caps `--max-budget-usd` at US$5 (`SPEND_RUN_CAP_USD` in `capabilities/_lib/spend.sh`). The runner also needs `setsid`, which macOS does not ship.
- `run-pilot.sh:162` copies a fixed list of `_lib` files beside `run.sh`. Any new file that `run.sh` sources must join that list.
- `rag` publishes its ports on all interfaces. The gateway does not copy that.
- The template's agents use only the `opus`, `sonnet` and `haiku` aliases. `code-reviewer` is `opus` and `developer` is `sonnet`.
- The repo's new-dependency check uses a 30-day minimum age (`check-new-deps.py:129`).
- With no app, "How to run it" is n/a and the walking skeleton is exempt.

## Domains and their language

| Domain | Terms |
|---|---|
| Setup | **Setup block**: a capability's questions and notes in its manifest. **Question**: one typed value (`usd`, `dir`, `yesno` or `secret`). **Pick**: a number chosen in the menu. |
| Gateway | **Gateway**: the LiteLLM proxy and its Postgres, one per computer. **Real key**: the owner's Anthropic API key. **Admin key**: the LiteLLM master key, as sensitive as the real key because it can mint keys and raise caps. **Run key**: a key for one unattended run. **Cap**: a spending limit in US$ (month, project or run). **Pinned model**: a full Claude model id and its price. |
| Unattended run | **Enrolled project**: a project the gateway was set up for. **Billing**: `gateway` or `direct`, shown in the run report. |

Setup knows nothing about the gateway. The runner knows two gateway things only: whether the project is enrolled, and how to start and end a run key.

## Tiers and the APIs between them

1. **Menu**: `cap.sh setup [--project DIR] [--add NAME]... [--set NAME.ID=VALUE]... [--secret-stdin NAME.ID] [--yes]`. It asks, checks and summarises, then calls the existing `do_install` once per capability. `--set` refuses a secret question, because arguments are visible to other processes. Exit codes stay as they are: 0 ok, 1 something failed, 2 refused.
2. **Capability scripts**: existing `install`, `status`, `uninstall` and `run` commands. A manifest may add two optional commands:
   - `check`: prints one `missing: ...` line per problem and exits 1. This covers what a `PATH` lookup cannot, such as Docker not running or a locked keychain.
   - `current`: prints a JSON object of current answers, used as defaults. For a secret it prints only `true`, never the value.
3. **Gateway scripts** (`capabilities/gateway/`):
   - `gateway.sh start|stop|health|selftest|check-live`
   - `install.sh install|status|uninstall --project DIR ...`
   - `run-key.sh start --project DIR --slice ID --cap USD --secs N` prints a JSON object with the base URL, run key, key id and model variables. `run-key.sh end --project DIR --id ID` records the spend and revokes the key.
4. **LiteLLM HTTP API**, on `127.0.0.1` only. Runs use the Anthropic messages route. Only the gateway scripts use the admin routes.
5. **Anthropic API**, reached only by the LiteLLM container.

### The setup block

    "setup": {
      "notes": ["Runs through the gateway are billed to your API key, not your subscription."],
      "questions": [
        {"id": "api_key",   "type": "secret", "ask": "Anthropic API key"},
        {"id": "month_cap", "type": "usd",    "ask": "Monthly cap, all projects, US$", "flag": "--month-usd"},
        {"id": "start",     "type": "yesno",  "ask": "Start it now?", "default": "yes", "flag": "--no-start", "when": "no"}
      ]
    }

- `validate` checks ids, types, flags (`--name` form), defaults of the right type, no default on a secret, and at most one secret. A manifest with no `setup` block stays valid.
- The answers become arguments for the capability's own installer. The secret goes to the installer on standard input. Installers without a secret get no input.
- An installable capability without a setup block is still listed and is installed with no questions, so AC-34 needs no menu change for a new one.
- Why data and not a script per capability: four types cover all three capabilities, the menu stays in control of "nothing changes until yes", and a test can check the data.

## The gateway

### Containers

- One Compose project, `armature-gateway`, with `litellm` and `db` (Postgres). Both images are pinned by digest.
- `litellm` is published as `127.0.0.1::4000`, so Docker picks a free port. The scripts ask `docker compose port` for it, which avoids port clashes and hand edits. `db` is not published and sits on an internal network. It still has a random password, because a Linux host can reach container addresses directly.
- The configuration is generated by jq from `models.json` and the caps. JSON is valid YAML, so no YAML tool is needed (S16-T2 confirms LiteLLM accepts it).
- Prompt storage, telemetry, the admin web page, fallbacks and proxy retries are turned off. S16-T2 confirms the setting names.
- Nothing restarts by itself. After a reboot the owner runs `cap.sh run gateway -- start`. Until then runs are refused with that command in the message. A restart needs the keychain, so an automatic one could not work without storing the key elsewhere.

### Secrets

| Secret | Kept in | Goes to | Removed |
|---|---|---|---|
| Real key | System keychain | `litellm` memory-backed folder, through standard input at each start | When the last project is removed |
| Admin key | System keychain, generated by setup | Same | Same |
| Database password (and the LiteLLM salt, if S16-T2 shows it is needed) | System keychain, generated by setup | Both containers | With `--wipe`, because the kept history cannot be opened without it |
| Run key | Not stored | claude's environment for one run | Revoked at the end of the run, and expires by itself |

The real key is not passed as a container environment variable, because Docker would write it to its own files and show it in `docker inspect`. A small entry script waits for the memory-backed file, then starts LiteLLM.

`capabilities/gateway/secrets.sh` is the only code that touches the keychain: `secret_check`, `secret_set NAME` (from standard input), `secret_get NAME`, `secret_delete NAME`. It uses `security` on macOS and `secret-tool` on Linux. The usual `security add-generic-password -w VALUE` form puts the value in an argument, so S16-T3 must find a form that does not.

### Caps

| Cap | LiteLLM object (to be confirmed in S16-T2) |
|---|---|
| Monthly, all projects | Proxy-wide budget |
| Project, monthly | Budget on one team per project |
| Run | Budget on the run key, which belongs to that team |

- Setup requires run cap <= project cap <= monthly cap, and run cap <= US$5, the runner's existing ceiling.
- The run cap is `--max-budget-usd` when given, otherwise the project's default. The same number still goes to claude as `--max-budget-usd`.
- LiteLLM is the only enforcer. The scripts do not keep a second total.
- Every pinned model must have prices above zero, because LiteLLM skips budget checks for a zero-priced model. The generator refuses otherwise.
- Changing a cap keeps the spend so far. Adding a removed project again reuses its team, so removal does not reset its monthly spend.
- Caps can be overshot by requests already running. The README says so and advises a dedicated Anthropic key with its own limit set in the Claude Console.

### Models

`models.json` holds alias, provider, full model id, prices, source URL and date checked. Only provider `anthropic` is accepted for now; a later provider is a new accepted value and new rows. The gateway publishes each model under its full id, and a run gets `ANTHROPIC_DEFAULT_OPUS_MODEL`, `_SONNET_MODEL` and `_HAIKU_MODEL`. Team and run key both list exactly those three ids. No fallback is configured, so the reviewer cannot move to the developer's model.

### What the runner does

1. After all existing refusals, `gateway_enrolled "$project"` looks at two places: the gateway's own list in `~/.armature-gateway/projects/`, which a run cannot write, and the project's capability record. In neither: today's behaviour, byte for byte. In either: the gateway is required.
2. `run-key.sh start` checks health, enrolment and the caps, then mints a key that lasts for the time cap plus five minutes. Any failure is a refusal (exit 2) and claude is not started.
3. `claude_env_gateway` removes every `ANTHROPIC_*` and `CLAUDE_CODE_*` entry from the finished environment list, including any added by `ARMATURE_PASS_ENV`. It then adds only the base URL, the run key, the model variables and `NO_PROXY` for `127.0.0.1`. Removing them all is simpler and safer than naming the harmful ones.
4. `finish`, which already runs on every normal exit, timeout and signal, calls `run-key.sh end` after claude is stopped. If that fails or the runner is killed outright, the key still expires. The report shows the billing and whether the key was revoked.

`settings.unattended.json` does not change. claude itself is outside the sandbox and can reach `127.0.0.1`.

**Not covered:** benchmark, replay and audit runs keep direct billing, because they use scratch folders that are never enrolled and have their own spend ledger. Normal `claude` sessions, cloud sessions and `active-security`'s model tools are not covered either. The README and setup notes say so.

### What stays visible to a run

| Reader | Real key and admin key | Run key |
|---|---|---|
| claude's own process and environment | Not present | Present, needed |
| Sandboxed Bash and build scripts | Not in any file or variable. Whether they can reach the keychain or the Docker socket is **unknown** until S16-T3 | Can read it. No network, so it should be unusable from there (S16-T3) |
| Hooks and anything else running as the owner outside the sandbox | **Can ask the keychain or Docker for them.** The runner allows only the template's own hook commands and write-protects `.claude/`, which lowers the risk but does not remove it | Can read and use it, within its caps |
| Copies the owner keeps elsewhere, such as a shell profile | Not protected. Setup warns when `ANTHROPIC_API_KEY` is exported | n/a |

If S16-T3 shows that sandboxed code can reach the keychain, the Docker socket or an admin route, AC-38 is not met. Work stops there and the owner decides before S17 starts.

## Ports and adapters

| Port | Adapters |
|---|---|
| Platform: secrets | `secrets.sh`: macOS `security`, Linux `secret-tool`; a stub command in tests |
| Platform: containers | `docker compose`; a stub in unit tests, real Docker in the end-to-end test |
| Platform: model provider | LiteLLM upstream address: Anthropic, or `fake_upstream.py` in the self-test |
| Platform: terminal | `ask.sh`; a pseudo-terminal helper in tests |
| Storage | LiteLLM's Postgres for spend; small JSON files under `~/.armature-gateway/` |
| Scheduler | n/a. LiteLLM resets budgets and expires keys. Nothing is scheduled |

## DRY: one home for each rule, contract or constant

| Knowledge | One home | First task | Reused by |
|---|---|---|---|
| Setup block rules | `validate_one` in `cap.sh` | S15-T1 | tests, README |
| Prompts, hidden input, confirm, value types | `capabilities/_lib/ask.sh` | S15-T2 | menu, gateway uninstall, live check |
| Money and whole-number checks, run ceiling, lock, atomic swap | `capabilities/_lib/spend.sh` (existing) | n/a | `ask.sh`, gateway scripts |
| Menu flow | `capabilities/_lib/setup.sh`, sourced by `cap.sh` | S15-T3 | n/a |
| Install, check and record | `do_install`, `missing_requires` in `cap.sh` (existing) | n/a | menu |
| Image versions, digests, dates | `capabilities/gateway/images.json` | S17-T1 | compose, start, tests |
| Model ids and prices | `capabilities/gateway/models.json` | S17-T1 | config generator, run key, self-test |
| Keychain access | `capabilities/gateway/secrets.sh` | S17-T2 | all gateway scripts |
| Admin API calls | `gw_api` in `capabilities/gateway/lib.sh` (admin key through standard input, not an argument) | S17-T3 | install, run key, status, uninstall |
| Cap and model checks against the fake provider | `gateway.sh selftest` | S17-T4 | setup, CI |
| Capability record path and format | `capabilities/_lib/record.sh`, moved out of `cap.sh` | S18-T1 | `cap.sh`, enrolment check |
| Gateway folder, project id, "is it enrolled" | `capabilities/_lib/gateway-enrolled.sh` | S18-T1 | runner, gateway scripts |
| claude's environment | `capabilities/_lib/claude-run.sh` (existing) | S18-T3 adds `claude_env_gateway` | runner |

## Data stores and transaction boundaries

- **Postgres** (named Docker volume): keys, teams and spend. LiteLLM owns the schema and its transactions. The scripts never write to it directly.
- **`~/.armature-gateway/`** (mode 700, no secrets): `settings.json` (monthly cap), `config.json` (generated), `projects/<id>/project.json` (path, caps) and `projects/<id>/last-run.json` (slice, cap, spend, state). Each file is written to a temp file and moved into place. Changes to enrolment hold the existing `spend_lock`.
- **Project id**: cleaned folder name plus the first 12 characters of a hash of its full path. A moved project is refused until setup is run again, because its record says it uses the gateway but the list does not know it.
- **No transaction spans the files, the keychain and Docker.** Install therefore runs in this order: check, store secrets, start, set the project's budget, write `project.json`. Each step can be repeated safely. If a first install fails, it removes the secrets and containers it created.
- **Project files**: only `.armature/capabilities.local.json`, which git ignores.

Events: n/a. The runner calls the gateway directly and waits for the answer. Lifecycle: not modelled as an enum. LiteLLM owns a key's state, and `last-run.json` only records `running`, `finished` or `not-revoked` for display.

## How to run it

n/a. Proof is test output: `bash tests/run-all.sh`, plus the end-to-end transcript from `tests/gateway_e2e_test.sh`.

## Slices in build order

Every commit is 400 lines or fewer and every new script starts with no comments (comment ratchet). Each slice ends with `bash tests/run-all.sh` passing. None of these slices depends on S1 to S5, P1 or S10 to S14.

**[owner]** marks a task that touches `.github/`, or needs the owner's machine or approval. No task touches `.claude/` or `CLAUDE.md`.

### S15 Setup menu for existing capabilities

Useful alone: guided setup for `rag` and `active-security`.

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S15-T1 | Setup block in manifests | `cap.sh` (`validate_one`: `setup`, optional `check` and `current` commands), `capabilities/README.md`, `tests/capabilities_test.sh` | 200 | AC-34 | Every existing manifest stays valid. Any single broken field in a valid setup block fails `validate`. `validate` always ends in 0 or 1 on any JSON |
| S15-T2 | Prompt helpers | `capabilities/_lib/ask.sh`, `tests/ask_test.sh`, `tests/pty_run.py` (standard library), `tests/run-all.sh`, `docs/harness-changes.md`. Hidden input turns echo back on after Ctrl-C | 280 | AC-32, AC-34 | A pick list is accepted only if every number is on the menu, and repeats collapse to one. A typed value is either refused or meets its type. A secret never appears in output. End of input always means "no" |
| S15-T3 | Numbered menu | `capabilities/_lib/setup.sh`, `cap.sh`, `tests/cap_setup_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md`. List, picks, requirement check, "continue with the rest", questions, summary, yes. One failure does not stop the others and the exit code is 1 | 350 | AC-32, AC-33, AC-34 | For any set of picks and failures, the recorded set equals the set that installed successfully. Without a yes, no installer is called and no file changes |
| S15-T4 | Setup without prompts | `capabilities/_lib/setup.sh`, `cap.sh`, `tests/cap_setup_test.sh`. `--add`, `--set`, `--secret-stdin`, `--yes`. Refuses at once without a terminal when anything needed is missing, and names the missing flag | 200 | AC-35 | Same answers by prompt or by flag give the same installer arguments. A secret never reaches an argument list |
| S15-T5 | rag and active-security questions | `rag/capability.json` (source repo, start now), `active-security/capability.json` (notes only: its scope file is the owner's authorisation, so the menu does not fill it in), `tests/cap_setup_test.sh`, `README.md`, `capabilities/README.md` | 150 | AC-34 | n/a: data and docs. Example tests with stub installers |

Checked at the end of S15: AC-32, AC-33 by `tests/cap_setup_test.sh` (S15-T3); AC-34 by S15-T3 and S15-T5; AC-35 by S15-T4.

### S16 Gateway spikes

No product code. Each fact is recorded with a command and its output, or a source, or "unknown". Uses a fake Anthropic server and no real key. **If a result breaks an agreed criterion, stop and ask the owner before S17.** S16 can run beside S15.

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S16-T1 | Image and model pins | `docs/spikes/s16-pins.md`. Newest stable LiteLLM release that is at least 30 days old on the pin date, has no open advisory against it, and passes the signature check on its digest. (v1.114.2, dated 19/12/2026, is too new today.) A Postgres digest. Both must cover amd64 and arm64. Exact `opus`, `sonnet` and `haiku` ids and every price field from Anthropic's pages, with URL and date | 80 | AC-37, AC-40 | n/a: research note |
| S16-T2 | LiteLLM behaviour | `docs/spikes/s16-litellm.md` and throwaway scripts kept in the note. (a) Messages route: headers, system array, streaming and error bodies pass unchanged. (b) Each cap refuses separately and the fake server gets no request. (c) Team = project works without a paid licence. (d) Calendar month or rolling 30 days. (e) Stopping Postgres makes requests fail, not pass. (f) A deleted or expired key is refused at once, or how long it lingers. (g) A run key is refused on key, team, model, config and spend routes, and on any provider pass-through route that skips the model list or pricing. (h) Real key, admin key and a marked prompt are absent from logs, database and `docker inspect`. (i) How soon spend is final after a run, and whether it survives key deletion and a crash. (j) Changing a cap keeps spend. (k) JSON config, telemetry off, prices taken from our file and not fetched. (l) Entry script works in the image. (m) What cached, long-context and server-tool tokens cost in LiteLLM compared with Anthropic's price page | 250 | AC-37, AC-38, AC-39, AC-40 | n/a: research note |
| S16-T3 | Isolation **[owner: runs the Mac part]** | `docs/spikes/s16-isolation.md`. Real `claude`, unattended settings and a fake server that scripts an allowed command, so no paid call. From inside the sandbox, try the keychain command, the Docker socket, the gateway port, the container's address and other processes' environments. Also: storing a secret with no value in the arguments; keychain prompts on macOS, over SSH and when locked; which model claude asks for when no model is set; whether a saved subscription login is ignored | 200 | AC-38, AC-41 | n/a: research note |

Checked at the end of S16: every item in the three notes has a result or "unknown", and each "unknown" that a later task needs has gone to the owner (S16-T1 to S16-T3).

### S17 Local gateway

Runs by its own scripts. It is not in the menu yet, so nobody can enrol a project before runs honour it.

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S17-T1 | Pins and config generator | `capabilities/gateway/{images.json,models.json,config.jq}`, `tests/gateway_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 250 | AC-37, AC-40 | Any generated config has exactly the three pinned models, no fallback, prices above zero and the given caps. Any missing or zero price, floating tag, provider other than `anthropic`, or release under 30 days old at its pin date is refused |
| S17-T2 | Keychain adapter | `capabilities/gateway/secrets.sh`, `tests/gateway_test.sh`, with stub `security` and `secret-tool` | 220 | AC-38 | Set then get returns the same bytes for any printable secret. No stub ever sees a secret in its arguments. A missing or locked keychain is an error, never an empty value |
| S17-T3 | Start, stop and health | `capabilities/gateway/{compose.yml,entry.sh,lib.sh,gateway.sh}`, `tests/gateway_test.sh`. Order: verify signature on the pinned digest, pull, start, pass secrets, wait for health. `cosign` is a listed requirement | 340 | AC-36, AC-37 | A failed or missing signature check never reaches a `docker` pull or start. Every published port starts with `127.0.0.1`. Start twice equals start once |
| S17-T4 | Fake provider and self-test | `capabilities/gateway/{fake_upstream.py,selftest.sh}`, `tests/gateway_e2e_test.sh`. A separate throwaway Compose project with a fake key, using the LiteLLM image's own Python for the fake server. Checks run, project and monthly caps one at a time, three models, an unknown model, no switch on failure or spent cap, database loss, revocation and "key not visible" | 380 | AC-37, AC-38, AC-39, AC-40, AC-44 | For any order of the three caps, the lowest remaining one refuses. The self-test never reads the keychain and never contacts Anthropic |
| S17-T5 | End-to-end CI jobs **[owner approves `.github/` edit]** | `.github/workflows/test.yml`, `tests/ci_test.sh`. Linux job: real Docker, signature check and `gateway_e2e_test.sh`. macOS job: menu, prompt and keychain tests without Docker. No secrets, read-only, pinned actions | 90 | AC-37, AC-39, AC-44 | n/a: config. Example checks only |

Checked at the end of S17: AC-37, AC-39, AC-40 and AC-44 by the `tests/gateway_e2e_test.sh` transcript (S17-T4) and its CI job (S17-T5).

### S18 Unattended runs use the gateway

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S18-T1 | Enrol a project | `capabilities/_lib/{record.sh,gateway-enrolled.sh}`, `cap.sh` (uses `record.sh`), `capabilities/gateway/install.sh` (`install`), `tests/{gateway_test.sh,capabilities_test.sh}` | 380 | AC-36, AC-41 | Enrolling twice gives the same state. Run, project and monthly caps out of order are refused. A project in either list counts as enrolled. A damaged record is refused, not read as "no" |
| S18-T2 | Run keys | `capabilities/gateway/run-key.sh`, `tests/gateway_test.sh` | 250 | AC-38, AC-39 | Lifetime is never longer than the time cap plus five minutes. Any failure before minting prints no key. `end` can be called twice |
| S18-T3 | Runner uses the gateway | `capabilities/autonomous/{run.sh,README.md}`, `capabilities/_lib/claude-run.sh`, `capabilities/benchmark/run-pilot.sh` (copy list), `tests/{autonomous_test.sh,benchmark_pilot_test.sh}`, `docs/harness-changes.md` (harness path, reasoned row) | 330 | AC-38, AC-39, AC-41 | Not enrolled: claude gets the same arguments and environment as before, for any caller environment. Enrolled: no `ANTHROPIC_*` or `CLAUDE_CODE_*` value from the caller gets through. Done, stop, error, timeout and signal all end with a revoke call. An unhealthy gateway never starts claude |

Checked at the end of S18: AC-38 and AC-41 by `tests/autonomous_test.sh` (S18-T3).

### S19 Gateway in the menu

| Task | Name | Files and scope | Lines | AC | Properties |
|---|---|---|---|---|---|
| S19-T1 | Status | `capabilities/gateway/install.sh` (`status`), `tests/gateway_test.sh`. Unknown spend is shown as `unknown`, never as zero | 150 | AC-42 | Exit 0 only when healthy. Any API answer, however malformed, gives plain text and no secret |
| S19-T2 | Removal | `capabilities/gateway/install.sh` (`uninstall`, `--wipe`, `--yes`), `cap.sh` (drops an empty local record and its folder), `tests/{gateway_test.sh,capabilities_test.sh}`. Asks before removing the last project. Refuses, with nothing changed, when Docker is not running or `--wipe` would delete other projects' history. The one existing check that reads the emptied record is changed to accept its absence, with the reason in the commit | 280 | AC-43 | For any sequence of add and remove, the containers and real key exist exactly while at least one project is enrolled. The volume goes only with `--wipe`. Project files are the same before and after |
| S19-T3 | Menu entry and live check | `capabilities/gateway/{capability.json,README.md,gateway.sh}` (`check`, `current`, `check-live`), `capabilities/README.md`, `README.md`, `tests/gateway_test.sh`. Setup runs the self-test before it finishes. `check-live` sends one small request per model through a capped key, and only after a typed yes. It is refused without a terminal | 300 | AC-34, AC-36, AC-44 | `current` never prints a secret. `check-live` makes no request without a yes |
| S19-T4 | Clean-machine proof **[owner runs the Mac part and approves any live check]** | `tests/gateway_e2e_test.sh`, `docs/plan/evidence/gateway-setup.md`. Linux in CI: setup by flags, run, status, removal. macOS: the owner runs the menu once and keeps the transcript, because no CI coverage of Docker on macOS is assumed | 180 | AC-36, AC-38, AC-42, AC-43 | n/a: end-to-end examples |

Checked at the end of S19: AC-36 by both transcripts (S19-T4); AC-42 by S19-T1; AC-43 by S19-T2; AC-44 by S19-T3; `bash tests/run-all.sh` (S19-T4).

### AC coverage

| AC | Tasks |
|---|---|
| AC-32 | S15-T2, S15-T3 |
| AC-33 | S15-T3 |
| AC-34 | S15-T1, T2, T3, T5, S19-T3 |
| AC-35 | S15-T4 |
| AC-36 | S17-T3, S18-T1, S19-T3, S19-T4 |
| AC-37 | S16-T1, S16-T2, S17-T1, T3, T4, T5 |
| AC-38 | S16-T2, S16-T3, S17-T2, S17-T4, S18-T2, S18-T3, S19-T4 |
| AC-39 | S16-T2, S17-T4, S17-T5, S18-T2, S18-T3 |
| AC-40 | S16-T1, S16-T2, S17-T1, S17-T4 |
| AC-41 | S16-T3, S18-T1, S18-T3 |
| AC-42 | S19-T1, S19-T4 |
| AC-43 | S19-T2, S19-T4 |
| AC-44 | S17-T4, S17-T5, S19-T3 |

## CI and deploy

Not deployed. The stub tests run in `tests/run-all.sh`, so the existing CI job picks them up. The real-Docker and macOS jobs are new (S17-T5). Neither has a secret, so neither can make a paid call.

## Cost estimate

| Item | Figure | Source |
|---|---|---|
| LiteLLM licence | No fee expected for the parts used; confirm in S16-T2 | Budgets and virtual keys: docs.litellm.ai/docs/proxy/virtual_keys. Per-key guardrails are Enterprise and are not used |
| Docker licence on the owner's Mac | unknown | Depends on Docker's terms for the owner's use |
| Claude usage | Limited by the owner's caps, with possible overshoot. Prices unknown until S16-T1 | Caps set in setup |
| Tests, spikes and self-test | No model cost: fake provider, no real key | Design above |
| Live check | One small request per model. Amount unknown until S16-T1 | S19-T3 |
| GitHub Actions | Linux minutes expected free because the repo is public. macOS not separately checked | `docs/plan/architecture.md`, cost estimate, and `docs/spikes/s10-native-features.md` |
| Disk and memory for the containers | unknown | To be measured in S16-T2 |

## Decisions

Agreed by the owner on 22/12/2026: numbered list; one shared proxy; full question flow; unattended runs only; real key in the system keychain; last removal deletes key and containers and keeps history until `--wipe`; Anthropic only for now; macOS and Linux.

Made in this design:

- G-1: Questions are manifest data, not a script per capability.
- G-2: The gateway's own list outside the project also decides enrolment, because a run can edit the project's record.
- G-3: Postgres in Docker, because LiteLLM budgets need it (docs.litellm.ai/docs/proxy/virtual_keys).
- G-4: A LiteLLM release must be 30 days old when pinned, matching the repo's dependency age, as well as signed. The signature proves origin only. A faster update for a security fix needs the owner's approval.
- G-5: The self-test uses a separate throwaway stack. The live gateway never points at a fake provider, and the fake one never has a real key.
- G-6: No restart at boot. Runs are refused until the owner starts the gateway.
- G-7: The run cap is the `--max-budget-usd` value, up to the existing US$5 ceiling, and the setup amount is its default. This follows "Default cap per unattended run" in the agreed mockup.
- G-8: Benchmark, replay and audit runs are unchanged.

Answered by the owner on 22/12/2026, by card:

- D-1: On a Linux computer with no working keychain, setup refuses and says what to install.
- D-2: The remaining risk from code outside the sandbox is accepted, with a dedicated Anthropic key that has its own limit in the Claude Console.
- D-3: `sonnet` leads an unattended gateway run when neither the caller nor the project names a model. Reviewers stay on `opus` and the developer on `sonnet`.
- D-4: All five slices, in the order S15 to S19.

## OPEN QUESTIONS

None.
