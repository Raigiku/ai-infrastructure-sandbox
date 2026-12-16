#!/usr/bin/env bash
# Add-on: Claude Code inside the workspace container.
#
# Installs user-level under the agent home, so the binary, settings and login
# persist in the home volume across restarts and rebuilds.
# Usage: ./scripts/add/claude.sh [VERSION]   # pin a version, or latest
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

CLAUDE_VERSION="${1:-}"

require_container_running

if have_agent claude; then
    info "Claude Code already installed"
else
    if [[ -n "$CLAUDE_VERSION" ]]; then
        info "Installing Claude Code ${CLAUDE_VERSION} (as agent)..."
        run_agent <<EOF
curl -fsSL https://claude.ai/install.sh | bash -s "$CLAUDE_VERSION"
EOF
    else
        info "Installing Claude Code (latest, as agent)..."
        run_agent <<'EOF'
curl -fsSL https://claude.ai/install.sh | bash
EOF
    fi
    ok "Claude Code installed"
fi

ensure_path 'export PATH="$HOME/.local/bin:$PATH"'
ok "PATH configured for login shells"

verify_agent_tool claude
ok "Claude Code ready. Run 'claude' inside the workspace to authenticate."
