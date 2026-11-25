#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT_DIR/.env"
COMPOSE_FILE="$ROOT_DIR/workspace/compose.yaml"
CCR_DIR="$ROOT_DIR/claude-code-router"

BUILD=false
if [[ "${1:-}" == "--build" ]]; then
    BUILD=true
elif [[ $# -gt 0 ]]; then
    echo "Usage: $0 [--build]"
    exit 2
fi

ok()   { echo "[OK]   $1"; }
warn() { echo "[INFO] $1"; }
fail() { echo "[FAIL] $1"; exit 1; }

echo "AI Infrastructure bootstrap check"
echo "---------------------------------"

command -v docker >/dev/null 2>&1 || fail "Docker CLI not found"
command -v git >/dev/null 2>&1 || fail "Git not found"
ok "Docker and Git installed"

docker info >/dev/null 2>&1 || fail "Docker engine is not running"
ok "Docker engine reachable"

[[ -f "$ENV_FILE" ]] || fail "Missing .env. Copy .env.example to .env and configure it."
[[ -f "$COMPOSE_FILE" ]] || fail "Missing workspace Compose file"
[[ -f "$ROOT_DIR/workspace/Dockerfile" ]] || fail "Missing workspace Dockerfile"
[[ -f "$ROOT_DIR/workspace/entrypoint.sh" ]] || fail "Missing workspace entrypoint"
ok "Workspace configuration files present"

docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" config --quiet \
    || fail "Workspace Compose configuration is invalid"
ok "Workspace Compose configuration valid"

CCR_COMPOSE_FILE="$ROOT_DIR/ccr/compose.yaml"
CCR_ENV_FILE="$ROOT_DIR/ccr/.env"
CCR_ENV_TEMPLATE="$ROOT_DIR/ccr/.env.example"

[[ -f "$CCR_COMPOSE_FILE" ]] || fail "Missing CCR Compose file"

if [[ -f "$CCR_ENV_FILE" ]]; then
    CCR_CHECK_ENV="$CCR_ENV_FILE"
else
    CCR_CHECK_ENV="$CCR_ENV_TEMPLATE"
    warn "CCR local .env not created yet; validating against the example"
fi

docker compose --env-file "$CCR_CHECK_ENV" -f "$CCR_COMPOSE_FILE" config --quiet \
    || fail "CCR Compose configuration is invalid"
ok "CCR Compose configuration valid"

[[ -d "$CCR_DIR/.git" ]] \
    && ok "CCR source repository present" \
    || warn "CCR source repository missing; it will need to be cloned"

[[ -f "$CCR_DIR/.env" ]] \
    && ok "CCR environment file present" \
    || warn "CCR .env missing; configure it before starting CCR on this machine"

docker volume inspect claude_agent_data >/dev/null 2>&1 \
    && ok "Claude data volume exists" \
    || warn "Claude data volume not found (normal on a new laptop)"

docker network inspect claude-code-router_default >/dev/null 2>&1 \
    && ok "CCR Docker network exists" \
    || warn "CCR network not found (normal before CCR is started)"

if docker ps --format '{{.Names}}' | grep -qx 'claude-workspace'; then
    ok "Existing claude-workspace container is running"
else
    warn "No running claude-workspace container found"
fi

echo
if [[ "$BUILD" == true ]]; then
    echo "Building workspace image only..."
    docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" build workspace
    ok "Workspace image built. No containers were started or replaced."
else
    echo "Checks complete. No containers, images, volumes, or networks were changed."
    echo "To build the workspace image without starting it, run:"
    echo "  $0 --build"
fi
