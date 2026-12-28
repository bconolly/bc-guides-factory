# Architecture: unattended runs on a stock Mac

- `capabilities/_lib/proc.sh` stays the one place that starts and stops process groups. It uses `setsid` when present. Otherwise it uses `perl` with `POSIX::setsid` and `exec`, which keeps the process ID and gives a new process group.
- The benchmark tools (`replay.sh`, `run-pilot.sh`) have other Mac gaps (`timeout`, newer bash), so they keep requiring real `setsid`.
- `.github/workflows/test.yml` gets a macOS job that runs `autonomous_test.sh`, `autonomous_settings_test.sh` and `autonomous_check_test.sh` with `/bin/bash` and a fake claude.
- Known from a Linux run with bash 3.2.57: the SIGTERM check in `autonomous_test.sh` signals a subshell, not the runner, so it needs `exec`. The fake claude's `detached` mode calls `setsid`.
- The autonomous README stops telling Mac users to install `setsid`.

Not proven by this work: claude's login with the cleared environment, the macOS sandbox with these settings, and `git commit` inside it.
