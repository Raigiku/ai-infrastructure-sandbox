#!/usr/bin/env bash
# Add-on: common development basics inside the workspace container.
#
# The layer most AI-coding workflows lean on:
# - Node.js + pnpm (npm globals persist in the home volume)
# - tmux (keeps 'ccr serve' / 'ollama serve' alive across SSH disconnects)
# - build-essential + python3 (node-gyp and most toolchains need them)
# - ripgrep, jq, less, neovim (search, JSON, pager, editor)
#
# Apt-level tools are lost on container rebuild; re-run this script to
# restore them. npm globals and the PATH configuration persist in the home
# volume and are detected and skipped.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

NODE_MAJOR_VERSION="${NODE_MAJOR_VERSION:-22}"
BASICS_PACK="tmux build-essential ripgrep jq less python3 python3-pip python3-venv neovim"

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

if have_root tmux; then
    info "Development basics already installed"
else
    info "Installing development basics (apt, as root)..."
    run_root <<EOF
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ${BASICS_PACK}
apt-get clean
rm -rf /var/lib/apt/lists/*
EOF
    ok "Development basics installed"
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
verify_root_tool tmux
verify_agent_tool pnpm
ok "Basics ready: node, pnpm, tmux, ripgrep, jq, less, python3, build tools, neovim"
