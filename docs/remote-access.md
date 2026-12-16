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

## T3 Code browser

T3 Code installs its remote runtime when it connects over SSH and downloads
headless Chromium on first use. The workspace can build in its system
libraries and fonts and apply a seccomp profile that lets Chromium create
the namespaces it needs for its sandbox.

On the Docker host, use this for a fresh checkout with no `.env` file.

```bash
WORKSPACE_T3_BROWSER=1 ./scripts/install.sh
```

For an existing configuration, add or set `WORKSPACE_T3_BROWSER=1` in the
repo's `.env`. For an existing workspace, finish active agent sessions and
apply the setting with the Compose wrapper.

```bash
./scripts/compose.sh up -d --build
```

Recreating the container keeps the named home volume and bind-mounted
projects. Rerun any add-ons that installed system packages, such as
`basics.sh`, if you use them. The T3 browser libraries are included in the
opt-in image. Reconnect T3 over SSH and open a fresh Browser tab.

The installer and `scripts/compose.sh` read the saved setting for future
builds and recreates. The option defaults to `0`, which uses Docker's standard
profile. The opt-in profile starts with the
[Moby profile at revision 9ee3204](https://github.com/moby/profiles/blob/9ee3204f0d0cfa19ca2c6a7b0fcf5a2b353954ae/seccomp/default.json)
and adds the `clone`, `setns`, and `unshare` rule documented by
[Playwright](https://playwright.dev/docs/docker#crawling-and-scraping).
Its upstream license is included in `workspace/seccomp/LICENSE`. The added
permissions apply to the whole workspace container.

To supply only the libraries and fonts to a running workspace, use the
system package add-on from the Docker host.

```bash
./scripts/add/t3-browser.sh
```

If Chromium still reports a sandbox error with the profile enabled, check
the Docker host's namespace policy. See the
[T3 Code browser host setup](https://t3.codes/docs/remote-access#browser-host-setup).
