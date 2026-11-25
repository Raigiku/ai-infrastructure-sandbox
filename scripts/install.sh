#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKSPACE_DIR="$HOME/Documents/ai-workspace"
SSH_KEY="$HOME/.ssh/claude_orbstack"
CCR_DIR="$ROOT_DIR/claude-code-router"

ok()   { echo "[OK] $1"; }
info() { echo "[INFO] $1"; }
fail() { echo "[FAIL] $1"; exit 1; }

echo "AI Infrastructure - Fresh Mac Installer"
echo "========================================"

# Platform checks
[[ "$(uname -s)" == "Darwin" ]] || fail "This installer requires macOS."
[[ "$(uname -m)" == "arm64" ]] || fail "This installer expects Apple Silicon."

for cmd in docker git ssh-keygen openssl; do
    command -v "$cmd" >/dev/null 2>&1 || fail "$cmd is missing. Install the required tools first."
done

docker info >/dev/null 2>&1 || fail "Docker is unavailable. Start OrbStack and try again."
ok "macOS, Apple Silicon, tools and Docker verified"

# Never replace an existing workspace container
if docker ps -a --format '{{.Names}}' | grep -qx 'claude-workspace'; then
    fail "claude-workspace already exists. This installer only runs on a fresh setup."
fi

if docker ps -a --format '{{.Names}}' | grep -qx 'claude-code-router-ccr-1'; then
    fail "CCR container already exists. Refusing to replace it."
fi

for volume in claude_agent_data claude-code-router_ccr-data; do
    if docker volume inspect "$volume" >/dev/null 2>&1; then
        fail "Docker volume $volume already exists. Refusing to reuse existing data."
    fi
done

# Required project files
[[ -f "$ROOT_DIR/workspace/Dockerfile" ]] || fail "Workspace Dockerfile missing"
[[ -f "$ROOT_DIR/workspace/compose.yaml" ]] || fail "Workspace Compose file missing"
[[ -f "$ROOT_DIR/workspace/entrypoint.sh" ]] || fail "Workspace entrypoint missing"
[[ -f "$ROOT_DIR/ccr/compose.yaml" ]] || fail "CCR Compose file missing"
[[ -f "$ROOT_DIR/ccr/.env.example" ]] || fail "CCR environment template missing"

# SSH key
mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"

if [[ -e "$SSH_KEY" && ! -f "$SSH_KEY" ]]; then
    fail "SSH private-key path exists but is not a regular file."
fi

if [[ -e "$SSH_KEY.pub" && ! -f "$SSH_KEY.pub" ]]; then
    fail "SSH public-key path exists but is not a regular file."
fi

if [[ -f "$SSH_KEY" && ! -f "$SSH_KEY.pub" ]]; then
    ssh-keygen -y -f "$SSH_KEY" > "$SSH_KEY.pub"
elif [[ ! -f "$SSH_KEY" && -f "$SSH_KEY.pub" ]]; then
    fail "Public key exists without its private key. Refusing to overwrite it."
elif [[ ! -f "$SSH_KEY" && ! -f "$SSH_KEY.pub" ]]; then
    info "Generating a new SSH key..."
    ssh-keygen -t ed25519 -a 64 -f "$SSH_KEY" -N "" -C "claude-workspace"
fi

chmod 600 "$SSH_KEY"
chmod 644 "$SSH_KEY.pub"
ok "SSH key ready"

# Workspace directory
mkdir -p "$WORKSPACE_DIR"
ok "Workspace directory ready: $WORKSPACE_DIR"

# Machine-specific workspace environment
if [[ ! -f "$ROOT_DIR/.env" ]]; then
    cat > "$ROOT_DIR/.env" <<ENV
AI_WORKSPACE_DIR=$WORKSPACE_DIR
SSH_AUTHORIZED_KEYS_FILE=$SSH_KEY.pub
WORKSPACE_SSH_PORT=2222
ENV
    chmod 600 "$ROOT_DIR/.env"
    ok "Workspace environment created"
else
    grep -Fxq "AI_WORKSPACE_DIR=$WORKSPACE_DIR" "$ROOT_DIR/.env" \
        || fail "Existing .env has a different workspace directory."
    grep -Fxq "SSH_AUTHORIZED_KEYS_FILE=$SSH_KEY.pub" "$ROOT_DIR/.env" \
        || fail "Existing .env has a different SSH public-key path."
    info "Existing root .env verified and preserved"
fi

# Machine-specific CCR environment
if [[ ! -f "$ROOT_DIR/ccr/.env" ]]; then
    TOKEN="$(openssl rand -hex 32)"
    cat > "$ROOT_DIR/ccr/.env" <<ENV
CCR_WEB_AUTH_TOKEN=$TOKEN
CCR_PUBLIC_BASE_URL=https://ccr.claude-code-router.orb.local
CCR_WEB_ALLOWED_ORIGINS=https://ccr.claude-code-router.orb.local
ENV
    chmod 600 "$ROOT_DIR/ccr/.env"
    unset TOKEN
    ok "Fresh CCR web token generated"
else
    info "Existing CCR .env preserved"
fi

# CCR source
if [[ ! -d "$CCR_DIR/.git" ]]; then
    [[ ! -e "$CCR_DIR" ]] || fail "$CCR_DIR exists but is not a Git repository."
    info "Cloning CCR upstream repository..."
    git clone https://github.com/musistudio/claude-code-router.git "$CCR_DIR"
else
    info "CCR Git checkout already exists; leaving it unchanged"
fi

# Deploy CCR first, which creates its Docker network
info "Building and starting CCR..."
docker compose \
    --env-file "$ROOT_DIR/ccr/.env" \
    -f "$ROOT_DIR/ccr/compose.yaml" \
    up -d --build

ok "CCR deployment started"

# Deploy workspace
info "Building and starting workspace..."
docker compose \
    --env-file "$ROOT_DIR/.env" \
    -f "$ROOT_DIR/workspace/compose.yaml" \
    up -d --build

ok "Workspace deployment started"

echo
echo "Installation commands completed."
echo
echo "Workspace SSH:"
echo "  ssh -i $SSH_KEY -p 2222 agent@localhost"
echo
echo "CCR web interface:"
echo "  https://ccr.claude-code-router.orb.local"
echo
echo "Next: configure your providers in CCR and connect Claude Desktop."
