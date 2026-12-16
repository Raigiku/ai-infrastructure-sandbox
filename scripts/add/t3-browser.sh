#!/usr/bin/env bash
# Install the Ubuntu 24.04 libraries and fonts for T3 Code's remote browser.
# Run from the Docker host. T3 downloads Chromium when the browser is opened.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

command -v docker >/dev/null 2>&1 || fail "Docker CLI is unavailable. Run this script from the Docker host."
require_container_running

run_root < "$ROOT_DIR/workspace/install-t3-browser-deps.sh"

run_agent <<'EOF' || fail "Fontconfig could not find a readable system font for the agent user."
set -euo pipefail
font="$(fc-match --format '%{file}' sans-serif)"
[[ -r "$font" ]]
EOF

ok "T3 browser dependencies ready. Reopen the browser in T3 Code."
