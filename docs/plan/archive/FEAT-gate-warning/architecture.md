# Architecture: say when the plan gate is off (FEAT-gate-warning)

One function in `install.sh` answers "is the gate active, off or unknown, and why". One place prints the result, after everything else, for an install, an upgrade and a dry run.

- **Active** means all of: `.claude/hooks/plan-gate.sh` is a normal file; the project's `.claude/settings.json` has a `PreToolUse` entry whose command runs that file and whose matcher covers both `Edit` and `Write`; and `disableAllHooks` is not true.
- The settings are read as JSON with `jq`, never searched as text, so a comment-like string or a hook under another event does not count.
- **Unknown** when `jq` is missing or the file cannot be read as JSON. It is never reported as active.
- The template's settings are saved as `.claude/settings.harness.json`, the same idea as the existing `CLAUDE.harness.md`: written only when no file or link has that name, through the installer's existing write checks, and not committed. A dry run says it would be added.
- The owner's `.claude/settings.json` is only read. The exit code does not change.
- `--help` is handled before the target folder is looked at.

Not included:
- **Missing `jq`:** `scripts/doctor.sh` has warned about it since S47-T2.
- **Sandbox wording:** the installer no longer says the sandbox is on, so there is no false claim to fix. A test keeps it that way.
- **`install.ps1`:** it does not get the warning. S31 replaces it.
- **Settings outside the project** (`.claude/settings.local.json`, the home folder, managed settings) can also turn hooks off. They are not checked, and `docs/plan-gate.md` will say so.
