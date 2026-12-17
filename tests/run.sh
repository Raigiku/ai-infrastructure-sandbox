#!/usr/bin/env bash
# Test suite for the ai-infrastructure scripts.
#
# Self-contained: no Docker, no network. The docker CLI is stubbed and its
# 'exec' runs locally against a fake agent home, so the suite exercises the
# real scripts (install, add-ons, update, entrypoint logic) hermetically.
#
# Usage: bash tests/run.sh
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ai-infra-tests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

PASS_COUNT=0
FAIL_COUNT=0

pass()   { PASS_COUNT=$((PASS_COUNT+1)); echo "  PASS  $1"; }
failed() { FAIL_COUNT=$((FAIL_COUNT+1)); echo "  FAIL  $1"; }
section(){ echo; echo "== $1 =="; }

expect_in() {  # NAME NEEDLE HAYSTACK
    grep -qF -- "$2" <<<"$3" && pass "$1" || failed "$1"
}
expect_file() { # NAME PATH
    [[ -f "$2" ]] && pass "$1" || failed "$1"
}

copy_repo() { # TAG -> $REPO
    REPO="$WORK/repo-$1"
    rm -rf "$REPO"
    mkdir -p "$REPO"
    (cd "$ROOT_DIR" && tar -cf - --exclude=.git .) | tar -xf - -C "$REPO"
    rm -f "$REPO/.env"
}

make_home() { # TAG -> $AGENT_HOME
    AGENT_HOME="$WORK/home-$1"
    rm -rf "$AGENT_HOME"
    mkdir -p "$AGENT_HOME/.npm-global/bin" "$AGENT_HOME/.local/bin" "$AGENT_HOME/.opencode/bin"
    cp /etc/skel/.bashrc /etc/skel/.profile "$AGENT_HOME/" 2>/dev/null || true
    printf 'export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$HOME/.opencode/bin:$PATH"\n' >> "$AGENT_HOME/.profile"
}

make_shims() { # creates standard shims in $SHIMS; npm creates what it installs
    SHIMS="$WORK/shims-$$"
    rm -rf "$SHIMS"; mkdir -p "$SHIMS"
    cat > "$SHIMS/npm" <<'SHIM'
#!/bin/sh
echo "[shim npm] $*"
case "$*" in
  list*playwright-core@1.65*)
    test -f "$HOME/.npm-global/lib/node_modules/playwright-core/package.json"
    exit $? ;;
  *claude-code-router*)
    mkdir -p "$HOME/.npm-global/bin"
    printf '#!/bin/sh\necho fake-ccr\n' > "$HOME/.npm-global/bin/ccr"
    chmod +x "$HOME/.npm-global/bin/ccr" ;;
  *@openai/codex*)
    mkdir -p "$HOME/.npm-global/bin"
    printf '#!/bin/sh\necho fake-codex\n' > "$HOME/.npm-global/bin/codex"
    chmod +x "$HOME/.npm-global/bin/codex" ;;
  *cloakbrowser@latest*)
    mkdir -p "$HOME/.npm-global/bin"
    printf '#!/bin/sh\necho "[shim cloakbrowser] $*"\nexit "${STUB_CLOAKBROWSER_FAIL:-0}"\n' > "$HOME/.npm-global/bin/cloakbrowser"
    chmod +x "$HOME/.npm-global/bin/cloakbrowser"
    case " $* " in
      *" playwright-core@1.65 "*)
        mkdir -p "$HOME/.npm-global/lib/node_modules/playwright-core"
        printf '{"name":"playwright-core","version":"1.65.0"}\n' > "$HOME/.npm-global/lib/node_modules/playwright-core/package.json" ;;
    esac ;;
  *playwright@latest*)
    mkdir -p "$HOME/.npm-global/bin"
    printf '#!/bin/sh\necho "[shim playwright] $*"\n' > "$HOME/.npm-global/bin/playwright"
    chmod +x "$HOME/.npm-global/bin/playwright" ;;
  *camoucat@latest*)
    mkdir -p "$HOME/.local/share/camoucat/node_modules/.bin"
    printf '#!/bin/sh\necho "[shim camoucat] $*"\n' > "$HOME/.local/share/camoucat/node_modules/.bin/camoucat"
    chmod +x "$HOME/.local/share/camoucat/node_modules/.bin/camoucat" ;;
  *patchright@latest*)
    mkdir -p "$HOME/.npm-global/bin"
    printf '#!/bin/sh\necho "[shim patchright] $*"\n' > "$HOME/.npm-global/bin/patchright"
    chmod +x "$HOME/.npm-global/bin/patchright" ;;
  *pnpm*)
    mkdir -p "$HOME/.npm-global/bin"
    printf '#!/bin/sh\necho fake-pnpm\n' > "$HOME/.npm-global/bin/pnpm"
    chmod +x "$HOME/.npm-global/bin/pnpm" ;;
esac
exit 0
SHIM
    chmod +x "$SHIMS/npm"
    printf '#!/bin/sh\necho fake-node\n' > "$SHIMS/node"; chmod +x "$SHIMS/node"
    printf '#!/bin/sh\necho "[shim curl] $*" >&2\n' > "$SHIMS/curl"; chmod +x "$SHIMS/curl"
    cat > "$SHIMS/apt-get" <<'SHIM'
#!/bin/sh
echo "[shim apt-get] $*"
# emulate apt: installing a package makes its command available on the
# fake PATH (STUB_SHIMS is exported by the stub docker)
case "$*" in
  *nodejs*)
    printf '#!/bin/sh\necho fake-node\n' > "${STUB_SHIMS:?}/node"
    chmod +x "${STUB_SHIMS:?}/node" ;;
  *tmux*)
    printf '#!/bin/sh\necho fake-tmux\n' > "${STUB_SHIMS:?}/tmux"
    chmod +x "${STUB_SHIMS:?}/tmux" ;;
esac
exit 0
SHIM
    chmod +x "$SHIMS/apt-get"
    printf '#!/bin/sh\necho "[shim rm] $*"\n' > "$SHIMS/rm"; chmod +x "$SHIMS/rm"
    printf '#!/bin/sh\necho "[shim zstd] $*"; cat\n' > "$SHIMS/zstd"; chmod +x "$SHIMS/zstd"
    # tar "extracts" by creating the ollama binary on the fake PATH. The stub
    # docker exports STUB_SHIMS so the shim knows where to write.
    cat > "$SHIMS/tar" <<SHIM
#!/bin/sh
echo "[shim tar] \$*"
case "\$*" in
  *-C*/usr*)
    printf '#!/bin/sh\necho fake-ollama\n' > "\${STUB_SHIMS:?}/ollama"
    chmod +x "\${STUB_SHIMS:?}/ollama" ;;
esac
SHIM
    chmod +x "$SHIMS/tar"
}

# One stub docker, behavior controlled via environment:
#   STUB_PS=container|port   STUB_PORT=NNNN   STUB_VOLUME=name
#   STUB_NO_COMPOSE=1       STUB_INSPECT=false
make_stub_docker() { # TAG AGENT_HOME SHIMS
    local D="$WORK/bin-$1"
    mkdir -p "$D"
    cat > "$D/docker" <<STUB
#!/usr/bin/env bash
args=("\$@")
case "\${args[0]}" in
  info) exit 0 ;;
  inspect)
    echo "\${STUB_INSPECT:-true}"; exit 0 ;;
  compose)
    [[ -n "\${STUB_NO_COMPOSE:-}" ]] && exit 1
    echo "[stub compose] \${args[@]:1}"
    exit 0 ;;
  ps)
    if [[ "\${STUB_PS:-}" == "container" && "\${args[1]:-}" == "-a" ]]; then
      echo "ai-workspace"; exit 0
    fi
    if [[ "\${STUB_PS:-}" == "port" && "\${args[1]:-}" != "-a" ]]; then
      echo "something 127.0.0.1:\${STUB_PORT:-2222}->22/tcp"; exit 0
    fi
    exit 0 ;;
  volume)
    [[ "\${args[2]:-}" == "\${STUB_VOLUME:-__none__}" ]] && exit 0
    exit 1 ;;
esac
# docker exec ...: run locally against the fake agent home
i=0
while [[ \$i -lt \${#args[@]} ]]; do
  [[ "\${args[\$i]}" == "exec" ]] && break
  i=\$((i+1))
done
[[ \$i -ge \${#args[@]} ]] && exit 0
rest=("\${args[@]:\$((i+1))}")
cmd=()
j=0
while [[ \$j -lt \${#rest[@]} ]]; do
  case "\${rest[\$j]}" in
    -i|-t|-it) j=\$((j+1)); continue ;;
    -u|-e) j=\$((j+2)); continue ;;
    ai-workspace) j=\$((j+1)); continue ;;
    *) cmd+=("\${rest[\$j]}"); j=\$((j+1)); continue ;;
  esac
done
exec env HOME="$2" USER=agent STUB_SHIMS="$3" \\
  PATH="$3:\$HOME/.local/bin:\$HOME/.npm-global/bin:\$HOME/.opencode/bin:/usr/bin:/bin" "\${cmd[@]}"
STUB
    chmod +x "$D/docker"
    STUB_BIN_DIR="$D"
}

with_stub() { # runs a command with the stub docker first in PATH
    PATH="$STUB_BIN_DIR:$PATH" bash -c "$1"
}

write_env() { # REPO [PORT]
    cat > "$1/.env" <<ENV
AI_WORKSPACE_DIR=$WORK/workspace
SSH_KEY_PATH=$WORK/home-test/.ssh/ai_workspace
WORKSPACE_SSH_PORT=${2:-22345}
WORKSPACE_CONTAINER_NAME=ai-workspace
WORKSPACE_VOLUME_NAME=ai_workspace_home
AGENT_USER=agent
NODE_MAJOR_VERSION=22
ENV
}

########################################################################
section "syntax"
########################################################################
SYNTAX_OK=true
for f in "$ROOT_DIR"/scripts/install.sh "$ROOT_DIR"/scripts/compose.sh "$ROOT_DIR"/scripts/update.sh \
         "$ROOT_DIR"/scripts/preview.sh "$ROOT_DIR"/scripts/add/*.sh \
         "$ROOT_DIR"/workspace/*.sh; do
    if bash -n "$f"; then echo "  OK    ${f#$ROOT_DIR/}"; else failed "syntax ${f#$ROOT_DIR/}"; SYNTAX_OK=false; fi
done
[[ "$SYNTAX_OK" == true ]] && pass "all scripts parse"

# PATH regression: the npm global bin directory must include /bin (the exact
# bug found in live use was a PATH line pointing at the prefix without /bin).
grep -q 'export PATH=.*\.npm-global/bin' "$ROOT_DIR/scripts/add/basics.sh" \
    && pass "basics.sh PATH uses ~/.npm-global/bin" \
    || failed "basics.sh PATH missing /bin"
grep -q 'export PATH=.*\.npm-global/bin' "$ROOT_DIR/scripts/add/codex.sh" \
    && pass "codex.sh PATH uses ~/.npm-global/bin" \
    || failed "codex.sh PATH missing /bin"
if grep -q 'export PATH=.*\.npm-global:' "$ROOT_DIR"/scripts/add/*.sh; then
    failed "a script still references .npm-global without /bin"
else
    pass "no script references .npm-global without /bin"
fi

########################################################################
section "install.sh"
########################################################################
copy_repo install
make_home install
make_shims
make_stub_docker install "$AGENT_HOME" "$SHIMS"
export HOME="$WORK/home-install-user"
mkdir -p "$HOME"

echo "-- fresh install --"
OUT="$(with_stub "bash '$REPO/scripts/install.sh'" 2>&1)" && RC=0 || RC=$?
expect_in "fresh install completes" "Installation complete" "$OUT"
expect_in "compose invoked" "[stub compose] -f" "$OUT"
expect_in "compose builds and starts" "up -d --build" "$OUT"
if grep -q 'compose.t3-browser.yaml' <<<"$OUT"; then
    failed "default install used the T3 browser profile"
else
    pass "default install uses Docker's standard profile"
fi
if grep -q -- "--env-file" <<<"$OUT"; then failed "--env-file passed to compose"; else pass "no --env-file flag"; fi
expect_file ".env generated" "$REPO/.env"
grep -q "^SSH_KEY_PATH=$WORK/home-install-user/.ssh/ai_workspace$" "$REPO/.env" \
    && pass ".env has resolved SSH_KEY_PATH" || failed ".env SSH_KEY_PATH"
grep -q "^WORKSPACE_SSH_PORT=2222$" "$REPO/.env" \
    && pass ".env has default port" || failed ".env port"

echo "-- .env preserved on re-run --"
OUT="$(with_stub "bash '$REPO/scripts/install.sh'" 2>&1)" || true
expect_in ".env preserved" "Existing .env preserved" "$OUT"

echo "-- existing container refused --"
OUT="$(with_stub "STUB_PS=container bash '$REPO/scripts/install.sh'" 2>&1)" || true
expect_in "container refusal" "Container ai-workspace already exists" "$OUT"

echo "-- existing volume refused --"
OUT="$(with_stub "STUB_VOLUME=ai_workspace_home bash '$REPO/scripts/install.sh'" 2>&1)" || true
expect_in "volume refusal" "Docker volume ai_workspace_home already exists" "$OUT"

echo "-- docker port collision refused --"
OUT="$(with_stub "STUB_PS=port STUB_PORT=2222 bash '$REPO/scripts/install.sh'" 2>&1)" || true
expect_in "docker port collision" "Port 2222 is already used by a running container" "$OUT"

echo "-- non-docker port collision refused (bash /dev/tcp pre-flight) --"
if command -v python3 >/dev/null 2>&1; then
    python3 -m http.server 22999 --bind 127.0.0.1 >/dev/null 2>&1 &
    LISTENER=$!
    sleep 1
    write_env "$REPO" 22999
    OUT="$(with_stub "bash '$REPO/scripts/install.sh'" 2>&1)" || true
    kill "$LISTENER" 2>/dev/null
    expect_in "non-docker listener caught" "Something is already listening on port 22999" "$OUT"
else
    echo "  SKIP  python3 unavailable"
fi

echo "-- compose v2 missing -> clear failure --"
OUT="$(with_stub "STUB_NO_COMPOSE=1 bash '$REPO/scripts/install.sh'" 2>&1)" || true
expect_in "compose-missing guard" "docker compose (v2) is not available" "$OUT"
expect_in "mentions v1 cannot run this" "v1 docker-compose cannot run this configuration" "$OUT"

########################################################################
section "persisted T3 browser setup"
########################################################################
copy_repo t3-browser-setup
OUT="$(with_stub "WORKSPACE_T3_BROWSER=1 bash '$REPO/scripts/install.sh'" 2>&1)" || true
expect_in "fresh T3 browser setup uses the Compose override" "compose.t3-browser.yaml up -d --build" "$OUT"
grep -qx 'WORKSPACE_T3_BROWSER=1' "$REPO/.env" \
    && pass "fresh install saves the T3 browser setting" \
    || failed "fresh install did not save the T3 browser setting"

OUT="$(with_stub "bash '$REPO/scripts/compose.sh' up -d --build" 2>&1)" || true
expect_in "rebuild uses the saved T3 browser setting" "compose.t3-browser.yaml up -d --build" "$OUT"

printf '\nWORKSPACE_T3_BROWSER=invalid\n' >> "$REPO/.env"
if OUT="$(with_stub "bash '$REPO/scripts/compose.sh' config --quiet" 2>&1)"; then
    failed "invalid T3 browser setting is rejected"
else
    expect_in "invalid T3 browser setting is rejected" "Set WORKSPACE_T3_BROWSER to 0 or 1" "$OUT"
fi

########################################################################
section "_lib.sh helpers"
########################################################################
make_home lib
make_shims
make_stub_docker lib "$AGENT_HOME" "$SHIMS"

OUT="$(with_stub "ROOT_DIR='$WORK' bash -c 'set -euo pipefail
source $ROOT_DIR/scripts/add/_lib.sh
echo \"CONTAINER=\$CONTAINER_NAME USER=\$AGENT_USER HOME=\$AGENT_HOME\"'" 2>&1)"
expect_in "_lib defaults" "CONTAINER=ai-workspace USER=agent HOME=/home/agent" "$OUT"

OUT="$(with_stub "STUB_INSPECT=false ROOT_DIR='$WORK' bash -c 'set -euo pipefail
source $ROOT_DIR/scripts/add/_lib.sh
require_container_running'" 2>&1)" || true
expect_in "require_container_running fails cleanly" "is not running" "$OUT"

########################################################################
section "add/basics.sh"
########################################################################
copy_repo basics
make_home basics
make_shims
make_stub_docker basics "$AGENT_HOME" "$SHIMS"
# start from a bare machine: no node, no tmux, no pnpm
rm -f "$SHIMS/node" "$SHIMS/tmux"

OUT="$(with_stub "bash '$REPO/scripts/add/basics.sh'" 2>&1)" && RC=0 || RC=$?
expect_in "dev basics pack installed" "install -y tmux build-essential ripgrep jq less python3 python3-pip python3-venv neovim" "$OUT"
expect_in "pnpm installed via npm" "[shim npm] install -g pnpm@latest" "$OUT"
expect_in "basics verify completes" "Basics ready" "$OUT"
# The node install path cannot be exercised hermetically: test machines often
# have a real node on /usr/bin that the stub's login shell would find. Cover
# it at the source level instead (its shape equals the pack path, which is
# tested behaviorally above).
grep -q 'https://deb.nodesource.com/setup_${NODE_MAJOR_VERSION}.x' "$ROOT_DIR/scripts/add/basics.sh" \
    && pass "node via nodesource (source)" || failed "node nodesource missing"
grep -q 'apt-get install -y nodejs' "$ROOT_DIR/scripts/add/basics.sh" \
    && pass "node installed via apt (source)" || failed "node apt missing"

OUT="$(with_stub "bash '$REPO/scripts/add/basics.sh'" 2>&1)" || true
expect_in "node skip on re-run" "Node.js already installed" "$OUT"
expect_in "pack skip on re-run" "Development basics already installed" "$OUT"
expect_in "pnpm skip on re-run" "pnpm already installed" "$OUT"

########################################################################
section "add/codex.sh"
########################################################################
copy_repo codex
make_home codex
make_shims
make_stub_docker codex "$AGENT_HOME" "$SHIMS"

OUT="$(with_stub "bash '$REPO/scripts/add/codex.sh'" 2>&1)" && RC=0 || RC=$?
expect_in "codex installs via npm" "[shim npm] install -g @openai/codex" "$OUT"
expect_in "codex verified" "Codex CLI ready" "$OUT"
grep -qF 'export PATH="$HOME/.npm-global/bin:$PATH"' "$AGENT_HOME/.profile" \
    && pass "codex PATH line has /bin" || failed "codex PATH line has /bin"

OUT="$(with_stub "bash '$REPO/scripts/add/codex.sh'" 2>&1)" || true
expect_in "codex re-run skips install" "Codex CLI already installed" "$OUT"

# The node prerequisite is enforced by scripts that need it (the harness
# cannot remove the real node from PATH, so this is a source-level check).
grep -q "Run scripts/add/basics.sh first" "$ROOT_DIR/scripts/add/codex.sh" \
    && pass "codex enforces node prerequisite" || failed "codex node prereq"
grep -q "Run scripts/add/basics.sh first" "$ROOT_DIR/scripts/add/ccr.sh" \
    && pass "ccr enforces node prerequisite" || failed "ccr node prereq"

########################################################################
section "add/glab.sh"
########################################################################
copy_repo glab
make_home glab
make_shims
make_stub_docker glab "$AGENT_HOME" "$SHIMS"
rm -f "$SHIMS/tar" "$SHIMS/rm"

mkdir -p "$WORK/glab-release/bin"
printf '#!/bin/sh\necho "glab 1.2.3"\n' > "$WORK/glab-release/bin/glab"
tar -czf "$SHIMS/glab.tar.gz" -C "$WORK/glab-release" bin/glab
# The add-on runs on Ubuntu. Provide its checksum command on macOS test hosts.
if ! command -v sha256sum >/dev/null 2>&1; then
    printf '#!/bin/sh\nexec shasum -a 256 "$@"\n' > "$SHIMS/sha256sum"
    chmod +x "$SHIMS/sha256sum"
fi
SUM="$(PATH="$SHIMS:$PATH" sha256sum "$SHIMS/glab.tar.gz")"
printf '%s  glab_1.2.3_linux_arm64.tar.gz\n%s  glab_1.2.3_linux_amd64.tar.gz\n' \
    "${SUM%% *}" "${SUM%% *}" > "$SHIMS/checksums.txt"

cat > "$SHIMS/uname" <<'SHIM'
#!/bin/sh
echo "${STUB_GLAB_ARCH:-aarch64}"
SHIM
cat > "$SHIMS/curl" <<'SHIM'
#!/bin/sh
set -eu
while [ "$#" -gt 0 ]; do
    case "$1" in
        https://*) url="$1" ;;
        -o) shift; output="$1" ;;
    esac
    shift
done
echo "[shim curl] $url"
case "$url" in
    */permalink/latest/downloads/checksums.txt)
        cp "$STUB_SHIMS/checksums.txt" "$output"
        ;;
    */v1.2.3/downloads/glab_1.2.3_linux_*.tar.gz)
        if [ "${STUB_GLAB_CORRUPT:-0}" = 1 ]; then
            echo corrupt > "$output"
        else
            cp "$STUB_SHIMS/glab.tar.gz" "$output"
        fi
        ;;
    *) exit 1 ;;
esac
SHIM
chmod +x "$SHIMS/uname" "$SHIMS/curl"

OUT="$(with_stub "bash '$REPO/scripts/add/glab.sh'" 2>&1)" || true
expect_in "glab downloads the official ARM64 archive" "/v1.2.3/downloads/glab_1.2.3_linux_arm64.tar.gz" "$OUT"
expect_in "glab validates the published SHA-256 checksum" "glab_1.2.3_linux_arm64.tar.gz: OK" "$OUT"
expect_in "glab verifies the binary before reporting success" "GitLab CLI ready" "$OUT"
expect_file "glab lives in the persistent agent bin directory" "$AGENT_HOME/.local/bin/glab"

OUT="$(with_stub "bash '$REPO/scripts/add/glab.sh'" 2>&1)" || true
expect_in "glab re-run skips the installed binary" "GitLab CLI already installed" "$OUT"
OUT="$(with_stub "STUB_GLAB_ARCH=x86_64 bash '$REPO/scripts/update.sh' glab" 2>&1)" || true
expect_in "glab update selects the x86-64 archive" "/v1.2.3/downloads/glab_1.2.3_linux_amd64.tar.gz" "$OUT"

if OUT="$(with_stub "STUB_GLAB_CORRUPT=1 bash '$REPO/scripts/update.sh' glab" 2>&1)"; then
    failed "glab rejects an archive with a bad checksum"
else
    expect_in "glab rejects an archive with a bad checksum" "FAILED" "$OUT"
fi
OUT="$("$AGENT_HOME/.local/bin/glab" --version 2>&1)" || true
expect_in "glab preserves the existing binary after a failed update" "glab 1.2.3" "$OUT"
OUT="$(with_stub "bash '$REPO/scripts/add/list.sh'" 2>&1)" || true
expect_in "list shows the GitLab CLI" "glab:       installed" "$OUT"

########################################################################
section "add/ccr.sh settings wiring"
########################################################################
copy_repo ccr
make_home ccr
make_shims
make_stub_docker ccr "$AGENT_HOME" "$SHIMS"
SETTINGS="$AGENT_HOME/.claude/settings.json"

OUT="$(with_stub "bash '$REPO/scripts/add/ccr.sh'" 2>&1)" || true
expect_in "ccr installs via npm" "@musistudio/claude-code-router" "$OUT"
expect_in "gateway URL is localhost:3456" '"ANTHROPIC_BASE_URL": "http://localhost:3456"' "$(cat "$SETTINGS" 2>/dev/null)"
expect_in "placeholder token written" "REPLACE_WITH_CCR_CLIENT_API_KEY" "$(cat "$SETTINGS" 2>/dev/null)"

OUT="$(with_stub "bash '$REPO/scripts/add/ccr.sh' REALKEY" 2>&1)" || true
expect_in "re-run preserves settings" "already wired" "$OUT"

printf '{ "other": true }\n' > "$SETTINGS"
OUT="$(with_stub "bash '$REPO/scripts/add/ccr.sh' REALKEY" 2>&1)" || true
expect_in "foreign settings not clobbered" "refusing to overwrite" "$OUT"

########################################################################
section "add/ollama.sh"
########################################################################
copy_repo ollama
make_home ollama
make_shims
make_stub_docker ollama "$AGENT_HOME" "$SHIMS"
ARCH_EXPECTED=arm64
[[ "$(uname -m)" == x86_64* ]] && ARCH_EXPECTED=amd64

OUT="$(with_stub "bash '$REPO/scripts/add/ollama.sh'" 2>&1)" || true
expect_in "ollama arch-correct URL" "ollama-linux-${ARCH_EXPECTED}.tar.zst" "$OUT"
expect_in "ollama extracts to /usr" "[shim tar] -x -C /usr" "$OUT"
expect_in "ollama verified" "Ollama installed" "$OUT"

OUT="$(with_stub "bash '$REPO/scripts/add/ollama.sh'" 2>&1)" || true
expect_in "ollama re-run skips" "Ollama already installed" "$OUT"

########################################################################
section "add/t3-browser.sh"
########################################################################
copy_repo t3-browser
make_home t3-browser
make_shims
make_stub_docker t3-browser "$AGENT_HOME" "$SHIMS"
cat > "$SHIMS/dpkg-query" <<'SHIM'
#!/bin/sh
echo installed
# apt leaves already-installed packages in place even when others are missing.
test -f "$STUB_SHIMS/t3-browser-packages"
SHIM
cat > "$SHIMS/apt-get" <<'SHIM'
#!/bin/sh
echo "[shim apt-get] $*"
if [ "$1" = install ]; then
    test "${STUB_T3_APT_FAIL:-0}" = 0 || exit 1
    touch "$STUB_SHIMS/t3-browser-packages"
fi
SHIM
cat > "$SHIMS/fc-match" <<'SHIM'
#!/bin/sh
test "${STUB_T3_FONT_FAIL:-0}" = 0 || exit 1
printf '%s' "$STUB_SHIMS/t3-browser-packages"
SHIM
chmod +x "$SHIMS/dpkg-query" "$SHIMS/apt-get" "$SHIMS/fc-match"

if OUT="$(with_stub "STUB_T3_APT_FAIL=1 bash '$REPO/scripts/add/t3-browser.sh'" 2>&1)"; then
    failed "T3 apt failure is propagated"
else
    pass "T3 apt failure is propagated"
fi

OUT="$(with_stub "bash '$REPO/scripts/add/t3-browser.sh'" 2>&1)" || true
expect_in "T3 installs Ubuntu 24.04 browser libraries" "libasound2t64" "$OUT"
expect_in "T3 installs system fonts" "fontconfig fonts-liberation" "$OUT"
expect_in "T3 verifies the agent can find a font" "T3 browser dependencies ready" "$OUT"

OUT="$(with_stub "STUB_T3_FONT_FAIL=1 bash '$REPO/scripts/add/t3-browser.sh'" 2>&1)" || true
expect_in "T3 skips apt on re-run" "T3 browser packages already installed" "$OUT"
expect_in "T3 reports font verification failure" "could not find a readable system font" "$OUT"

########################################################################
section "add/cloakbrowser.sh"
########################################################################
copy_repo cloakbrowser
make_home cloakbrowser
make_shims
make_stub_docker cloakbrowser "$AGENT_HOME" "$SHIMS"
cat > "$SHIMS/dpkg-query" <<'SHIM'
#!/bin/sh
echo installed
test -f "$STUB_SHIMS/cloakbrowser-libs"
SHIM
cat > "$SHIMS/apt-get" <<'SHIM'
#!/bin/sh
echo "[shim apt-get] $*"
if [ "$1" = install ]; then
    touch "$STUB_SHIMS/cloakbrowser-libs"
fi
SHIM
chmod +x "$SHIMS/dpkg-query" "$SHIMS/apt-get"

OUT="$(with_stub "bash '$REPO/scripts/add/cloakbrowser.sh'" 2>&1)" || true
expect_in "CloakBrowser installs full Chromium libraries" "libcairo2 libcups2t64" "$OUT"
expect_in "CloakBrowser installs its compatible Playwright Core" "[shim npm] install -g cloakbrowser@latest playwright-core@1.65" "$OUT"
expect_in "CloakBrowser downloads Chromium with the vendor CLI" "[shim cloakbrowser] install" "$OUT"
expect_in "CloakBrowser setup completes" "CloakBrowser, Playwright Core, and Chromium are installed" "$OUT"

rm -f "$AGENT_HOME/.npm-global/lib/node_modules/playwright-core/package.json"
OUT="$(with_stub "bash '$REPO/scripts/add/cloakbrowser.sh'" 2>&1)" || true
expect_in "an existing CloakBrowser CLI gains missing Playwright Core on re-run" "Installing CloakBrowser with Playwright Core" "$OUT"

if OUT="$(with_stub "STUB_CLOAKBROWSER_FAIL=1 bash '$REPO/scripts/add/cloakbrowser.sh'" 2>&1)"; then
    failed "CloakBrowser download failure is propagated"
else
    pass "CloakBrowser download failure is propagated"
fi
expect_in "CloakBrowser skips apt on re-run" "Chromium libraries and fonts already installed" "$OUT"
expect_in "CloakBrowser skips existing modules on re-run" "CloakBrowser CLI and Playwright Core already installed" "$OUT"

OUT="$(with_stub "bash '$REPO/scripts/update.sh' cloakbrowser" 2>&1)" || true
expect_in "CloakBrowser updates alongside Playwright Core" "CloakBrowser and Playwright Core updated" "$OUT"
OUT="$(with_stub "bash '$REPO/scripts/add/list.sh'" 2>&1)" || true
expect_in "list shows the CloakBrowser CLI" "cloakbrowser CLI: installed" "$OUT"

########################################################################
section "add/playwright.sh"
########################################################################
make_home playwright
make_stub_docker playwright "$AGENT_HOME" "$SHIMS"

OUT="$(with_stub "bash '$REPO/scripts/add/playwright.sh'" 2>&1)" || true
expect_in "standalone Playwright uses its official npm package" "[shim npm] install -g playwright@latest" "$OUT"
expect_in "standalone Playwright downloads its own Chromium" "[shim playwright] install chromium" "$OUT"
expect_in "standalone Playwright setup completes" "Playwright and Chromium are installed" "$OUT"
[[ ! -e "$AGENT_HOME/.npm-global/bin/cloakbrowser" ]] \
    && pass "standalone Playwright works without CloakBrowser" \
    || failed "standalone Playwright installed CloakBrowser"

OUT="$(with_stub "bash '$REPO/scripts/add/playwright.sh'" 2>&1)" || true
expect_in "standalone Playwright skips existing CLI on re-run" "Playwright already installed" "$OUT"
OUT="$(with_stub "bash '$REPO/scripts/update.sh' playwright" 2>&1)" || true
expect_in "Playwright update downloads the matching Chromium" "[shim playwright] install chromium" "$OUT"
OUT="$(with_stub "bash '$REPO/scripts/add/list.sh'" 2>&1)" || true
expect_in "list shows standalone Playwright" "playwright: installed" "$OUT"

########################################################################
section "add/camoucat.sh and add/patchright.sh"
########################################################################
make_home browser-addons
make_stub_docker browser-addons "$AGENT_HOME" "$SHIMS"
rm -f "$SHIMS/cloakbrowser-libs"

OUT="$(with_stub "bash '$REPO/scripts/add/camoucat.sh'" 2>&1)" || true
expect_in "Camoucat installs Firefox system libraries" "libgtk-3-0t64" "$OUT"
expect_in "Camoucat uses a private npm prefix" "[shim npm] install camoucat@latest --prefix $AGENT_HOME/.local/share/camoucat" "$OUT"
expect_in "Camoucat downloads its Firefox build" "[shim camoucat] fetch" "$OUT"
expect_in "Camoucat setup completes after CLI verification" "Camoucat and its Firefox build are installed" "$OUT"
OUT="$(with_stub "bash '$REPO/scripts/add/camoucat.sh'" 2>&1)" || true
expect_in "Camoucat skips existing CLI on re-run" "Camoucat already installed" "$OUT"
OUT="$(with_stub "bash '$REPO/scripts/update.sh' camoucat" 2>&1)" || true
expect_in "Camoucat update fetches the matching Firefox build" "Camoucat and its Firefox build updated" "$OUT"

rm -f "$SHIMS/cloakbrowser-libs"
OUT="$(with_stub "bash '$REPO/scripts/add/patchright.sh'" 2>&1)" || true
expect_in "Patchright installs Chromium system libraries" "libcairo2 libcups2t64" "$OUT"
expect_in "Patchright uses the official npm package" "[shim npm] install -g patchright@latest" "$OUT"
expect_in "Patchright downloads Chromium" "[shim patchright] install chromium" "$OUT"
expect_in "Patchright setup completes after CLI verification" "Patchright and Chromium are installed" "$OUT"
OUT="$(with_stub "bash '$REPO/scripts/add/patchright.sh'" 2>&1)" || true
expect_in "Patchright skips existing CLI on re-run" "Patchright already installed" "$OUT"
OUT="$(with_stub "bash '$REPO/scripts/update.sh' patchright" 2>&1)" || true
expect_in "Patchright update fetches the matching Chromium build" "Patchright and Chromium updated" "$OUT"

OUT="$(with_stub "bash '$REPO/scripts/add/list.sh'" 2>&1)" || true
expect_in "list shows Camoucat" "camoucat:   installed" "$OUT"
expect_in "list shows Patchright" "patchright: installed" "$OUT"

########################################################################
section "add/claude.sh + opencode.sh skip paths"
########################################################################
copy_repo agents
make_home agents
printf '#!/bin/sh\necho fake-claude\n' > "$AGENT_HOME/.local/bin/claude"; chmod +x "$AGENT_HOME/.local/bin/claude"
printf '#!/bin/sh\necho fake-opencode\n' > "$AGENT_HOME/.opencode/bin/opencode"; chmod +x "$AGENT_HOME/.opencode/bin/opencode"
make_shims
make_stub_docker agents "$AGENT_HOME" "$SHIMS"

OUT="$(with_stub "bash '$REPO/scripts/add/claude.sh'" 2>&1)" || true
expect_in "claude skip path verifies" "Claude Code ready" "$OUT"
OUT="$(with_stub "bash '$REPO/scripts/add/opencode.sh'" 2>&1)" || true
expect_in "opencode skip path verifies" "OpenCode ready" "$OUT"

########################################################################
section "verify_agent_tool catches the historical PATH bug"
########################################################################
# Reproduce the exact state that produced a silent 'command not found' in
# live use: tool installed under ~/.npm-global/bin, PATH line pointing at
# the prefix WITHOUT /bin. Verification must fail loudly. This needs a
# dedicated stub whose exec PATH does NOT include the agent bin dirs, so
# the login shell's (buggy) PATH is the only one in play.
make_home bug
mkdir -p "$AGENT_HOME/.npm-global/bin"
printf '#!/bin/sh\necho fake-codex\n' > "$AGENT_HOME/.npm-global/bin/codex"; chmod +x "$AGENT_HOME/.npm-global/bin/codex"
# strip the correct PATH line so only the buggy one remains
grep -vF 'export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$HOME/.opencode/bin:$PATH"' \
    "$AGENT_HOME/.profile" > "$AGENT_HOME/.profile.tmp"
mv "$AGENT_HOME/.profile.tmp" "$AGENT_HOME/.profile"
printf 'export PATH="$HOME/.npm-global:$PATH"\n' >> "$AGENT_HOME/.profile"

BUGBIN="$WORK/bin-bug"; mkdir -p "$BUGBIN"
cat > "$BUGBIN/docker" <<STUB
#!/usr/bin/env bash
args=("\$@")
if [[ "\${args[0]}" == "inspect" ]]; then echo true; exit 0; fi
if [[ "\${args[0]}" == "compose" ]]; then exit 0; fi
i=0
while [[ \$i -lt \${#args[@]} ]]; do
  [[ "\${args[\$i]}" == "exec" ]] && break
  i=\$((i+1))
done
rest=("\${args[@]:\$((i+1))}")
cmd=()
j=0
while [[ \$j -lt \${#rest[@]} ]]; do
  case "\${rest[\$j]}" in
    -i|-t) j=\$((j+1)); continue ;;
    -u|-e) j=\$((j+2)); continue ;;
    ai-workspace) j=\$((j+1)); continue ;;
    *) cmd+=("\${rest[\$j]}"); j=\$((j+1)); continue ;;
  esac
done
exec env HOME="$AGENT_HOME" USER=agent PATH="/usr/bin:/bin" "\${cmd[@]}"
STUB
chmod +x "$BUGBIN/docker"

cat > "$WORK/bug-call.sh" <<EOF
set -euo pipefail
ROOT_DIR="$WORK"
source "$ROOT_DIR/scripts/add/_lib.sh"
verify_agent_tool codex
EOF
OUT="$(PATH="$BUGBIN:$PATH" bash "$WORK/bug-call.sh" 2>&1)" || true
expect_in "historical bug caught loudly" "installed but is not reachable in a fresh login shell" "$OUT"
expect_in "diagnostics present" "exec bash -l" "$OUT"

########################################################################
section "update.sh"
########################################################################
copy_repo update
make_home update
make_shims
make_stub_docker update "$AGENT_HOME" "$SHIMS"
# pre-install codex via the npm shim path
with_stub "bash '$REPO/scripts/add/codex.sh'" >/dev/null 2>&1 || true
printf '#!/bin/sh\necho fake-ollama\n' > "$SHIMS/ollama"; chmod +x "$SHIMS/ollama"

OUT="$(with_stub "bash '$REPO/scripts/update.sh' codex" 2>&1)" || true
expect_in "codex updated via @latest" "[shim npm] install -g @openai/codex@latest" "$OUT"
expect_in "codex update verified" "Codex CLI updated" "$OUT"

OUT="$(with_stub "bash '$REPO/scripts/update.sh' pnpm" 2>&1)" || true
expect_in "absent tool skipped" "pnpm not installed; skipping" "$OUT"

OUT="$(with_stub "bash '$REPO/scripts/update.sh'" 2>&1)" || true
expect_in "ollama opt-in note on plain run" "ollama skipped (large download" "$OUT"
if grep -q "Updating Ollama" <<<"$OUT"; then failed "plain run updated ollama"; else pass "plain run does not update ollama"; fi

OUT="$(with_stub "bash '$REPO/scripts/update.sh' frobnicator" 2>&1)" || true
expect_in "unknown tool rejected" "Unknown tool: frobnicator" "$OUT"

########################################################################
section "add/list.sh"
########################################################################
copy_repo list
make_home list
printf '#!/bin/sh\necho fake-claude\n' > "$AGENT_HOME/.local/bin/claude"; chmod +x "$AGENT_HOME/.local/bin/claude"
make_shims
make_stub_docker list "$AGENT_HOME" "$SHIMS"

OUT="$(with_stub "bash '$REPO/scripts/add/list.sh'" 2>&1)" || true
expect_in "list shows claude installed" "claude:     installed" "$OUT"
expect_in "list shows codex absent" "codex:      NOT installed" "$OUT"
# The routing line greps /home/agent/.claude/settings.json through the
# stubbed docker exec, which on some test machines is a real path — so we
# assert the status line exists rather than which way it reads.
expect_in "list prints routing status" "claude routing:" "$OUT"

########################################################################
section "entrypoint.sh host-key persistence"
########################################################################
ETC="$WORK/etc-ssh"; mkdir -p "$ETC"
UB="$WORK/entry-usrbin"; mkdir -p "$UB"
printf '#!/bin/sh\nexit 0\n' > "$UB/chown"; chmod +x "$UB/chown"
cat > "$UB/install" <<'SHIM'
#!/bin/sh
while [ $# -gt 0 ]; do
  case "$1" in
    -o|-g) shift 2 ;;
    -m) shift 2 ;;
    *) break ;;
  esac
done
cp "$1" "$2"
SHIM
chmod +x "$UB/install"
cat > "$UB/ssh-keygen" <<SHIM
#!/bin/sh
echo generated-key > "$ETC/ssh_host_ed25519_key"
echo generated-key-pub > "$ETC/ssh_host_ed25519_key.pub"
SHIM
chmod +x "$UB/ssh-keygen"
printf '#!/bin/sh\necho "[stub sshd] $*"\n' > "$UB/sshd"; chmod +x "$UB/sshd"
SECRETS="$WORK/secrets"; mkdir -p "$SECRETS"
printf 'ssh-ed25519 AAAA test\n' > "$SECRETS/authorized_keys"
make_home entry
printf 'ssh-ed25519 AAAA test\n' > "$SECRETS/authorized_keys"

ENTRY_HOME="$AGENT_HOME/entry"   # after /home/ remap, home is <fake>/entry
sed -e "s|/etc/ssh|$ETC|g" \
    -e "s|/run/secrets/authorized_keys|$SECRETS/authorized_keys|" \
    -e "s|/usr/sbin/sshd|$UB/sshd|" \
    -e "s|mkdir -p /run/sshd|true|" \
    -e "s|AGENT_USER=\"\${AGENT_USER:-agent}\"|AGENT_USER=entry|" \
    -e "s|/home/|$AGENT_HOME/|g" \
    "$ROOT_DIR/workspace/entrypoint.sh" > "$WORK/entry-test.sh"
chmod +x "$WORK/entry-test.sh"
PATH="$UB:$PATH" bash "$WORK/entry-test.sh" >/dev/null 2>&1 && pass "first boot reaches sshd" || failed "first boot"
expect_file "host keys persisted to volume" "$ENTRY_HOME/.ssh-host/ssh_host_ed25519_key"

rm -f "$ETC"/ssh_host_*
echo previous-key > "$ENTRY_HOME/.ssh-host/ssh_host_ed25519_key"
echo previous-key-pub > "$ENTRY_HOME/.ssh-host/ssh_host_ed25519_key.pub"
PATH="$UB:$PATH" bash "$WORK/entry-test.sh" >/dev/null 2>&1 && pass "second boot reaches sshd" || failed "second boot"
grep -q previous-key "$ETC/ssh_host_ed25519_key" \
    && pass "volume keys restored (stable identity)" \
    || failed "volume keys not restored"

########################################################################
section "download sources (safety allowlist)"
########################################################################
# Every URL an add-on script downloads from must be the vendor's official
# channel. New sources are added here deliberately, with justification.
ALLOWED_DOMAINS="deb.nodesource.com claude.ai opencode.ai ollama.com gitlab.com"
ALLOWED_NPM="pnpm cloakbrowser playwright camoucat patchright @openai/ @musistudio/"

BAD_URLS=0
while IFS= read -r url; do
    host="${url#https://}"
    host="${host%%/*}"
    found=false
    for d in $ALLOWED_DOMAINS; do
        [[ "$host" == "$d" ]] && found=true
    done
    if [[ "$found" != true ]]; then
        echo "  OFF-LIST URL: $url"
        BAD_URLS=$((BAD_URLS+1))
    fi
done < <(grep -rhoE 'https://[a-zA-Z0-9.-]+' "$ROOT_DIR"/scripts --include='*.sh' | sort -u)
[[ "$BAD_URLS" -eq 0 ]] && pass "all https downloads from official domains" || failed "off-allowlist download URL"

# Any non-TLS http:// in scripts must be loopback/internal only.
BAD_HTTP=0
while IFS= read -r url; do
    host="${url#http://}"
    host="${host%%/*}"
    case "$host" in
        localhost|127.0.0.1|host.docker.internal|ccr) ;;
        *) echo "  PLAIN-HTTP URL: $url"; BAD_HTTP=$((BAD_HTTP+1)) ;;
    esac
done < <(grep -rhoE 'http://[a-zA-Z0-9.-]+' "$ROOT_DIR"/scripts --include='*.sh' | sort -u)
[[ "$BAD_HTTP" -eq 0 ]] && pass "no plain-http downloads (loopback/internal only)" || failed "plain-http download"

# Every curl invocation must fail on HTTP errors and verify TLS (-fsSL).
if grep -rn "curl " "$ROOT_DIR"/scripts --include='*.sh' | grep -v -- "-fsSL" | grep -q .; then
    failed "a curl invocation lacks -fsSL"
else
    pass "all curl invocations use -fsSL"
fi

# npm install commands must name an allowlisted package or vendor scope.
BAD_NPM=0
while IFS= read -r spec; do
    found=false
    for p in $ALLOWED_NPM; do
        if [[ "$spec" == "$p" || "$spec" == "$p"@* || ( "$p" == */ && "$spec" == "$p"* ) ]]; then
            found=true
        fi
    done
    if [[ "$found" != true ]]; then
        echo "  OFF-LIST NPM PACKAGE: $spec"
        BAD_NPM=$((BAD_NPM+1))
    fi
done < <(grep -rhoE 'npm install (-g )?[^ ]+' "$ROOT_DIR"/scripts --include='*.sh' | sed -E 's/npm install (-g )?//' | sort -u)
[[ "$BAD_NPM" -eq 0 ]] && pass "all npm packages and vendor scopes are allowlisted" || failed "off-allowlist npm package"

########################################################################
section "preview.sh usage guard"
########################################################################
OUT="$(bash "$ROOT_DIR/scripts/preview.sh" 2>&1)" || true
expect_in "preview usage error" "Usage: " "$OUT"

########################################################################
echo
echo "Results: $PASS_COUNT passed, $FAIL_COUNT failed"
[[ "$FAIL_COUNT" -eq 0 ]] || exit 1
exit 0
