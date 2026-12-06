# xps15 — llama.cpp

Notes for the `xps15` llama.cpp router. The Nix side lives in
[`xps15.nix`](./xps15.nix); this file holds the rationale and tuning notes.

## Hardware

| Component | Value |
|---|---|
| Machine | Dell XPS 15 9510 (headless server) |
| CPU | Intel Core i7-11800H, 8C/16T, ~51 GB/s DDR4 |
| RAM | 16 GiB |
| dGPU | NVIDIA RTX 3050 Ti Laptop, 4 GiB GDDR6 |
| Backend | CUDA (`llama-cpp-cuda`) |

No swap is assumed usable for inference. With ~51 GB/s system RAM, anything
that spills out of the 4 GiB of VRAM is better sized to fit than to offload
aggressively.

## Why Qwen3-4B

The 4 GiB dGPU is the limiting factor, not the 16 GiB of RAM:

- `Qwen4-35B-A3B` (the fw13p pick, ~31 GiB at Q4_K_M) and `Qwen3-30B-A3B`
  do not fit, even quantized further.
- The 8B Q4_K_M (~5 GiB) fits in RAM and is the better-quality option, but
  only partially fits in VRAM and is noticeably slower in tool loops.
- **Qwen3-4B Q4_K_M (~2.5 GiB)** leaves enough room for a 16k context and
  still runs most layers on the dGPU. That makes tool-call round trips fast,
  which is the whole point of this host.

The model is the **Instruct-2507** release: non-thinking and tuned for
instruction following / tool use, which suits OpenCode's agent loop better
than the hybrid-thinking Qwen3 releases.

- Repo: `unsloth/Qwen3-4B-Instruct-2507-GGUF`
- File: `Qwen3-4B-Instruct-2507-Q4_K_M.gguf`

Qwen's own org does not publish this GGUF name — the API returns 401, which
llama.cpp surfaces as a model-load failure. Use Unsloth's conversion.

## Preset

```ini
[qwen3-4b]
c=16384
n-gpu-layers=36
flash-attn=true
cache-type-k=q8_0
cache-type-v=q8_0
load-mode=mmap
lazy-mode=on
sleep-idle-seconds=300
load-on-startup=false
```

### VRAM math

The model has 36 layers.

- Weights: ~2.5 GiB total.
- KV cache: ~76 KiB/token at q8; 16k context ≈ 1.2 GiB total.
- Compute buffers: ~0.1 GiB.

Full offload needs roughly `2.5 + 1.2 + 0.1 ≈ 3.8 GiB`, which fits in 4 GiB.
Measured on 2026-12-06 with `n-gpu-layers = 36`, 16k context and q8 KV:
**3772 / 4096 MiB VRAM**, ~47 tok/s generation and ~435 tok/s prompt
processing.

An earlier 30/36 split also fit (3234 MiB) but left layer 0 on the CPU, which
disabled the fused Flash Attention path and roughly halved generation speed
(~24 tok/s).

### Knobs

- If a future driver/desktop build eats more VRAM and the model OOMs, lower
  `n-gpu-layers` to `34` or `30`. The last layers then run on CPU; note that
  fused Flash Attention turns off once the model is split.
- Need more context than 16k? Reduce `n-gpu-layers`, or set
  `cache-type-v = "q4_0"` to halve the V cache.
- `flash-attn` is required because the KV cache is quantized.
- `sleep-idle-seconds = 300` releases the model after 5 minutes idle; the
  next request reloads it.
- `load-on-startup = false` keeps the service light until OpenCode asks for
  the model.

## Service

- Router mode: service starts immediately and loads weights on first request.
- `models-max = 1` and `models-memory-margin = 2048` keep only one model
  resident and reserve 2 GiB for the rest of the system.
- `OOMScoreAdjust = 500` makes llama.cpp the first thing the kernel kills if
  the desktop runs the machine out of memory. `Nice = 5` keeps it from
  competing with interactive work.
- Weights are downloaded on demand into `/var/cache/llama-cpp` via the
  service's `LLAMA_CACHE`. The CUDA JIT cache is pointed at
  `/var/cache/llama-cpp/cuda`.

## CUDA and unfree packages

`llama-cpp-cuda` pulls CUDA toolkit packages under the CUDA EULA. The repo
uses a per-system unfree allowlist, so this module adds a narrow
`allowUnfreePredicate` that only accepts packages licensed as `CUDA EULA`.
Unfree packages are not enabled globally.

The host currently boots an older NVIDIA generation than
`/run/current-system` ships. Reboot after switching generations before
expecting CUDA to initialise.

## OpenCode wiring

`xps15.nix` exposes this preset as `qwen3-4b` through
`home-manager.sharedModules`, alongside the llama.cpp provider:

- Base URL: `http://127.0.0.1:8080/v1`
- Context: 16384
- Max output: 4096
- Tools: enabled

To smoke-test after deploying:

```bash
curl -s http://127.0.0.1:8080/v1/models | jq
journalctl -u llama-cpp -f
```

The first request downloads the GGUF, so expect a delay before tokens start.
