# Intent

Item `FEAT-gateway`. Copied from `docs/plan/intent.md`, section "Intent: guided capability setup, and spending caps for local API key runs".

What I intend to do is add a guided menu for adding capabilities to a project, and a new `gateway` capability that runs LiteLLM locally for budgets, policies and model routing.

2. A `gateway` capability that runs LiteLLM locally, for runs billed to an API key.

3. Three caps: total monthly, per project and per unattended run.

4. `opus`, `sonnet` and `haiku` mapped to pinned Claude models through Anthropic, with room to add providers later. The reviewer never falls back to the developer's model.
