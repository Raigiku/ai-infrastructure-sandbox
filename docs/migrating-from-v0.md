# Migrating from the previous version (v0)

The previous version of this repository was opinionated: Claude Code and
Node were baked into the image, the workspace was hard-wired to a CCR
container, and resources used the names below.

| v0 | v1 (current) |
|---|---|
| Container `claude-workspace` | `${WORKSPACE_CONTAINER_NAME}` (default `ai-workspace`) |
| Volume `claude_agent_data` at `~/.claude` | `${WORKSPACE_VOLUME_NAME}` at `/home/agent` |
| SSH key `~/.ssh/claude_orbstack` | `${SSH_KEY_PATH}` (default `~/.ssh/ai_workspace`) |
| `.env` vars `SSH_AUTHORIZED_KEYS_FILE`, `WORKSPACE_SSH_PORT=2222` | `SSH_KEY_PATH`, `WORKSPACE_SSH_PORT`, plus name/user knobs |

## Running the new version alongside the old one

The new installer leaves the old container and volume untouched (different
names), so both can run side by side. The only conflict is the SSH port:

1. If the old container is still running on `2222`, create `.env` by hand
   with a different port before installing:

   ```bash
   WORKSPACE_SSH_PORT=2223
   ```

   The installer checks for port collisions and refuses early with a clear
   message if you forget.

2. Run `./scripts/install.sh`, then the add-on scripts you want. Both
   containers mount the same host workspace directory at `/workspace`.

3. When the new container does everything you need, retire the old one
   explicitly:

   ```bash
   docker rm -f claude-workspace
   docker volume rm claude_agent_data
   ```

## Notes

- A v0 `.env` is not compatible with v1 (different variable names). The
  installer generates a fresh one; remove or rename the old file first.
- v0 ran CCR as a separate Docker container built from an upstream clone.
  v1 installs CCR *inside the workspace* as an npm package
  (`scripts/add/ccr.sh`). The v0 CCR container can keep serving the old
  workspace; when you retire it, note that its provider configuration lives in
  the old `claude-code-router_ccr-data` volume and is not migrated — configure
  providers once in the new in-container CCR UI. Cleanup when ready:

  ```bash
  docker rm -f claude-code-router-ccr-1
  docker volume rm claude-code-router_ccr-data
  rm -rf claude-code-router/        # the upstream clone
  ```
