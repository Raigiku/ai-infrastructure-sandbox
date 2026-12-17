#!/usr/bin/env bash
# Report which add-ons are installed in the workspace container.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

require_container_running

echo "Add-ons in container '$CONTAINER_NAME':"
echo

if have_root node; then
    echo "  node:       installed (scripts/add/basics.sh)"
else
    echo "  node:       NOT installed  -> scripts/add/basics.sh"
fi

if have_agent pnpm; then
    echo "  pnpm:       installed (scripts/add/basics.sh)"
else
    echo "  pnpm:       NOT installed  -> scripts/add/basics.sh"
fi

if have_root tmux; then
    echo "  dev basics: installed (tmux, ripgrep, jq, python3, build tools)"
else
    echo "  dev basics: NOT installed  -> scripts/add/basics.sh"
fi

if have_agent claude; then
    echo "  claude:     installed (scripts/add/claude.sh)"
else
    echo "  claude:     NOT installed  -> scripts/add/claude.sh"
fi

if have_agent codex; then
    echo "  codex:      installed (scripts/add/codex.sh)"
else
    echo "  codex:      NOT installed  -> scripts/add/codex.sh"
fi

if have_agent glab; then
    echo "  glab:       installed (scripts/add/glab.sh)"
else
    echo "  glab:       NOT installed  -> scripts/add/glab.sh"
fi

if have_agent opencode; then
    echo "  opencode:   installed (scripts/add/opencode.sh)"
else
    echo "  opencode:   NOT installed  -> scripts/add/opencode.sh"
fi

if have_agent cloakbrowser; then
    echo "  cloakbrowser CLI: installed (scripts/add/cloakbrowser.sh)"
else
    echo "  cloakbrowser CLI: NOT installed  -> scripts/add/cloakbrowser.sh"
fi

if have_agent playwright; then
    echo "  playwright: installed (scripts/add/playwright.sh)"
else
    echo "  playwright: NOT installed  -> scripts/add/playwright.sh"
fi

if have_agent camoucat; then
    echo "  camoucat:   installed (scripts/add/camoucat.sh)"
else
    echo "  camoucat:   NOT installed  -> scripts/add/camoucat.sh"
fi

if have_agent patchright; then
    echo "  patchright: installed (scripts/add/patchright.sh)"
else
    echo "  patchright: NOT installed  -> scripts/add/patchright.sh"
fi

if have_root ollama; then
    echo "  ollama:     installed (scripts/add/ollama.sh)"
else
    echo "  ollama:     NOT installed  -> scripts/add/ollama.sh"
fi

if have_agent ccr; then
    echo "  ccr:       installed (scripts/add/ccr.sh)"
else
    echo "  ccr:       NOT installed  -> scripts/add/ccr.sh"
fi

if docker exec -u "$AGENT_USER" -e HOME="$AGENT_HOME" "$CONTAINER_NAME" \
        grep -q 'ANTHROPIC_BASE_URL' "$AGENT_HOME/.claude/settings.json" 2>/dev/null; then
    echo "  claude routing: gateway (settings.json)"
else
    echo "  claude routing: direct"
fi
