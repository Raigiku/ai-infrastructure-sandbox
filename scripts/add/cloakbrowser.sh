#!/usr/bin/env bash
# Install CloakBrowser for browser automation in the workspace.
# Run from a terminal on the Docker host. Requires scripts/add/basics.sh.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

command -v docker >/dev/null 2>&1 || fail "Docker CLI is unavailable. Run this script from the Docker host."
require_container_running
have_agent npm || fail "npm is missing. Run scripts/add/basics.sh first."

ensure_chromium_dependencies
ensure_path 'export PATH="$HOME/.npm-global/bin:$PATH"'
if have_agent cloakbrowser && have_cloakbrowser_playwright; then
    info "CloakBrowser CLI and Playwright Core already installed"
else
    info "Installing CloakBrowser with Playwright Core from npm..."
    install_cloakbrowser_packages
fi
verify_agent_tool cloakbrowser
have_cloakbrowser_playwright || fail "Could not find CloakBrowser's compatible Playwright Core package."

# Give the vendor's installer a terminal for its first-run license prompt.
exec_options=(-u "$AGENT_USER" -e HOME="$AGENT_HOME" -e USER="$AGENT_USER" -e CLOAKBROWSER_LICENSE_KEY)
if [[ -t 0 && -t 1 ]]; then
    exec_options+=(-it)
fi
info "Downloading or checking CloakBrowser's Chromium build..."
docker exec "${exec_options[@]}" "$CONTAINER_NAME" bash -lc 'cloakbrowser install'
ok "CloakBrowser, Playwright Core, and Chromium are installed."
