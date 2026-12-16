#!/usr/bin/env bash
# Forward a workspace container port to the local machine over SSH.
# Usage: ./scripts/preview.sh <container-port>
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT/.env"

if [[ -f "$ENV_FILE" ]]; then
  set -a
  source "$ENV_FILE"
  set +a
fi

PORT="${1:-}"
SSH_USER="${AGENT_USER:-agent}"
SSH_HOST="localhost"
SSH_PORT="${WORKSPACE_SSH_PORT:-2222}"
SSH_KEY="${SSH_KEY_PATH:-$HOME/.ssh/ai_workspace}"
CONTAINER_NAME="${WORKSPACE_CONTAINER_NAME:-ai-workspace}"

if [[ ! "$PORT" =~ ^[0-9]+$ ]] || (( PORT < 1 || PORT > 65535 )); then
  echo "Usage: $0 <container-port>"
  echo "Example: $0 3000"
  exit 1
fi

if [[ ! -f "$SSH_KEY" ]]; then
  echo "SSH key not found: $SSH_KEY"
  exit 1
fi

if ! docker inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null | grep -q true; then
  echo "Error: $CONTAINER_NAME is not running."
  exit 1
fi

echo
echo "AI Workspace — Preview"
echo
echo "Container port: $PORT"
echo "Local URL:      http://localhost:$PORT"
echo
echo "Tunnel active. Press Ctrl+C to stop."
echo

exec ssh \
  -i "$SSH_KEY" \
  -p "$SSH_PORT" \
  -o ExitOnForwardFailure=yes \
  -o ServerAliveInterval=30 \
  -o ServerAliveCountMax=3 \
  -N \
  -L "127.0.0.1:${PORT}:127.0.0.1:${PORT}" \
  "${SSH_USER}@${SSH_HOST}"
