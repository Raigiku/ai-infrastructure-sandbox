# AI Infrastructure

Portable AI development infrastructure for macOS and Apple Silicon.

This repository contains the configuration and scripts needed to create a fresh AI development environment on a Mac.

## Architecture

The environment consists of:

- **OrbStack** — Docker runtime on macOS.
- **Claude Code Router (CCR)** — model routing and provider management.
- **Ubuntu SSH workspace** — isolated development environment.
- **Claude Code** — coding agent inside the workspace.
- **Ollama** — local Mac application providing access to Ollama models.
- **OpenCode Go** — additional model provider.

Project files are kept separately in:

```text
~/Documents/ai-workspace
```

## Repository structure

```text
ai-infrastructure/
├── ccr/
│   ├── compose.yaml
│   └── .env.example
├── workspace/
│   ├── Dockerfile
│   ├── entrypoint.sh
│   └── compose.yaml
├── scripts/
│   ├── bootstrap.sh
│   └── install.sh
├── setup/
├── docs/
├── .env.example
├── .gitignore
└── README.md
```

The upstream CCR repository is cloned separately into:

```text
ai-infrastructure/claude-code-router/
```

It is excluded from this repository's Git history.

## Fresh Mac installation

### 1. Prepare macOS

Requirements:

- Apple Silicon Mac.
- macOS.
- OrbStack.
- Git.
- SSH utilities and OpenSSL.

Install OrbStack and launch it. Confirm Docker is available:

```bash
docker info
docker context use orbstack
```

### 2. Obtain this repository

Place the `ai-infrastructure` repository in:

```text
~/ai-infrastructure
```

The repository currently has no remote configured. Transfer or obtain the repository separately before running the installer.

### 3. Run the installer

From the repository directory:

```bash
cd ~/ai-infrastructure
chmod +x scripts/install.sh
./scripts/install.sh
```

The installer:

1. Checks macOS, Apple Silicon and Docker.
2. Refuses to reuse existing workspace or CCR containers and data volumes.
3. Generates an SSH key if one does not already exist.
4. Creates `~/Documents/ai-workspace`.
5. Creates machine-specific environment files.
6. Generates a fresh CCR web authentication token.
7. Clones the upstream CCR repository.
8. Builds and starts CCR.
9. Builds and starts the Ubuntu workspace.

The installation creates fresh Claude and CCR data. It does not migrate previous sessions or CCR configuration.

### 4. Verify the installation

Check containers:

```bash
docker ps
```

Check the workspace SSH connection:

```bash
ssh -i ~/.ssh/claude_orbstack -p 2222 agent@localhost
```

Inside the workspace:

```bash
cd /workspace
claude --version
curl http://ccr:8080/health
```

The CCR health endpoint should respond successfully.

## Configure CCR providers

Open the CCR web interface:

```text
https://ccr.claude-code-router.orb.local
```

Use the CCR web authentication token stored in:

```text
ccr/.env
```

Configure providers through the CCR interface.

### OpenCode Go

Add the OpenCode Go provider and its API credentials through CCR.

Do not store API keys in Git-tracked files.

### Ollama

Install and launch the native Ollama application on macOS.

For CCR running inside Docker, use:

```text
Base URL: http://host.docker.internal:11434/v1
API key: ollama
```

Add the desired Ollama model IDs through CCR.

Ollama remains native on macOS; it is not part of the Docker stack.

## Connect Claude Code

CCR's web authentication token and its client API key are separate credentials.

Obtain the CCR client API key from CCR's configuration.

Inside the workspace, configure Claude Code to use:

```json
{
  "env": {
    "ANTHROPIC_BASE_URL": "http://ccr:8080",
    "ANTHROPIC_AUTH_TOKEN": "YOUR_CCR_CLIENT_API_KEY",
    "CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY": "1"
  }
}
```

Replace the placeholder locally. Never commit the real key.

Run Claude Code from:

```bash
cd /workspace
claude
```

## Claude Desktop remote connection

Configure an SSH connection in Claude Desktop:

| Setting | Value |
|---|---|
| Host | `localhost` |
| Port | `2222` |
| User | `agent` |
| Identity file | `~/.ssh/claude_orbstack` |

For the gateway URL, use:

```text
https://ccr.claude-code-router.orb.local
```

The HTTPS OrbStack hostname is important because Claude Desktop's remote engine requires HTTPS for non-loopback gateway addresses.

## Maintenance

Check configuration without changing running resources:

```bash
./scripts/bootstrap.sh
```

Build the workspace image without starting or replacing containers:

```bash
./scripts/bootstrap.sh --build
```

CCR can be managed separately:

```bash
docker compose \
  --env-file ccr/.env \
  -f ccr/compose.yaml \
  ps
```

Workspace:

```bash
docker compose \
  --env-file .env \
  -f workspace/compose.yaml \
  ps
```

## Security and data

- Never commit `.env` files, API keys, SSH private keys or authentication tokens.
- Keep local environment files protected with restrictive permissions.
- Keep the SSH private key on the Mac; only the public key is supplied to the workspace.
- Do not delete persistent Docker volumes during upgrades or routine maintenance.
- The fresh installation procedure deliberately refuses to reuse existing named data volumes.
- Keep project files in `~/Documents/ai-workspace`, outside the infrastructure repository.

## Design principles

- One repository for infrastructure configuration.
- Fresh installation rather than session or configuration migration.
- Separate upstream CCR source from our own configuration.
- Ollama runs natively on macOS.
- Secrets remain local and untracked.
- Installation scripts check for existing resources before making changes.
- Existing working environments must never be replaced without explicit approval.
