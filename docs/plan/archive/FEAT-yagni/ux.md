# UX: build only what is needed now (FEAT-yagni)

No screens. This is the exact new wording, in `template/` and the same in the root copy.

## `magos.md`, new line in the architecture list

    - YAGNI: every component, port, event, setting and task traces to an acceptance criterion, a rule in CLAUDE.md or a security control in the plan. Leave out anything kept only for a possible later need, and list each one in a line under "Left out, not needed yet"

The rule names `CLAUDE.md` so that it does not cancel the standing rules, such as ports for platform, storage and scheduler code.

## `magos.md`, replaces the optional lifecycle line

    - state machines: when something has three or more states, or a wrong move would cause harm (money, access, deletion, publishing), write one table of its states, events and allowed moves, and name the end states: the ones that mean the outcome is reached, and the final ones that mean it failed or was refused. Model it as an explicit enum with a tested transition function in the domain crate, and refuse any move not in the table. Otherwise skip it

## `tdd/property-tests.md`, replaces the "Only legal transitions" line

    - State machine: try every state with every event. A move in the table gives the listed state; any other is refused and changes nothing. No sequence of events reaches an illegal state, and an end state can be reached from every state.

Wording of the two `magos.md` lines tightened after the first review of T2, 29/12/2026: "Tighten the wording"
