#!/usr/bin/env bash
# Install Patchright and its compatible Chromium build.
# Run from the Docker host. Requires scripts/add/basics.sh.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

command -v docker >/dev/null 2>&1 || fail "Docker CLI is unavailable. Run this script from the Docker host."
require_container_running
have_agent npm || fail "npm is missing. Run scripts/add/basics.sh first."

ensure_chromium_dependencies
ensure_path 'export PATH="$HOME/.npm-global/bin:$PATH"'
if have_agent patchright; then
    info "Patchright already installed"
else
    info "Installing Patchright from npm..."
    run_agent <<'EOF'
npm install -g patchright@latest --prefix "$HOME/.npm-global" --engine-strict
EOF
fi
verify_agent_tool patchright

run_agent <<'EOF'
bash -lc 'patchright install chromium'
EOF
ok "Patchright and Chromium are installed."
