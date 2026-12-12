# Unhobbling S1 spike (T1.1)

Status: pending. The owner runs it on their own computer when back (about two weeks from 12/12/2026).

## Order change

T1.7 is built before T1.1, on the documented facts only. Owner, 12/12/2026: "Push on and we can fill in the blanks. The changes we're making are good". T1.7 already counts any run with an unknown cost at its caps, so it does not depend on the answers below. If an answer differs from what T1.7 assumes, T1.7 is reworked.

## Questions and answers

| Question | Answer | Source |
|---|---|---|
| Does `/doctor prompt-audit` exist? What does it print? | pending | owner run |
| Do `/claude-api prompt-audit` and `/claude-api harness-audit` exist? | pending | owner run |
| Does agent frontmatter accept `effort: low`? | pending (documented as accepted) | owner run |
| Does `claude -p --output-format json` report the model id and `total_cost_usd`, subagents included? | pending (`total_cost_usd` and `modelUsage` are documented) | owner run |
| Is the cost still reported when `--max-budget-usd` stops the run? | pending | owner run |
| Does one real `run.sh` run finish on a two-line toy plan, and what did it cost against its cap? | pending | owner run |
