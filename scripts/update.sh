#!/usr/bin/env bash
# Update installed add-on tools to their latest releases, then verify them.
#
# Usage:
#   ./scripts/update.sh               # update everything that is installed
#   ./scripts/update.sh codex claude  # update only the named tools
#
# Tools that are not installed are skipped, so this is safe to run blindly.
# Each update is verified in a fresh login shell before it is reported [OK].
#
# Ollama is opt-in ('update.sh ollama'): its release tarball is ~1.6 GB, so a
# plain 'update.sh' notes-and-skips it rather than downloading unconditionally.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=add/_lib.sh
source "$ROOT_DIR/scripts/add/_lib.sh"

require_container_running

update_node() {
    have_root node || { info "node not installed; skipping"; return 0; }
    info "Updating node (apt, within NODE_MAJOR_VERSION=${NODE_MAJOR_VERSION:-22})..."
    run_root <<'EOF'
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --only-upgrade nodejs
apt-get clean
rm -rf /var/lib/apt/lists/*
EOF
    verify_root_tool node
    ok "node updated"
}

update_pnpm() {
    have_agent pnpm || { info "pnpm not installed; skipping"; return 0; }
    info "Updating pnpm..."
    run_agent <<'EOF'
npm install -g pnpm@latest
EOF
    verify_agent_tool pnpm
    ok "pnpm updated"
}

update_claude() {
    have_agent claude || { info "claude not installed; skipping"; return 0; }
    info "Updating Claude Code (official installer)..."
    run_agent <<'EOF'
curl -fsSL https://claude.ai/install.sh | bash
EOF
    verify_agent_tool claude
    ok "Claude Code updated"
}

update_codex() {
    have_agent codex || { info "codex not installed; skipping"; return 0; }
    info "Updating Codex CLI (npm)..."
    run_agent <<'EOF'
npm install -g @openai/codex@latest
EOF
    verify_agent_tool codex
    ok "Codex CLI updated"
}

update_opencode() {
    have_agent opencode || { info "opencode not installed; skipping"; return 0; }
    info "Updating OpenCode (official installer)..."
    run_agent <<'EOF'
curl -fsSL https://opencode.ai/v2/install | bash
EOF
    verify_agent_tool opencode
    ok "OpenCode updated"
}

update_ccr() {
    have_agent ccr || { info "ccr not installed; skipping"; return 0; }
    info "Updating Claude Code Router (npm)..."
    run_agent <<'EOF'
npm install -g @musistudio/claude-code-router@latest
EOF
    verify_agent_tool ccr
    ok "Claude Code Router updated"
}

update_ollama() {
    have_root ollama || { info "ollama not installed; skipping"; return 0; }
    info "Updating Ollama (official release; large download)..."
    run_root <<'EOF'
set -e
export DEBIAN_FRONTEND=noninteractive
case "$(uname -m)" in
    aarch64|arm64) ARCH=arm64 ;;
    x86_64|amd64)  ARCH=amd64 ;;
    *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac
apt-get update
apt-get install -y zstd ca-certificates
apt-get clean
rm -rf /var/lib/apt/lists/*
rm -rf /usr/lib/ollama /usr/local/lib/ollama
curl -fsSL "https://ollama.com/download/ollama-linux-${ARCH}.tar.zst" | zstd -d | tar -x -C /usr
EOF
    verify_root_tool ollama
    ok "Ollama updated"
}

if [[ $# -eq 0 ]]; then
    update_node
    update_pnpm
    update_claude
    update_codex
    update_opencode
    update_ccr
    if have_root ollama; then
        info "ollama skipped (large download; opt in with: $0 ollama)"
    fi
else
    for tool in "$@"; do
        case "$tool" in
            node)     update_node ;;
            pnpm)     update_pnpm ;;
            claude)   update_claude ;;
            codex)    update_codex ;;
            opencode) update_opencode ;;
            ccr)      update_ccr ;;
            ollama)   update_ollama ;;
            *) fail "Unknown tool: $tool (expected: node pnpm claude codex opencode ccr ollama)" ;;
        esac
    done
fi
