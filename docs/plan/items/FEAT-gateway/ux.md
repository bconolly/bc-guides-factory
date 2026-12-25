# UX and acceptance criteria

Item `FEAT-gateway`. Criteria copied word for word from `docs/plan/archive/root-20261225/plan.md`.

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
