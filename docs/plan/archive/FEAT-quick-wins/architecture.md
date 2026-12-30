# Architecture: four quick wins (FEAT-quick-wins)

No new component, dependency or data store.

- **Installer text:** `install.sh` has two filters, `clean` (keeps newlines) and `clean_answer` (removes them). Both call one new helper that removes the UTF-8 bytes of U+0080 to U+009F, U+202A to U+202E and U+2066 to U+2069, the same set as `StripCtl` in `install.ps1`.
  - It repeats until nothing is left to remove, because taking out one character can join the bytes around it into another.
  - It works on bytes, so other UTF-8 text (accents, emoji) is unchanged. It must run on bash 3.2 and the tools macOS ships.
- **Caps line:** `run.sh` builds it from `$budget`, `$turns` and `$timeout_secs` after they are checked as numbers. The first prompt line stays exactly `UNATTENDED RUN`. The caps are enforced as before.
- **Harness text:** the `CLAUDE.md` and `intent-interview` wording goes in `template/` and the same edit in the root copy. The size limit for `template/CLAUDE.md` in `tests/template_test.sh` rises from 2150 to 2400 characters, because the file is at 2140 now.

Not included: `eval-set` is not re-run, because it is paid. A later "before" baseline can use the older version in git, as backlog item 2 says.
