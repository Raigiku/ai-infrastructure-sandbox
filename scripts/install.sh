#!/usr/bin/env bash
# Fresh installer: creates a clean workspace container from this repository.
#
# Works on any machine with a Docker engine (macOS/OrbStack recommended, but
# Linux and other hosts are supported). Machine-specific settings live in .env,
# generated with defaults on first run and preserved afterwards.
#
# The installer only runs on a fresh setup: it refuses to replace existing
# containers or data volumes.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT_DIR/.env"

ok()   { echo "[OK] $1"; }
info() { echo "[INFO] $1"; }
fail() { echo "[FAIL] $1"; exit 1; }

echo "AI Infrastructure - Fresh Installer"
echo "=================================="

# Required host tools
for cmd in docker ssh-keygen; do
    command -v "$cmd" >/dev/null 2>&1 || fail "$cmd is missing. Install the required tools first."
done

docker info >/dev/null 2>&1 || fail "Docker engine is unavailable. Start it and try again."
ok "Docker engine reachable"

# Compose v2 must be available as a docker CLI subcommand. It is missing when a
# non-bundled docker client (e.g. a Homebrew one) shadows OrbStack's. The
# legacy v1 'docker-compose' cannot run this configuration (no secrets
# support), so v2 is a hard requirement.
if ! docker compose version >/dev/null 2>&1; then
    fail "docker compose (v2) is not available in this docker CLI; v2 is required (the legacy v1 docker-compose cannot run this configuration). If you use OrbStack, make sure OrbStack's docker comes first in PATH (check 'which -a docker'), or install the Compose plugin into ~/.docker/cli-plugins/docker-compose."
fi
ok "docker compose (v2) available"

# Portability notes: warnings only, any Docker host is supported
if [[ "$(uname -s)" != "Darwin" ]]; then
    info "Not running on macOS. Continuing; any Docker host works."
fi
if [[ "$(uname -m)" != "arm64" && "$(uname -m)" != "aarch64" ]]; then
    info "Non-ARM architecture ($(uname -m)); the ubuntu:24.04 base image supports it."
fi

# Machine-specific environment: generate on first run, preserve afterwards
if [[ ! -f "$ENV_FILE" ]]; then
    t3_browser="${WORKSPACE_T3_BROWSER:-0}"
    [[ "$t3_browser" == 0 || "$t3_browser" == 1 ]] || fail "Set WORKSPACE_T3_BROWSER to 0 or 1."
    info "Generating a new .env with defaults..."
    cat > "$ENV_FILE" <<ENV
AI_WORKSPACE_DIR=$HOME/Documents/ai-workspace
SSH_KEY_PATH=$HOME/.ssh/ai_workspace
WORKSPACE_SSH_PORT=2222
WORKSPACE_CONTAINER_NAME=ai-workspace
WORKSPACE_VOLUME_NAME=ai_workspace_home
WORKSPACE_T3_BROWSER=$t3_browser
AGENT_USER=agent
NODE_MAJOR_VERSION=22
ENV
    chmod 600 "$ENV_FILE"
    ok "Workspace environment created: $ENV_FILE (edit it to customize this machine)"
else
    info "Existing .env preserved"
fi

set -a
# Values were written fully resolved by this installer or by hand from
# .env.example.
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

: "${AI_WORKSPACE_DIR:?Set AI_WORKSPACE_DIR in .env}"
: "${SSH_KEY_PATH:?Set SSH_KEY_PATH in .env}"
: "${WORKSPACE_SSH_PORT:?Set WORKSPACE_SSH_PORT in .env}"
: "${WORKSPACE_CONTAINER_NAME:?Set WORKSPACE_CONTAINER_NAME in .env}"
: "${WORKSPACE_VOLUME_NAME:?Set WORKSPACE_VOLUME_NAME in .env}"
: "${AGENT_USER:?Set AGENT_USER in .env}"

case "${WORKSPACE_T3_BROWSER:-0}" in
    0|1) ;;
    *) fail "Set WORKSPACE_T3_BROWSER to 0 or 1 in .env." ;;
esac

# Never replace existing resources
if docker ps -a --format '{{.Names}}' | grep -qx "$WORKSPACE_CONTAINER_NAME"; then
    fail "Container $WORKSPACE_CONTAINER_NAME already exists. This installer only runs on a fresh setup."
fi

if docker volume inspect "$WORKSPACE_VOLUME_NAME" >/dev/null 2>&1; then
    fail "Docker volume $WORKSPACE_VOLUME_NAME already exists. Refusing to reuse existing data."
fi

if docker ps --format '{{.Ports}}' | grep -q ":${WORKSPACE_SSH_PORT}->"; then
    fail "Port ${WORKSPACE_SSH_PORT} is already used by a running container. Set a different WORKSPACE_SSH_PORT in .env."
fi

# Best-effort pre-flight for non-Docker listeners on the SSH port (uses
# bash's /dev/tcp; failure to probe is treated as port-free and compose will
# still catch a real bind conflict).
if (exec 3<>"/dev/tcp/127.0.0.1/${WORKSPACE_SSH_PORT}") 2>/dev/null; then
    exec 3>&- 3<&- || true
    fail "Something is already listening on port ${WORKSPACE_SSH_PORT} (not necessarily Docker). Set a different WORKSPACE_SSH_PORT in .env."
fi

# Required project files
for project_file in workspace/Dockerfile workspace/compose.yaml workspace/entrypoint.sh .env.example; do
    [[ -f "$ROOT_DIR/$project_file" ]] || fail "Required file missing: $project_file"
done
ok "Project files present"

# SSH key
mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"

if [[ -e "$SSH_KEY_PATH" && ! -f "$SSH_KEY_PATH" ]]; then
    fail "SSH private-key path exists but is not a regular file: $SSH_KEY_PATH"
fi

if [[ -e "${SSH_KEY_PATH}.pub" && ! -f "${SSH_KEY_PATH}.pub" ]]; then
    fail "SSH public-key path exists but is not a regular file: ${SSH_KEY_PATH}.pub"
fi

if [[ -f "$SSH_KEY_PATH" && ! -f "${SSH_KEY_PATH}.pub" ]]; then
    ssh-keygen -y -f "$SSH_KEY_PATH" > "${SSH_KEY_PATH}.pub"
elif [[ ! -f "$SSH_KEY_PATH" && -f "${SSH_KEY_PATH}.pub" ]]; then
    fail "Public key exists without its private key. Refusing to overwrite it."
elif [[ ! -f "$SSH_KEY_PATH" && ! -f "${SSH_KEY_PATH}.pub" ]]; then
    info "Generating a new SSH key..."
    ssh-keygen -t ed25519 -a 64 -f "$SSH_KEY_PATH" -N "" -C "ai-workspace"
fi

chmod 600 "$SSH_KEY_PATH"
chmod 644 "${SSH_KEY_PATH}.pub"
ok "SSH key ready: $SSH_KEY_PATH"

# Workspace directory
mkdir -p "$AI_WORKSPACE_DIR"
ok "Workspace directory ready: $AI_WORKSPACE_DIR"

# Use the same Compose configuration as subsequent workspace rebuilds.
info "Building and starting the workspace container..."
"$ROOT_DIR/scripts/compose.sh" up -d --build
ok "Workspace container started"

echo
echo "Installation complete."
echo
echo "Workspace SSH:"
echo "  ssh -i $SSH_KEY_PATH -p $WORKSPACE_SSH_PORT $AGENT_USER@localhost"
echo
echo "Add tools with the add-on scripts (any combination, idempotent):"
echo "  scripts/add/basics.sh     # Node.js + pnpm"
echo "  scripts/add/claude.sh     # Claude Code"
echo "  scripts/add/codex.sh      # OpenAI Codex CLI (needs basics.sh)"
echo "  scripts/add/opencode.sh   # OpenCode"
echo "  scripts/add/ccr.sh        # optional CCR gateway + Claude Code wiring"
echo "  scripts/add/list.sh       # show what is installed"
