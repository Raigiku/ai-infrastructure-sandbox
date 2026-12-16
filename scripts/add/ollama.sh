#!/usr/bin/env bash
# Add-on: Ollama inside the workspace container.
#
# Installs the official Ollama release binary (github.com/ollama/ollama,
# served from ollama.com/download) as root into /usr. Run `ollama serve` as
# the agent user so models land in ~/.ollama and persist in the home volume.
# The server is a process like the CCR gateway: start it in tmux, and start
# it again after container restarts.
#
# Performance note: inside a container Ollama runs CPU-only (macOS/OrbStack
# does not pass the GPU through). On a Mac, native host Ollama uses the GPU
# (Metal) and is much faster; in-container tools can use it at
# http://host.docker.internal:11434/v1 instead.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

require_container_running

if have_root ollama; then
    info "Ollama already installed"
else
    info "Installing Ollama (official release, as root)..."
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
# Remove any previous install before extracting (official install.sh does the
# same) so updates never leave mixed runner libraries behind.
rm -rf /usr/lib/ollama /usr/local/lib/ollama
curl -fsSL "https://ollama.com/download/ollama-linux-${ARCH}.tar.zst" | zstd -d | tar -x -C /usr
EOF
    ok "Ollama installed"
fi

verify_root_tool ollama

echo
echo "Ollama is a process inside the workspace (CPU-only in a container)."
echo "Start the server (ideally in tmux so it survives disconnects):"
echo "  ollama serve"
echo
echo "Pull and run models inside the workspace:"
echo "  ollama pull llama3.2"
echo
echo "Models persist in ~/.ollama (home volume). For host access to the API:"
echo "  ./scripts/preview.sh 11434"
echo
echo "Faster alternative on a Mac: run Ollama natively on the host (GPU/Metal)"
echo "and point in-container tools at http://host.docker.internal:11434/v1."
