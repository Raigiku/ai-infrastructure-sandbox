#!/usr/bin/env bash
set -euo pipefail

KEY_SOURCE="/run/secrets/authorized_keys"
SSH_DIR="/home/agent/.ssh"

mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"
chown agent:agent "$SSH_DIR"

if [[ -f "$KEY_SOURCE" ]]; then
    install -o agent -g agent -m 600 "$KEY_SOURCE" "$SSH_DIR/authorized_keys"
else
    echo "ERROR: SSH authorized_keys file not found at $KEY_SOURCE" >&2
    exit 1
fi

mkdir -p /run/sshd
exec /usr/sbin/sshd -D -e
