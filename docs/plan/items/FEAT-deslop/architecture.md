# Architecture: plainer mockups from the artificer (FEAT-deslop)

Seven bullets go into `artificer.md` after the "Sentence case" bullet and before "Write no app code". Nothing else in the file changes.

## Exact wording

<!-- rules:start -->
- Copy: cut any text the user can act without, and state each fact once per screen. Use one term per concept across all screens. Buttons name the action ("Create project", not "Submit"). Put longer help in a visible "Learn more" or expandable section, not a tooltip. Give an input a hint only when it needs a format or a limit.
- Never invent metrics, customer names, quotes or testimonials. Use plain sample data and label it as sample.
- No eyebrow labels, all caps, "01" style numbering, glows, pulsing dots, coloured left borders or borders inside borders. Use a pill only for a status the user must notice, never for the normal case.
- One dominant element per screen. Group related items by spacing, and put each control beside what it changes.
- Mock up the empty, loading and error states that apply, each as its own file named `<screen>-<state>.html`. An empty state says what the user will get. Loading keeps the layout of the loaded screen.
- Behaviour a static mockup cannot show goes in the draft criteria where it applies: full rows are clickable, long lists are capped with "Show more", tabs and filters are kept in the URL (web only), and a modal never opens another modal.
- Before you report, check each mockup against these rules, using its screenshots if you have them, and remove what fails.
<!-- rules:end -->

## Decisions
- **Own file per state.** A state stacked under the main screen would break "one dominant element" and spoil the screenshot.
- **In the agent, not the `ux` skill.** The agent does the work, and one place avoids a second copy.
- **"One primary button per screen" and "no emoji, icons or gradients" are not repeated.** They are already rules.
- **An owner's own design system** still replaces tokens and roles only. The existing "keep every other rule" line covers the new rules.

## Limits
- The test proves the words are there, not that the agent follows them. AC-5 is one sample, not a measurement.
- More states mean more mockup files and more agent tokens per screen. The amount is unknown.
