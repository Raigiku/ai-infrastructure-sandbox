#!/usr/bin/env bash
# Add-on (optional): Claude Code Router (CCR) gateway + Claude Code wiring.
#
# Starts the CCR container, attaches the workspace to its Docker network, and
# writes ~/.claude/settings.json inside the workspace so Claude Code routes
# through the gateway. Nothing CCR-related happens unless this script is run.
#
# Usage: ./scripts/add/ccr.sh [CCR_CLIENT_API_KEY]
# Without an argument the settings file gets a placeholder to replace.
#
# Note: recreating the workspace container drops its network attachment, so
# re-run this script after any workspace rebuild.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

CCR_DIR="$ROOT_DIR/claude-code-router"
CCR_ENV_FILE="$ROOT_DIR/ccr/.env"
CCR_NETWORK="claude-code-router_default"

require_container_running
require_compose_v2

for cmd in git openssl; do
    command -v "$cmd" >/dev/null 2>&1 || fail "$cmd is missing. Install the required tools first."
done

# 1. CCR upstream source (cloned separately; excluded from this repository)
if [[ -d "$CCR_DIR/.git" ]]; then
    info "CCR source repository already present"
elif [[ -e "$CCR_DIR" ]]; then
    fail "$CCR_DIR exists but is not a Git repository."
else
    info "Cloning CCR upstream repository..."
    git clone https://github.com/musistudio/claude-code-router.git "$CCR_DIR"
fi

# 2. Machine-specific CCR environment. Defaults assume macOS + OrbStack (the
# reference setup), where OrbStack's built-in HTTPS hostname is used; on any
# other Docker host the gateway is reached on localhost.
if [[ -f "$CCR_ENV_FILE" ]]; then
    info "Existing CCR .env preserved"
else
    CCR_HOST_PORT="${CCR_HOST_PORT:-3458}"
    if [[ "$(uname -s)" == "Darwin" ]]; then
        CCR_PUBLIC_BASE_URL="https://ccr.claude-code-router.orb.local"
    else
        CCR_PUBLIC_BASE_URL="http://localhost:${CCR_HOST_PORT}"
    fi
    CCR_TOKEN="$(openssl rand -hex 32)"
    cat > "$CCR_ENV_FILE" <<ENV
CCR_HOST_PORT=$CCR_HOST_PORT
CCR_WEB_AUTH_TOKEN=$CCR_TOKEN
CCR_PUBLIC_BASE_URL=$CCR_PUBLIC_BASE_URL
CCR_WEB_ALLOWED_ORIGINS=$CCR_PUBLIC_BASE_URL
ENV
    chmod 600 "$CCR_ENV_FILE"
    ok "Fresh CCR web token generated (gateway URL: $CCR_PUBLIC_BASE_URL)"
    unset CCR_TOKEN CCR_PUBLIC_BASE_URL
fi

# 3. Build and start CCR. CCR configuration reaches compose through the
# exported environment rather than --env-file, for the same portability
# reasons as scripts/install.sh.
info "Building and starting CCR..."
set -a
# shellcheck disable=SC1090
source "$CCR_ENV_FILE"
set +a
docker compose -f "$ROOT_DIR/ccr/compose.yaml" up -d --build
ok "CCR started"

# 4. Attach the workspace to the CCR network (idempotent)
CONNECTED="$(docker network inspect -f '{{range .Containers}}{{.Name}} {{end}}' "$CCR_NETWORK" 2>/dev/null || true)"
if [[ "$CONNECTED" == *"$CONTAINER_NAME"* ]]; then
    info "Workspace already attached to the CCR network"
else
    docker network connect "$CCR_NETWORK" "$CONTAINER_NAME"
    ok "Workspace attached to the CCR network"
fi

# 5. Wire Claude Code to the gateway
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
    "ANTHROPIC_BASE_URL": "http://ccr:8080",
    "ANTHROPIC_AUTH_TOKEN": "$KEY",
    "CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY": "1"
  }
}
JSON
echo "[OK] Claude Code settings written to $SETTINGS"
EOF

echo
CCR_URL="$(sed -n 's/^CCR_PUBLIC_BASE_URL=//p' "$CCR_ENV_FILE")"
echo "CCR web interface:"
echo "  ${CCR_URL:-https://ccr.claude-code-router.orb.local}"
echo
echo "CCR web authentication token: $CCR_ENV_FILE"
if [[ "$CCR_CLIENT_KEY" == "REPLACE_WITH_CCR_CLIENT_API_KEY" ]]; then
    echo "No client API key was given. Replace REPLACE_WITH_CCR_CLIENT_API_KEY in"
    echo "~/.claude/settings.json inside the workspace, then re-run this script"
    echo "with the key to update it:"
    echo "  scripts/add/ccr.sh YOUR_CCR_CLIENT_API_KEY"
fi
