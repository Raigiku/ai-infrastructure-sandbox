# Optional: Claude Code Router (CCR)

CCR is a model-routing gateway for Claude Code. It is an optional add-on —
nothing CCR-related happens in the base setup unless you run:

```bash
./scripts/add/ccr.sh YOUR_CCR_CLIENT_API_KEY
```

The script:

1. Clones the upstream CCR repository (musistudio/claude-code-router) into
   `claude-code-router/` if missing (gitignored, never committed).
2. Generates a fresh CCR web token in `ccr/.env` if missing.
3. Builds and starts the CCR container.
4. Attaches the workspace container to the CCR Docker network (idempotent;
   re-run after any workspace container recreation, which drops the
   attachment).
5. Writes `~/.claude/settings.json` inside the workspace so Claude Code
   routes through the gateway:

   ```json
   {
     "env": {
       "ANTHROPIC_BASE_URL": "http://ccr:8080",
       "ANTHROPIC_AUTH_TOKEN": "YOUR_CCR_CLIENT_API_KEY",
       "CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY": "1"
     }
   }
   ```

   An existing `settings.json` with a different configuration is never
   overwritten — the script tells you to edit it manually instead.

## Web interface

`ccr.sh` generates the right URL for the host:

- **macOS + OrbStack** (the default target):
  `https://ccr.claude-code-router.orb.local` — OrbStack's built-in HTTPS
  hostname, which Claude Desktop's remote engine requires.
- **Any other Docker host**: `http://localhost:3458` (override with
  `CCR_HOST_PORT` in `ccr/.env`).

Configure providers in the CCR web interface. CCR's web authentication token
is in `ccr/.env`; the client API key comes from CCR's configuration. Never
commit either.

## Ollama

Ollama runs natively on the host (on macOS: install and launch the Ollama
app). Add it through CCR with:

```text
Base URL: http://host.docker.internal:11434/v1
API key: ollama
```

## Persistence

- CCR's data volume (`claude-code-router_ccr-data`) persists across
  recreation.
- The workspace's `settings.json` lives in the persistent home volume.
- The network attachment does **not** survive workspace recreation — re-run
  `ccr.sh` after rebuilding the workspace container.
