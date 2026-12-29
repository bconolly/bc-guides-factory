#!/usr/bin/env bash
set -euo pipefail
command -v go >/dev/null || { echo 'Go is not on this runner; gitleaks cannot be installed.'; exit 1; }
GOBIN="$RUNNER_TEMP/bin" go install github.com/zricethezav/gitleaks/v8@v8.30.1
"$RUNNER_TEMP/bin/gitleaks" git --no-banner --redact --ignore-gitleaks-allow .
