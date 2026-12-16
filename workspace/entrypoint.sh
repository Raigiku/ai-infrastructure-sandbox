#!/usr/bin/env bash
set -euo pipefail

AGENT_USER="${AGENT_USER:-agent}"
KEY_SOURCE="/run/secrets/authorized_keys"
SSH_DIR="/home/${AGENT_USER}/.ssh"
HOST_KEY_DIR="/home/${AGENT_USER}/.ssh-host"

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

# Persistent host keys: sshd's host keys live in the container filesystem and
# would get new identities on every rebuild, making clients reject the
# connection ("REMOTE HOST IDENTIFICATION HAS CHANGED"). Keep them in the home
# volume so the host identity survives container recreation. The files are
# root-owned and unreadable by the agent user.
if ls "$HOST_KEY_DIR"/ssh_host_*_key >/dev/null 2>&1; then
    cp "$HOST_KEY_DIR"/ssh_host_*_key /etc/ssh/
    cp "$HOST_KEY_DIR"/ssh_host_*_key.pub /etc/ssh/ 2>/dev/null || true
else
    ssh-keygen -A >/dev/null
    mkdir -p "$HOST_KEY_DIR"
    cp /etc/ssh/ssh_host_*_key "$HOST_KEY_DIR"/
    cp /etc/ssh/ssh_host_*_key.pub "$HOST_KEY_DIR"/ 2>/dev/null || true
fi
chmod 600 /etc/ssh/ssh_host_*_key

exec /usr/sbin/sshd -D -e
