# UX and acceptance criteria

Item `FEAT-easy-install`.

No screens. What the computer check prints, as an example:

    OK       Claude Code 2.1.357
    MISSING  jq: the plan gate refuses every edit without it
             To fix: sudo apt-get install jq
    Nothing was installed or changed.

- AC-158: `LICENSE`, the README and the plugin manifest state the licence chosen in D-S49-3, and the `security-audit` skill keeps its MIT licence.
- AC-140: `doctor.sh` changes nothing, names each missing item with a reason and a fix command for macOS, Debian or Ubuntu, Fedora or WSL2, and exits 1 if a required item is missing. On an unknown system it says so and does not guess a command.
- AC-141: `install.sh --answers <file>` reads the six answers as plain text, never runs them, and asks nothing. A missing, repeated or unknown answer stops it before any file is written.
- AC-142: When the installer cannot write to a path it needs, such as inside a sandbox, it stops before writing anything and prints the command to run in a terminal.
- AC-143: `/armature:setup` starts only when the user types it. It runs `doctor` first and stops on a missing item, shows the answers and target folder, and installs only after a yes. On native Windows it changes nothing and explains WSL2.
- AC-144: The plugin adds no hooks, agents, MCP servers or `bin/` folder, and holds no second copy of the installer or template in git. An install through it gives the same files as `install.sh`.
- AC-145: In a project that already has Armature, setup shows a dry run, then upgrades only after a yes and Claude Code's own approval prompt. Without both, it changes nothing and prints the terminal command. No deny, ask or sandbox rule is loosened.
- AC-146: The release zip is built from a tag, contains no links, installs with no network access, and has a published SHA-256. Building the same tag twice gives the same hash.
- AC-147: The README lists every item in the table above, and a person who has not used Armature completes each route from the README alone.
- AC-148: `install.sh --upgrade --dry-run` lists what would be replaced, added, kept and removed, and changes no file. `--upgrade` inside Claude Code still refuses without `--approved-in-chat`.
- AC-149: The README's download line names one version and its SHA-256. A changed, cut-off or missing download runs nothing and leaves the project unchanged. It works with the tools that come with macOS, Ubuntu and WSL2, or says what is missing.
