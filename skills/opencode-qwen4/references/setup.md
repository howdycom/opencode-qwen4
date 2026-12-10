# Setup

Run `scripts/install.sh` from the directory that contains `SKILL.md`. A clone of this repo also exposes that script as `./install.sh`. The script does not call a model. Its printed verdict is the decision. Quote that verdict. Do not replace it with your own guess.

The quant is [unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) at `UD-Q4_K_XL`. It is a two-file GGUF. The second file is the engram.

## Check

With no arguments the script prints whether this computer can host the quant, which runtime it would use, and exits. It does not install anything.

## Runtime

Ollama is the runtime when `ollama` is on PATH and the version is 0.40.21 or newer. That version knows the Qwen4 architecture, lazy-reads the engram, and spills experts that do not fit. The installer creates `qwen4-35b:ud-q4_k_xl` from `hf.co/unsloth/Qwen4-35B-A3B-GGUF:UD-Q4_K_XL` and sets the thinking-mode sampler plus MTP draft depth 2.

llama.cpp is the runtime when Ollama is missing or older than that. `--llama-cpp` forces that path. `--ollama` forces Ollama and stops if this machine's Ollama cannot load Qwen4.

The llama.cpp path needs a build that contains Qwen4 (llama.cpp master at or after [ggml-org/llama.cpp#33626](https://github.com/ggml-org/llama.cpp/pull/33626)). The installer builds `llama-server` into `~/.local/share/opencode-qwen4/llama.cpp` when the `llama-server` already on PATH is too old. It does not replace a Homebrew binary. The server is the Unsloth command: mmap, lazy mode, the engram tensor on CPU, MTP draft depth 2, and the thinking-mode sampler. It listens on port 8094.

Thinking-mode sampling, used for coding and agent work: temperature 1.0, top_p 0.95, top_k 20, min_p 0.0, repeat penalty 1.0. Reasoning effort stays at high, which is the model default.

## Host

On the computer that will load the model:

```bash
./install.sh --install
```

The script repeats the check. It installs only when the verdict is CAN RUN, and only after a typed `YES` (or `--yes` when there is no terminal). CAN RUN means the computer meets the recommended minimum in [hardware.md](hardware.md). Anything else is too slow to use properly, or the weights do not fit. Do not pass `--allow-slow` unless the user explicitly accepts that.

The host install installs the runtime, downloads the quant (about 36 GiB), installs OpenCode, and writes `~/.config/opencode/opencode.json`. It also binds the runtime on the local network. Context is set on this model only. The installer does not change `OLLAMA_CONTEXT_LENGTH`, so other Ollama models keep their own context.

On the llama.cpp path the install waits until `http://127.0.0.1:8094/v1/models` lists the model. llama-server opens port 8094 while the quant is still downloading and answers "Loading model" until then. Other computers cannot use the model during that wait.

OpenCode on an Ollama host uses `http://127.0.0.1:11434/v1` and `ollama/qwen4-35b:ud-q4_k_xl`. OpenCode on a llama.cpp host uses `http://127.0.0.1:8094/v1` and `llamacpp/qwen4-35b-ud-q4_k_xl`.

## Client

On a computer that should call a host instead of loading the model:

```bash
./install.sh --client http://HOST:11434 --install
```

Use port 8094 when the host is llama.cpp. This path does not pull the model and does not bind a server. A computer that cannot host the model can still be a client.

## LAN

Ollama and llama.cpp have no authentication. Binding 0.0.0.0 lets every device that can reach this computer use the model. Do this only on a trusted LAN. Do not forward the port to the internet.

Ollama listens on port 11434. llama.cpp listens on port 8094. Do not set the bind address yourself. Use the installer so this warning is printed before anything changes.

## Skill links

`--install` links this skill into:

- `~/.claude/skills/opencode-qwen4` for Claude Code, OpenCode, and Muse Code
- `~/.grok/skills/opencode-qwen4` for Grok
- `~/.codex/skills/opencode-qwen4` for Codex

Muse Code also scans the Codex skill directory, so it may list this skill twice. Both links are the same directory. `--link` does only this step.
