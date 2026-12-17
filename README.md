# AI Infrastructure

Portable AI development infrastructure: one clean container plus opt-in add-on scripts.

The repository creates a fresh, minimal Ubuntu workspace container on any
machine with Docker. Tools — Claude Code, Codex, OpenCode, model-routing
gateways, anything else — are added afterwards with one idempotent script per
tool. Any combination can be installed side by side in the same container.

The setup is **Docker-agnostic with macOS + OrbStack as the default target**:
every script runs on any Docker engine, and anything host-specific (SSH key,
ports, resource names, gateway URLs) lives in `.env` files rather than in the
scripts.

## Supported hosts

| Host | Status |
|---|---|
| macOS + OrbStack | Reference setup; all defaults target it |
| Linux + Docker | Supported (see the file-ownership note below) |
| Windows | Only via WSL2, running the scripts from bash |
| Podman / rootless Docker | Not tested |

**Linux file-ownership note:** the container agent runs as uid 1001. On
OrbStack/Docker Desktop, files it creates in the shared `/workspace` appear
host-side as yours. On plain Linux Docker they appear owned by uid 1001 — if
that matters, `sudo chown -R "$(id -u):$(id -g)" <AI_WORKSPACE_DIR>` after
container-created files, or create files host-side.

**Restricted networks:** the install scripts download from claude.ai,
ollama.com, npm, NodeSource, and GitHub. Behind a corporate proxy, export
`HTTPS_PROXY`/`HTTP_PROXY` (and for npm, configure a mirror in the agent's
`~/.npmrc`) before running them.

## Architecture

- **Docker host** — any machine with a Docker engine. Defaults and docs assume
  macOS with OrbStack; Linux and other hosts work unchanged.
- **Workspace container** — Ubuntu 24.04 with sshd, git and curl only. No
  agents, no runtimes baked in.
- **Home volume** — the agent user's `/home/agent` persists on a named Docker
  volume, so tools installed by add-on scripts, their configs and their logins
  survive container restarts and rebuilds.
- **Project files** — kept on the host, bind-mounted at `/workspace`.

## Repository structure

```text
ai-infrastructure/
├── workspace/
│   ├── Dockerfile            # clean base: Ubuntu + sshd + git/curl
│   ├── entrypoint.sh         # authorized_keys from secret + sshd
│   ├── compose.yaml
│   ├── compose.t3-browser.yaml # opt-in T3 browser image and seccomp profile
│   ├── install-t3-browser-deps.sh # shared Ubuntu dependency installer
│   └── seccomp/              # Chromium profile and upstream license
├── scripts/
│   ├── install.sh            # create the clean container (fresh installs only)
│   ├── compose.sh            # run Compose with the workspace options from .env
│   ├── update.sh             # update installed tools to latest + verify
│   ├── preview.sh            # SSH port-forward a container port to the host
│   └── add/
│       ├── _lib.sh           # shared helpers (sourced by all add scripts)
│       ├── basics.sh         # Node.js + pnpm
│       ├── claude.sh         # Claude Code
│       ├── codex.sh          # OpenAI Codex CLI
│       ├── glab.sh           # GitLab CLI
│       ├── opencode.sh       # OpenCode
│       ├── ccr.sh            # optional: Claude Code Router (npm, in-container)
│       ├── ollama.sh         # optional: Ollama local models (in-container)
│       ├── t3-browser.sh     # optional: libraries and fonts for the T3 Code browser
│       ├── playwright.sh     # optional: standalone Playwright and Chromium
│       ├── cloakbrowser.sh   # optional: CloakBrowser for project browser automation
│       ├── camoucat.sh       # optional: Playwright-driven Firefox build
│       ├── patchright.sh     # optional: Playwright fork for Chromium
│       └── list.sh           # report which add-ons are installed
├── docs/
│   ├── ccr.md                # the optional CCR model-routing gateway
│   ├── ollama.md             # the optional Ollama local-model server
│   └── remote-access.md      # SSH, Claude Desktop, port forwarding
├── tests/
│   └── run.sh                # self-contained script test suite (no Docker needed)
├── .env.example              # documented machine configuration template
├── CONTRIBUTING.md           # how to add a tool and keep the shape
└── README.md
```

Contributions welcome — see [CONTRIBUTING.md](CONTRIBUTING.md) for the
add-on script conventions and the test suite (`bash tests/run.sh`, also run
by CI).

## Fresh installation

Requirements: a Docker engine (on macOS: OrbStack), git, and SSH utilities.

```bash
./scripts/install.sh
```

The installer checks Docker and Compose availability (failing fast with fix
instructions if the Compose plugin is missing), refuses to replace existing
containers or data volumes, generates `.env` with defaults on first run
(preserving an existing one), generates an SSH key if needed, and builds and
starts the clean workspace container.

Verify:

```bash
docker ps
ssh -i ~/.ssh/ai_workspace -p 2222 agent@localhost
```

The container is deliberately bare: `node`, `claude`, `codex` and `opencode`
are all absent until you add them.

## Configuration

All machine-specific settings live in the root `.env`, generated by
`scripts/install.sh` and documented in `.env.example`:

| Variable | Default | Purpose |
|---|---|---|
| `AI_WORKSPACE_DIR` | `~/Documents/ai-workspace` | Host directory mounted at `/workspace` |
| `SSH_KEY_PATH` | `~/.ssh/ai_workspace` | SSH key pair; the `.pub` becomes the container's `authorized_keys` |
| `WORKSPACE_SSH_PORT` | `2222` | Host port for SSH |
| `WORKSPACE_CONTAINER_NAME` | `ai-workspace` | Container name |
| `WORKSPACE_VOLUME_NAME` | `ai_workspace_home` | Persistent home volume name |
| `WORKSPACE_T3_BROWSER` | `0` | Set to `1` for the T3 browser image and bundled Chromium seccomp profile |
| `AGENT_USER` | `agent` | In-container user |
| `NODE_MAJOR_VERSION` | `22` | Node version used by `basics.sh` |

Edit `.env` before running `install.sh` to customize, or afterwards and
recreate the container. Values must be fully resolved (no `${HOME}`
expansion) and must not contain spaces or quotes — both bash and compose read
them verbatim. Never commit the real `.env`. `AGENT_USER` is a first-boot
setting: changing it later requires a fresh home volume.

## Add tools with add-on scripts

Each script is idempotent — safe to re-run any time — and installs into the
*running* container. Add-ons are composable: run any combination. Every
script verifies its tool in a fresh login shell before reporting success.

```bash
./scripts/add/basics.sh      # Node + pnpm + dev basics (tmux, ripgrep, jq, python3, build tools, neovim)
./scripts/add/claude.sh      # Claude Code
./scripts/add/codex.sh       # OpenAI Codex CLI (needs basics.sh)
./scripts/add/glab.sh        # GitLab CLI
./scripts/add/opencode.sh    # OpenCode
./scripts/add/ccr.sh         # optional: CCR model-routing gateway (npm, in-container)
./scripts/add/ollama.sh      # optional: Ollama local models (in-container, CPU-only)
./scripts/add/t3-browser.sh  # optional: T3 Code remote browser dependencies
./scripts/add/playwright.sh   # optional: standalone Playwright and Chromium (needs basics.sh)
./scripts/add/cloakbrowser.sh # optional: CloakBrowser (needs basics.sh and Node.js 22.12+)
./scripts/add/camoucat.sh      # optional: Camoucat and Firefox (needs basics.sh and Node.js 22.15+)
./scripts/add/patchright.sh    # optional: Patchright and Chromium (needs basics.sh)
./scripts/add/list.sh        # see what is installed
```

The CCR gateway and the Ollama server are processes inside the workspace, not
separate containers: start them with `ccr serve` / `ollama serve` (tmux
recommended) after installing and after container restarts — see
[docs/ccr.md](docs/ccr.md) and [docs/ollama.md](docs/ollama.md). On a Mac,
host-native Ollama is much faster than in-container (GPU vs CPU); both modes
are documented.

For T3 Code over SSH, see [T3 Code browser setup](docs/remote-access.md#t3-code-browser).

### GitLab CLI

`./scripts/add/glab.sh` installs the latest verified GitLab CLI release into
the agent's persistent `~/.local/bin`. Run `glab auth login` after connecting
to the workspace over SSH. For a self-managed GitLab instance, use
`glab auth login --hostname gitlab.example.com` with your own hostname.
See the [GitLab CLI guide](https://docs.gitlab.com/cli/).

### Browser automation

Run the add-ons you want from a terminal on the Docker host after `basics.sh`.

- `./scripts/add/playwright.sh` installs the Playwright CLI and its matching
  Chromium build. This works independently of CloakBrowser and needs no key.
  From inside the workspace, run `playwright screenshot http://localhost:3000 /tmp/preview.png`
  while your app is running.
- `./scripts/add/cloakbrowser.sh` installs the CloakBrowser SDK, its compatible
  Playwright Core version and its signed Chromium build. The vendor CLI
  prompts for a free or existing CloakBrowser license key. You can also export
  `CLOAKBROWSER_LICENSE_KEY` in the host shell before running the installer.
- `./scripts/add/camoucat.sh` installs Camoucat and its Firefox build. The
  `Camoucat()` launcher returns a Playwright `Browser` object. The Node package
  and its compatible Playwright Core live under `~/.local/share/camoucat` so
  they can coexist with CloakBrowser. Local launches need no key.
  See the [Camoucat quick start](https://github.com/daijro/camoucat#quick-start).
- `./scripts/add/patchright.sh` installs the Patchright Playwright fork and
  Chromium. Import `chromium` from `patchright` to use the Playwright API.
  Local launches need no key. See the [Patchright Node.js docs](https://github.com/Kaliiiiiiiiii-Vinyzu/patchright-nodejs#usage).

An agent can use the installed CloakBrowser SDK for a one-off check without
adding dependencies to the project. Run this in the workspace while the app
is listening on port 3000.

```bash
node --input-type=module <<'JS'
import { createRequire } from 'node:module';
import { homedir } from 'node:os';
import { pathToFileURL } from 'node:url';

const resolveWorkspacePackage = createRequire(`${homedir()}/.npm-global/lib/package.json`).resolve;
const { launch } = await import(pathToFileURL(resolveWorkspacePackage('cloakbrowser')).href);
const browser = await launch();
try {
    const page = await browser.newPage();
    await page.goto('http://localhost:3000');
    console.log(await page.title());
} finally {
    await browser.close();
}
JS
```

The browser downloads, npm packages and saved license live in the agent's
home volume. Rerun the chosen add-on after recreating the container to
restore the Ubuntu libraries and fonts. T3 Code's built-in Browser panel
uses its own headless Chromium and has its own sandbox requirements.

### Download sources

Every add-on script downloads only from the vendor's official channel, over
HTTPS, with `curl -fsSL` (fail on error, verify TLS):

| Tool | Source |
|---|---|
| Node.js | `deb.nodesource.com` (NodeSource, the official Node apt distribution) |
| Claude Code | `claude.ai` (Anthropic's installer) |
| Codex CLI | npm `@openai/codex` (OpenAI's scope) |
| GitLab CLI | [GitLab release binaries and checksums](https://gitlab.com/gitlab-org/cli/-/releases) |
| OpenCode | `opencode.ai` (the project's installer) |
| CCR | npm `@musistudio/claude-code-router` (the project's scope) |
| Ollama | `ollama.com/download` (the project's documented downloads) |
| Playwright | npm `playwright` and Chromium downloaded by its CLI |
| CloakBrowser | npm `cloakbrowser` and the signed browser build downloaded by its CLI |
| Camoucat | npm `camoucat` and the Firefox build fetched by its CLI |
| Patchright | npm `patchright` and Chromium downloaded by its CLI |
| pnpm | npm `pnpm` (official scope) |

The test suite enforces this as an allowlist: a script that fetches from
anywhere else fails CI. Plain `http://` appears only for loopback/internal
addresses, never for downloads. Note that npm reads the agent's `~/.npmrc`;
a mirror configured there is the machine owner's own choice.

After installing, log in and authenticate each agent (one-time per tool;
logins persist in the home volume):

```bash
ssh -i ~/.ssh/ai_workspace -p 2222 agent@localhost
claude     # or codex / opencode
```

### Persistence semantics

- Tools installed **under the agent home** (`claude`, `codex`, `opencode`,
  `pnpm`, npm globals) live in the home volume and survive container rebuilds.
- Tools installed via **apt** (Node.js) live in the container and are lost on
  a rebuild. Re-running the script detects this and reinstalls only what is
  missing; everything else is detected and skipped.

## Maintenance

Update every installed tool to its latest release (absent tools are skipped,
each update is verified afterwards):

```bash
./scripts/update.sh               # everything installed
./scripts/update.sh codex claude  # only the named tools
./scripts/update.sh glab          # update the GitLab CLI
./scripts/update.sh ollama        # opt-in: ~1.6 GB download, skipped by default
./scripts/update.sh playwright    # update Playwright and its matching Chromium build
./scripts/update.sh cloakbrowser  # update the SDK and Playwright Core; rerun the add-on to check the Chromium build
./scripts/update.sh camoucat patchright  # update both packages and their browser builds
```

Notes:
- Run updates while no agent session is mid-task inside the container; a
  running `ccr serve` / `ollama serve` keeps serving its old version until
  restarted.
- Node updates stay within the `NODE_MAJOR_VERSION` configured in `.env`; to
  move to a new major version, change it there and re-run
  `scripts/add/basics.sh`.
- The persistent home volume grows with models and npm packages — check it
  occasionally with `docker system df`.

Validate configuration without changing anything:

```bash
./scripts/compose.sh config --quiet
```

Build the workspace image without starting or replacing containers:

```bash
./scripts/compose.sh build
```

Recreate the workspace container after a Dockerfile change, then re-run the
add-on scripts that install apt-level tools (typically just `basics.sh`):

```bash
./scripts/compose.sh up -d --build
```

Forward a container port to the host over SSH:

```bash
./scripts/preview.sh 3000
```

See also [docs/ccr.md](docs/ccr.md) for the optional CCR gateway and
[docs/remote-access.md](docs/remote-access.md) for SSH, Claude Desktop, and
port forwarding.

## Security and data

- Never commit `.env` files, API keys, SSH private keys or authentication
  tokens.
- Keep local environment files protected with restrictive permissions
  (the installer creates `.env` with `chmod 600`).
- Keep the SSH private key on the host; only the public key reaches the
  container.
- Do not delete persistent Docker volumes during upgrades or routine
  maintenance.
- The fresh installation procedure deliberately refuses to reuse existing
  named containers or data volumes.
- Existing working environments must never be replaced without explicit
  approval.

## Design principles

- Docker-agnostic setup with macOS + OrbStack as the default target; every
  host-specific value lives in `.env` files, never in scripts.
- One repository for infrastructure configuration, portable between users'
  machines via a single `.env`.
- The base image stays minimal; everything else is an explicit add-on.
- One idempotent script per tool; add-ons compose freely.
- Scripts verify their work: a tool is only reported installed when it is
  reachable in a fresh login shell.
- Fresh installation rather than session or configuration migration.
- Secrets remain local and untracked.
- Installation scripts check for existing resources before making changes.
