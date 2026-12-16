#!/usr/bin/env bash
# Add-on: OpenAI Codex CLI inside the workspace container.
#
# Requires Node.js (scripts/add/basics.sh). Installs as an npm global under the
# agent home, so it persists in the home volume across restarts and rebuilds.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

require_container_running

if ! have_root node; then
    fail "Node.js is missing. Run scripts/add/basics.sh first."
fi

if have_agent codex; then
    info "Codex CLI already installed"
else
    info "Installing Codex CLI (npm global, as agent)..."
    run_agent <<'EOF'
npm install -g @openai/codex
EOF
    ok "Codex CLI installed"
fi

ensure_path 'export PATH="$HOME/.npm-global/bin:$PATH"'
ok "PATH configured for login shells"

verify_agent_tool codex
ok "Codex CLI ready. Run 'codex' inside the workspace to authenticate."
