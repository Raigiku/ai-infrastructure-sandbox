#!/usr/bin/env bash
# Install the GitLab CLI in the workspace from GitLab's official binary release.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

if [[ $# -gt 1 || ( $# -eq 1 && "$1" != --update ) ]]; then
    fail "Usage: $0 [--update]"
fi

command -v docker >/dev/null 2>&1 || fail "Docker CLI is unavailable. Run this script from the Docker host."
require_container_running
ensure_path 'export PATH="$HOME/.local/bin:$PATH"'

if [[ "${1:-}" != --update ]] && have_agent glab; then
    info "GitLab CLI already installed"
else
    info "Installing GitLab CLI from GitLab's official release..."
    run_agent <<'EOF'
set -euo pipefail
machine="$(uname -m)"
case "$machine" in
    x86_64|amd64) arch=amd64 ;;
    aarch64|arm64) arch=arm64 ;;
    i[3-6]86) arch=386 ;;
    armv6l|armv7l) arch=armv6 ;;
    ppc64le|s390x) arch="$machine" ;;
    *) echo "[FAIL] GitLab CLI has no binary for this architecture: $machine" >&2; exit 1 ;;
esac

bin_dir="$HOME/.local/bin"
mkdir -p "$bin_dir"
stage="$(mktemp -d "$bin_dir/.glab-install.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
cd "$stage"

curl -fsSL --proto '=https' --proto-redir '=https' \
    'https://gitlab.com/api/v4/projects/gitlab-org%2Fcli/releases/permalink/latest/downloads/checksums.txt' \
    -o checksums.txt
entry="$(awk -v arch="$arch" '
    $2 ~ ("^glab_[0-9]+[.][0-9]+[.][0-9]+_linux_" arch "[.]tar[.]gz$") {
        print $1, $2
        exit
    }
' checksums.txt)"
read -r checksum archive <<< "$entry"
if [[ ! "$checksum" =~ ^[[:xdigit:]]{64}$ ]]; then
    echo "[FAIL] No valid checksum for the latest GitLab CLI Linux $arch archive" >&2
    exit 1
fi

version="${archive#glab_}"
version="${version%%_linux_*}"
curl -fsSL --proto '=https' --proto-redir '=https' \
    "https://gitlab.com/gitlab-org/cli/-/releases/v$version/downloads/$archive" -o "$archive"
printf '%s  %s\n' "$checksum" "$archive" | sha256sum --check

# Extract and verify one file before replacing a working installation.
tar -xOzf "$archive" bin/glab > glab
chmod 755 glab
GLAB_CHECK_UPDATE=false ./glab --version
mv -fT -- glab "$bin_dir/glab"
EOF
fi

verify_agent_tool glab
ok "GitLab CLI ready. Run 'glab auth login' inside the workspace to authenticate."
