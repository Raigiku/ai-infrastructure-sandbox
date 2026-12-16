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

## Multiple devices

The container's `authorized_keys` is exactly the file at `${SSH_KEY_PATH}.pub`
— and it may contain **multiple** public keys, one per line. To log in from a
second machine:

```bash
cat ~/.ssh/second-machine.pub >> ~/.ssh/ai_workspace.pub
docker restart ai-workspace     # entrypoint re-reads the key file
```

## Stable host identity

The container's SSH host keys persist in the home volume, so the host keeps
its identity across rebuilds — clients won't see
"REMOTE HOST IDENTIFICATION HAS CHANGED" after a container recreation.

## Claude Desktop

Configure an SSH connection in Claude Desktop:

| Setting | Value |
|---|---|
| Host | `localhost` |
| Port | `WORKSPACE_SSH_PORT` (default `2223`) |
| User | `AGENT_USER` (default `agent`) |
| Identity file | `SSH_KEY_PATH` (default `~/.ssh/ai_workspace`) |

If you use the optional in-container CCR gateway (see [ccr.md](ccr.md)), set
the gateway URL to `http://localhost:3456` — the remote engine runs inside the
workspace, so the gateway is loopback from its point of view.

## Port forwarding

`scripts/preview.sh` forwards a container port to the host over SSH (e.g. to
preview a dev server):

```bash
./scripts/preview.sh 3000     # http://localhost:3000 on the host
```
