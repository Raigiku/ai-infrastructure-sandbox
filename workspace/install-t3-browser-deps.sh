#!/usr/bin/env bash
# Ubuntu 24.04 dependencies used by T3 Code's headless Chromium.
set -euo pipefail

packages=(
    libnss3 libglib2.0-0t64 libatk1.0-0t64 libatk-bridge2.0-0t64 libatspi2.0-0t64
    libdbus-1-3 libx11-6 libxcb1 libxcomposite1 libxdamage1 libxext6 libxfixes3
    libxrandr2 libxkbcommon0 libgbm1 libasound2t64 libexpat1
    fontconfig fonts-liberation
)

packages_installed() {
    local status
    status="$(dpkg-query -W -f='${db:Status-Status}\n' "${packages[@]}" 2>/dev/null)" || return 1
    ! grep -qvx installed <<< "$status"
}

if packages_installed; then
    echo "[INFO] T3 browser packages already installed"
else
    echo "[INFO] Installing T3 browser libraries and fonts..."
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y --no-install-recommends "${packages[@]}"
    if ! packages_installed; then
        echo "[FAIL] T3 browser packages are still missing after apt install" >&2
        exit 1
    fi
fi
