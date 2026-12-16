#!/usr/bin/env bash
# Install Camoucat's Playwright launcher and its Firefox build.
# Run from the Docker host. Requires basics.sh with Node.js 22.15 or later.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

command -v docker >/dev/null 2>&1 || fail "Docker CLI is unavailable. Run this script from the Docker host."
require_container_running
have_agent npm || fail "npm is missing. Run scripts/add/basics.sh first."

ensure_firefox_dependencies
ensure_path 'export PATH="$HOME/.local/bin:$PATH"'
if have_agent camoucat; then
    info "Camoucat already installed"
else
    info "Installing Camoucat and its Playwright dependency from npm..."
    install_camoucat_package
fi
verify_agent_tool camoucat

run_agent <<'EOF'
bash -lc 'camoucat fetch'
EOF
ok "Camoucat and its Firefox build are installed."
