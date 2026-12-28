# UX: say when the plan gate is off (FEAT-gate-warning)

Terminal output only, no screens. The wording may be tightened while building; the first line's capitals stay.

## Install or upgrade, the gate is not set up

    PLAN GATE NOT ACTIVE: nothing stops code edits before a plan is approved.
      Missing: .claude/settings.json does not run .claude/hooks/plan-gate.sh before edits.
      Your file was not changed. The template's version is in .claude/settings.harness.json.
      Copy its "hooks", "permissions" and "sandbox" parts into your file, then delete the copy.

These are the last lines printed. The usual "Done. Next: ..." line comes before them.

## Other causes, same first line

- `Missing: .claude/hooks/plan-gate.sh is not in the project.`
- `Missing: "disableAllHooks" is true in .claude/settings.json, so no hook runs.`

## It cannot tell

    PLAN GATE NOT CHECKED: jq is missing, or .claude/settings.json is not valid JSON.

## Help

`./install.sh --help` prints the usage lines and exits 0. It changes nothing.
