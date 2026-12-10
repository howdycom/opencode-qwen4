# OpenCode + Qwen4 35B-A3B

A skill and a no-LLM installer for running [OpenCode](https://opencode.ai) on Unsloth `UD-Q4_K_XL` of [Qwen4-35B-A3B](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF).

The quant is a mixture of experts. The file is about 36 GiB because it holds all 256 experts and an 11.5 GiB n-gram engram. A token runs 8 routed experts plus 1 shared expert. The engram stays on SSD. Experts that do not fit stay in host RAM or on disk.

`./install.sh` does not call a model. It checks whether this computer can run the quant, prints the verdict, and stops. Nothing is installed until you run it again with `--install` and confirm.

Ollama is the server when this machine has Ollama 0.40.21 or newer. That build knows Qwen4. Otherwise the installer builds a current [llama.cpp](https://github.com/ggml-org/llama.cpp) and serves the GGUF with Unsloth's mmap and lazy-engram flags. `--llama-cpp` forces llama.cpp. `--ollama` forces Ollama.

Claude Code, Grok, Muse Code, Codex, and OpenCode can load the skill. In those products the paid model only reviews. OpenCode on this quant does the implementation.

The layout follows [opencode-qwen3-coder](https://github.com/bastosmichael/opencode-qwen3-coder).

## Recommended machine

- Apple Silicon: 32 GB unified memory
- Discrete NVIDIA or AMD GPU: 24 GB of VRAM
- Free disk: 40 GB for the download

A 24 GB GPU is enough because the engram and the idle experts are not all in VRAM. CPU-only is under this minimum. Details are in [skills/opencode-qwen4/references/hardware.md](skills/opencode-qwen4/references/hardware.md).

## Install

```bash
git clone https://github.com/bastosmichael/opencode-qwen4.git
cd opencode-qwen4
./install.sh
```

Read the verdict. If it says this computer can run the model:

```bash
./install.sh --install
```

Type `YES` when asked. The download is about 36 GiB.

To call a model that is already running on another machine, without downloading it:

```bash
./install.sh --client http://HOST:11434 --install
```

Use port 8094 when that host is llama.cpp. Read [skills/opencode-qwen4/references/setup.md](skills/opencode-qwen4/references/setup.md) before binding the server to the LAN.

## Skill

The skill is [skills/opencode-qwen4](skills/opencode-qwen4/SKILL.md). `--install` links it into the user skill directories those harnesses scan. `--link` does only that step.

## License

MIT
