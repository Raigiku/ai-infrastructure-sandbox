#!/usr/bin/env bash
set -euo pipefail

AGENT_USER="${AGENT_USER:-agent}"
KEY_SOURCE="/run/secrets/authorized_keys"
SSH_DIR="/home/${AGENT_USER}/.ssh"

mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"
chown "${AGENT_USER}:${AGENT_USER}" "$SSH_DIR"

if [[ -f "$KEY_SOURCE" ]]; then
    install -o "${AGENT_USER}" -g "${AGENT_USER}" -m 600 "$KEY_SOURCE" "$SSH_DIR/authorized_keys"
else
    echo "ERROR: SSH authorized_keys file not found at $KEY_SOURCE" >&2
    exit 1
fi

mkdir -p /run/sshd
exec /usr/sbin/sshd -D -e
