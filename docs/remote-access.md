# Remote access

## SSH

SSH is the primary way into the workspace container. The base image runs
sshd with key-only auth (`PasswordAuthentication no`, `PermitRootLogin no`,
`AllowUsers` restricted to the agent user); the public half of
`SSH_KEY_PATH` is injected at startup via a Docker secret.

```bash
ssh -i ~/.ssh/ai_workspace -p 2223 agent@localhost
```

(Values come from the root `.env` — adjust key path, port, and user to your
configuration.)

## Claude Desktop

Configure an SSH connection in Claude Desktop:

| Setting | Value |
|---|---|
| Host | `localhost` |
| Port | `WORKSPACE_SSH_PORT` (default `2223`) |
| User | `AGENT_USER` (default `agent`) |
| Identity file | `SSH_KEY_PATH` (default `~/.ssh/ai_workspace`) |

If you use the optional CCR gateway (see [ccr.md](ccr.md)), set the gateway
URL to the HTTPS OrbStack hostname
`https://ccr.claude-code-router.orb.local` — Claude Desktop's remote engine
requires HTTPS for non-loopback gateway addresses.

## Port forwarding

`scripts/preview.sh` forwards a container port to the host over SSH (e.g. to
preview a dev server):

```bash
./scripts/preview.sh 3000     # http://localhost:3000 on the host
```
