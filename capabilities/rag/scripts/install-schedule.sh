#!/usr/bin/env bash
# Run scripts/auto-update.sh every day at 06:00 via macOS launchd (if the Mac is asleep, it runs on wake).
#   scripts/install-schedule.sh [HH]      # install (hour 0-23, default 6)
#   scripts/install-schedule.sh --remove
. "$(dirname "$0")/_common.sh"
label="com.bcguides.rag-auto-update"
plist="$HOME/Library/LaunchAgents/$label.plist"
[ "$(uname)" = Darwin ] || die "launchd is macOS only. On Linux add a cron line: 0 6 * * * $ROOT/scripts/auto-update.sh"
if [ "${1:-}" = "--remove" ]; then
  launchctl unload "$plist" 2>/dev/null || true; rm -f "$plist"; say "Removed $label"; exit 0
fi
hour="${1:-6}"
case "$hour" in ''|*[!0-9]*) die "Hour must be 0-23";; esac
[ "$hour" -le 23 ] || die "Hour must be 0-23"
grep -q '^RAG_SOURCE_REPO=' "$ROOT/.env" 2>/dev/null || die "Add RAG_SOURCE_REPO=/absolute/path/to/bc-gramcast to $ROOT/.env first"
mkdir -p "$(dirname "$plist")"
# launchd has a minimal PATH, so pass the current one (finds claude, uv, cargo, node). XML-escaped.
xpath="$(printf '%s' "$PATH" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g')"
cat > "$plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>$ROOT/scripts/auto-update.sh</string></array>
  <key>EnvironmentVariables</key><dict><key>PATH</key><string>$xpath</string><key>HOME</key><string>$HOME</string></dict>
  <key>StartCalendarInterval</key><dict><key>Hour</key><integer>$hour</integer><key>Minute</key><integer>0</integer></dict>
  <key>StandardOutPath</key><string>$ROOT/.auto-update.log</string>
  <key>StandardErrorPath</key><string>$ROOT/.auto-update.log</string>
</dict></plist>
PL
launchctl unload "$plist" 2>/dev/null || true
launchctl load "$plist"
say "Scheduled daily at $(printf '%02d' "$hour"):00. Needs Postgres and Ollama running then. Log: $ROOT/.auto-update.log"
