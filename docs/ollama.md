# Optional: Ollama (local models)

`scripts/add/ollama.sh` installs the official Ollama release binary
([github.com/ollama/ollama](https://github.com/ollama/ollama)) inside the
workspace container.

```bash
./scripts/add/ollama.sh
```

## Running

The server is a process, like the CCR gateway — it runs while a process
keeps it alive:

```bash
ssh -i ~/.ssh/ai_workspace -p 2222 agent@localhost
tmux            # installed by scripts/add/basics.sh; survives SSH disconnects
ollama serve
```

Then pull and run models as usual:

```bash
ollama pull llama3.2
ollama run llama3.2
```

The API listens on `localhost:11434` inside the container. For host access:

```bash
./scripts/preview.sh 11434
```

## Persistence

- Models live in `~/.ollama` inside the persistent home volume — they
  survive container rebuilds (and they are large; the volume grows with
  every pull).
- The installed binary is apt-level: lost on rebuild, reinstalled by
  re-running the script.
- The running server process does not survive restarts — `ollama serve`
  again.

## Container vs host-native

Inside a container Ollama runs **CPU-only** (macOS/OrbStack does not pass the
GPU through). On a Mac, the native Ollama app uses the GPU (Metal) and is
dramatically faster for large models. Both modes can coexist — pick per
tool, or run the fast one:

| Mode | Install | In-container tools use |
|---|---|---|
| In-container (this script) | `scripts/add/ollama.sh` | `http://localhost:11434/v1` |
| Host-native (Mac app) | [ollama.com/download](https://ollama.com/download) | `http://host.docker.internal:11434/v1` |

For CCR, add whichever you use as a provider with the matching base URL and
API key `ollama` (see [ccr.md](ccr.md)).

## GPU on Linux hosts

The script installs the base package (CPU runners included). On Linux Docker
hosts with NVIDIA or AMD GPUs, additionally extract the `cuda`/`rocm` package
following [Ollama's Linux docs](https://docs.ollama.com/linux).
