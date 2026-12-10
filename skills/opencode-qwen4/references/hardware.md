# Recommended machine

Proper use of `UD-Q4_K_XL` means the n-gram engram stays on SSD and only the experts that fire are resident. The quant is about 36 GiB on disk. About 11.5 GiB of that is the engram table, and it is read from disk rather than pinned. The mixture-of-experts block has 256 experts. Each token runs 8 routed experts plus 1 shared expert, about 3B parameters of the 35B total. The other experts stay on disk or in host RAM.

Unsloth's recipe for this quant is mmap, lazy load, and the engram tensor on the CPU. Ollama 0.40.21 and newer does the same kind of paging for Qwen4: the engram is a lazy host read, and experts that do not fit in VRAM spill to RAM. The MTP draft head is inside the quant. Draft depth is 2 so a speculative step does not pull a wider set of experts across the bus.

## Minimum

- Apple Silicon: 32 GB unified memory
- Discrete NVIDIA or AMD GPU: 24 GB of VRAM
- Free disk: 40 GB for the download

A 24 GB GPU does not hold every expert. That is the intended run: the engram stays off the GPU, and the MoE cache holds the experts that are in use. A 32 GB Apple Silicon machine is the Mac Unsloth names for `UD-Q4_K_XL`.

`./install.sh` uses this minimum. It prints CAN RUN only when the computer meets it, then stops. A 24 GB Apple Silicon machine is under this minimum for this quant. Under 24 GB of unified memory the hot set does not fit. CPU-only and partial CPU offload are under this minimum and too slow to use properly.

The native context is 1,048,576 tokens. The installer allocates 32,768. The cache here is smaller than a dense model of this size, and 32,768 still fits the minimum machine. Raise it only when the machine has memory left after the hot experts and the engram mapping.
