#!/usr/bin/env bash
# Run Docker Compose with the workspace options saved in .env.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT_DIR/.env"
if [[ -f "$ENV_FILE" ]]; then
    set -a
    # shellcheck disable=SC1090
    source "$ENV_FILE"
    set +a
fi

compose_files=(-f "$ROOT_DIR/workspace/compose.yaml")
case "${WORKSPACE_T3_BROWSER:-0}" in
    0) ;;
    1) compose_files+=(-f "$ROOT_DIR/workspace/compose.t3-browser.yaml") ;;
    *)
        echo "[FAIL] Set WORKSPACE_T3_BROWSER to 0 or 1 in .env." >&2
        exit 1
        ;;
esac

cd "$ROOT_DIR"
exec docker compose "${compose_files[@]}" "$@"
