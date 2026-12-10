---
name: opencode-qwen4
description: >
  Installs OpenCode on local or LAN Qwen4-35B-A3B UD-Q4_K_XL and uses that
  model as the implementation sub-agent. The quant is a MoE: the engram stays
  on SSD and only the experts that fire are resident. Ollama is used when it
  is new enough. Otherwise llama.cpp serves the GGUF. The expensive session
  only reviews the sub-agent's diff. Use when the user mentions opencode,
  qwen4, UD-Q4_K_XL, a local MoE coder, llama.cpp, or wants a cheap local
  coder reviewed by Claude, Grok, Muse, Codex, or OpenCode.
compatibility: claude-code, grok, muse-code, codex, opencode
license: MIT
metadata:
  version: "1.0.0"
---

# OpenCode + Qwen4 35B-A3B

## Role

You are the implementer only when this session's model is `ollama/qwen4-35b:ud-q4_k_xl` or `llamacpp/qwen4-35b-ud-q4_k_xl`, or the task names you as the OpenCode implementer. Claude Code, Grok, Muse Code, Codex, and any other model are the reviewer.

The reviewer does not write the product code and does not hand implementation to this harness's own sub-agents. Those sub-agents spend the expensive model. Implementation runs in OpenCode on Qwen4-35B-A3B `UD-Q4_K_XL`.

## Setup

Run `scripts/install.sh` from the directory that contains this file. With no arguments it only prints whether this computer can run the model, then it stops. It does not call a model.

Read [references/setup.md](references/setup.md) before a host install, a client install, or a LAN bind.

If the verdict is not CAN RUN, stop. That computer is under the recommended minimum in [references/hardware.md](references/hardware.md). Do not pull the model and do not do the task on the expensive model. Do not pass `--allow-slow` unless the user explicitly accepts that the model will be too slow to use properly. A client install is the exception: it points OpenCode at an existing host and does not load the model here.

## Reviewer

1. Confirm the target repository.
2. Write a task with the outcome, the files in scope, how to verify, and the changes that are out of scope. Tell the implementer not to push and not to change git config.
3. From the directory that contains this file, run:

   ```bash
   scripts/delegate.sh /absolute/path/to/repo "the task"
   ```

   `delegate.sh` runs `opencode run --standalone --model <the installed model> --auto` in that repository. The model id comes from `~/.config/opencode-qwen4/runtime.env`. `--auto` lets that run edit files and run shell commands there. You still review the result.

4. Read [references/review.md](references/review.md) and review the diff the script prints. Do not edit the files.
5. If the diff fails, run `scripts/delegate.sh` again with the failure list. Stop after three implementation passes and tell the user what is still wrong.
6. If it passes, report what changed and the verification that actually ran. Do not claim a test passed unless its output is in the transcript.

If OpenCode or the local server is down, say so and stop. Do not implement the task yourself unless the user explicitly tells you to use this session's model.

## Implementer

Do the task in the current repository. Do not start another OpenCode. Do not push. When you finish, list the files changed, the commands you ran, and what you did not verify.
