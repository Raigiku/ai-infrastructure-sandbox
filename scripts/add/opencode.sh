#!/usr/bin/env bash
# Add-on: OpenCode inside the workspace container.
#
# Uses the official OpenCode installer as the agent user; the binary lands in
# ~/.opencode/bin and config/auth persist in the home volume across restarts
# and rebuilds.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

require_container_running

if have_agent opencode; then
    info "OpenCode already installed"
else
    info "Installing OpenCode (official installer, as agent)..."
    run_agent <<'EOF'
curl -fsSL https://opencode.ai/v2/install | bash
EOF
    ok "OpenCode installed"
fi

ensure_path 'export PATH="$HOME/.opencode/bin:$PATH"'
ok "PATH configured for login shells"

verify_agent_tool opencode
ok "OpenCode ready. Run 'opencode' inside the workspace to authenticate."
