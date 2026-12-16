#!/usr/bin/env bash
# Add-on: Node.js + pnpm inside the workspace container.
#
# Node is installed via apt as root (lost on container rebuild, reinstalled by
# re-running this script). npm globals live under the agent home and persist in
# the home volume.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

NODE_MAJOR_VERSION="${NODE_MAJOR_VERSION:-22}"

require_container_running

if have_root node; then
    info "Node.js already installed"
else
    info "Installing Node.js ${NODE_MAJOR_VERSION}.x (apt, as root)..."
    run_root <<EOF
export DEBIAN_FRONTEND=noninteractive
curl -fsSL https://deb.nodesource.com/setup_${NODE_MAJOR_VERSION}.x | bash -
apt-get update
apt-get install -y nodejs
apt-get clean
rm -rf /var/lib/apt/lists/*
EOF
    ok "Node.js installed"
fi

info "Configuring npm global prefix (persists in the home volume)..."
run_agent <<'EOF'
npm config set prefix "$HOME/.npm-global"
mkdir -p "$HOME/.npm-global"
EOF

if have_agent pnpm; then
    info "pnpm already installed"
else
    info "Installing pnpm (npm global, as agent)..."
    run_agent <<'EOF'
npm install -g pnpm@latest
EOF
    ok "pnpm installed"
fi

ensure_path 'export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"'
ok "PATH configured for login shells"

verify_root_tool node
verify_agent_tool pnpm
ok "Basics ready: node + npm + pnpm (verified in a fresh login shell)"
