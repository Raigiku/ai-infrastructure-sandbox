# Contributing

Thanks for improving this setup. The repo's shape is its main feature —
please keep it.

## The model

- **One clean container** (`workspace/`): Ubuntu + sshd + git/curl, nothing
  else. If a change adds something to the base image, it probably belongs
  in an add-on script instead.
- **One idempotent script per tool** (`scripts/add/`): each installs into
  the *running* container via `docker exec`, is safe to re-run, and works
  alongside every other add-on.
- **Machine-specific values live in `.env`**, never in scripts. Scripts must
  run on any Docker host (macOS + OrbStack is the default target, Linux is
  supported).

## Writing an add-on script

Copy `scripts/add/codex.sh` as your template and keep the shape:

1. `set -euo pipefail`, set `ROOT_DIR`, source `_lib.sh`
2. `require_container_running`
3. Guard with `have_root` / `have_agent` — skip when already installed
4. Install via the vendor's official channel
5. `ensure_path` for any new bin directory (remember: npm globals live in
   `~/.npm-global/bin`, the *bin* subdirectory of the prefix)
6. **Verify before claiming success**: `verify_root_tool` / `verify_agent_tool`
   — a script must never print `[OK]` for a tool that a fresh login shell
   cannot find
7. `list.sh` and `update.sh` must learn about the new tool

Processes (like `ccr serve`, `ollama serve`) are documented as processes:
no daemons or init systems in the base container.

**Download sources are an allowlist.** Scripts must fetch tools only from
the vendor's official channel over HTTPS (`curl -fsSL` or an official npm
scope). `tests/run.sh` enforces this — adding a new source means adding it
to the allowlist in the test *and* being able to point at the vendor's own
docs for that URL. No mirrors, no plain HTTP, no `curl | bash` from
anywhere that isn't the vendor's domain.

## Testing

`bash tests/run.sh` is self-contained (docker is stubbed; no network) — run
it before every commit, and extend it for every new behavior:

- add your tool's install/skip/verify paths to the suite
- if you fix a bug, add the failing scenario as a test first
  (see the "historical PATH bug" section for the pattern)

CI runs the suite on every push and pull request.

## Before opening a PR

- `bash tests/run.sh` passes
- `bash -n` on anything you touched passes (included in the suite)
- docs (`README.md`, `docs/`) updated if behavior changed
- secrets stay out: `.env`, keys, and tokens are never committed
