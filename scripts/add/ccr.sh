#!/usr/bin/env bash
# Add-on (optional): Claude Code Router (CCR) inside the workspace container.
#
# Installs CCR as an npm global (same pattern as the other tools) and wires
# Claude Code to route through it. The gateway runs in the same container as
# Claude Code, so it is reached at http://localhost:3456 — no second container,
# no Docker networking.
#
# Usage: ./scripts/add/ccr.sh [CCR_CLIENT_API_KEY]
#
# The gateway is a process, not a container: start it with 'ccr serve'
# (ideally in tmux) after installing and after each workspace restart.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

require_container_running

if ! have_root node; then
    fail "Node.js is missing. Run scripts/add/basics.sh first."
fi

if have_agent ccr; then
    info "Claude Code Router already installed"
else
    info "Installing Claude Code Router (npm global, as agent)..."
    run_agent <<'EOF'
npm install -g @musistudio/claude-code-router
EOF
    ok "Claude Code Router installed"
fi

ensure_path 'export PATH="$HOME/.npm-global/bin:$PATH"'
ok "PATH configured for login shells"

verify_agent_tool ccr

# Wire Claude Code to the in-container gateway. Never clobber existing
# settings; without an argument a placeholder token is written.
CCR_CLIENT_KEY="${1:-REPLACE_WITH_CCR_CLIENT_API_KEY}"
run_agent "$CCR_CLIENT_KEY" <<'EOF'
KEY="$1"
SETTINGS="$HOME/.claude/settings.json"
mkdir -p "$HOME/.claude"
if [[ -f "$SETTINGS" ]]; then
    if grep -q 'ANTHROPIC_BASE_URL' "$SETTINGS"; then
        echo "[INFO] Claude Code already wired to a gateway (settings.json preserved)"
        exit 0
    fi
    echo "[FAIL] $SETTINGS exists without ANTHROPIC_BASE_URL. Edit it manually to add the env block; refusing to overwrite." >&2
    exit 1
fi
cat > "$SETTINGS" <<JSON
{
  "env": {
    "ANTHROPIC_BASE_URL": "http://localhost:3456",
    "ANTHROPIC_AUTH_TOKEN": "$KEY",
    "CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY": "1"
  }
}
JSON
echo "[OK] Claude Code settings written to $SETTINGS"
EOF

echo
echo "CCR is a process inside the workspace, not a separate container."
echo "Start the gateway (ideally in tmux so it survives disconnects):"
echo "  ccr serve"
echo
echo "Management UI - forward port 3458 to the host in another terminal:"
echo "  ./scripts/preview.sh 3458"
echo
echo "Then open http://localhost:3458, configure a provider, and create a"
echo "client API key under 'API Keys'."
if [[ "$CCR_CLIENT_KEY" == "REPLACE_WITH_CCR_CLIENT_API_KEY" ]]; then
    echo "Replace REPLACE_WITH_CCR_CLIENT_API_KEY in ~/.claude/settings.json"
    echo "inside the workspace with that client key, or re-run:"
    echo "  scripts/add/ccr.sh YOUR_CCR_CLIENT_API_KEY"
fi
