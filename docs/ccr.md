# Optional: Claude Code Router (CCR)

CCR is a model-routing gateway for Claude Code. It is an optional add-on that
installs **inside the workspace container** as an npm package — no second
container, no Docker networking. Claude Code reaches the gateway at
`http://localhost:3456` because both run in the same container.

## Install

```bash
./scripts/add/ccr.sh YOUR_CCR_CLIENT_API_KEY
```

The script requires Node (`scripts/add/basics.sh`), installs
`@musistudio/claude-code-router` as an npm global into the persistent home
volume, verifies the `ccr` command, and writes `~/.claude/settings.json`
inside the workspace:

```json
{
  "env": {
    "ANTHROPIC_BASE_URL": "http://localhost:3456",
    "ANTHROPIC_AUTH_TOKEN": "YOUR_CCR_CLIENT_API_KEY",
    "CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY": "1"
  }
}
```

An existing `settings.json` with a different configuration is never
overwritten — the script tells you to edit it manually instead. Without an
argument the auth token is a placeholder to replace once you have a client
key (see below).

## Running the gateway

The gateway is a **process**, not a container — it runs while a process keeps
it alive:

```bash
ssh -i ~/.ssh/ai_workspace -p 2222 agent@localhost
tmux            # installed by scripts/add/basics.sh; survives SSH disconnects
ccr serve
```

After a workspace container restart, start it again the same way.

## Management UI

With the gateway running, forward the UI port to the host in another
terminal:

```bash
./scripts/preview.sh 3458
```

Then open `http://localhost:3458` on the host. Configure a provider and its
credentials there, and create a CCR client API key under **API Keys** — that
is the `ANTHROPIC_AUTH_TOKEN` for `~/.claude/settings.json` (re-run
`scripts/add/ccr.sh YOUR_KEY` to update it, or edit the file directly).

## Ollama

Ollama can run either inside the workspace (`scripts/add/ollama.sh`, reached
at `http://localhost:11434/v1` — same container) or natively on the host
(reached at `http://host.docker.internal:11434/v1`). On a Mac the host-native
app is much faster (GPU); in a container Ollama is CPU-only. Either way, add
it as a CCR provider with the matching base URL and API key `ollama`. See
[ollama.md](ollama.md).

## Persistence

- CCR's config, provider credentials, and client keys live under
  `~/.claude-code-router/` in the persistent home volume — they survive
  container rebuilds.
- The installed `ccr` binary persists like any npm global.
- The **running gateway process** does not survive restarts — start it again
  with `ccr serve`.
