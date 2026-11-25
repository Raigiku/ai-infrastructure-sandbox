# AI Infrastructure

Portable AI development infrastructure for macOS and Apple Silicon.

## Components
- OrbStack / Docker
- Claude Code Router (CCR)
- Ubuntu SSH workspace
- Claude Code
- Ollama
- OpenCode Go

## Directories
- workspace/: workspace container image
- scripts/: lifecycle and maintenance
- setup/: new-machine setup
- docs/: architecture and recovery
- claude-code-router/: separately managed upstream CCR checkout

## Important
- Project files live separately in ~/Documents/ai-workspace.
- Never commit secrets or SSH keys.
- Preserve persistent Docker volumes during upgrades.
- Bootstrap scripts must detect existing resources before creating anything.
