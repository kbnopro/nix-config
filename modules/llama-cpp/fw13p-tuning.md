# fw13p llama.cpp tuning notes

Keep in sync with `fw13p.nix`.

## Hardware / service

- Framework 13: Core Ultra X7 358H, Arc B390 (xe, Vulkan0), 32 GiB LPDDR5X UMA, 32 GiB swap.
- llama.cpp 1.1.1 (flake pin; nixpkgs 1.1.0 predates Qwen4), Mesa 26.3.1, kernel 7.3.7.
- Router mode: loads on first request, sleeps after 300 s idle.
- Cache: `/var/cache/llama-cpp` (root-owned, read-only to the service). Presets are INI built by `pkgs.formats.ini`; `hf-repo`/`hf-file` download on first use.

## Current config

- Model: `unsloth/Qwen4-35B-A3B-GGUF`, `UD-IQ4_XS` (2 shards, ≈32.0 GB), 64K ctx.
- MTP: `MTP/mtp-Qwen4-35B-A3B-Q4_K.gguf` (1.58 GB), `draft-mtp`, `spec-draft-n-max = 2`.
- Engram: bundled IQ4_NL table (11.5 GB), `override-tensor = per_layer_token_embd=CPU`.
- `load-mode = mmap`, `lazy-mode = on`, `flash-attn = true`, `cache-type-k/v = q8_0`.
- `n-gpu-layers 99`, `n-cpu-moe 0`, `threads 8`, `poll 50`, `parallel 1`.
- `batch-size 4096`, `ubatch-size 1024`, `ctx-size 65536`, `cache-ram 512`.
- `mmproj-auto false`; global preset `threads=8`, `jinja=true`, `parallel=1`.

### Decisions

- `UD-Q4_K_M` (≈35.2 GB) does not fit; `UD-IQ4_XS` is the largest that does.
- MTP Q8_0 head rejected: acceptance +1.2/+2.0 pts (essay/code), tg -4.5/-2.5 t/s.
- Q8_0 engram rejected: no quality gain; code acceptance 59.0 -> 40.1%, needs paging.
- `n-cpu-moe 0` is fastest and does not save RAM (UMA).
- `n-max 2` over 1/3/4; `ngram-mod` no gain.
- `load-mode none` rejected: pins 11.5 GB anon and OOMs on long prefill.

## Sweeps (2026-12-04/05)

Q4_K_M, ctx 32768, n-max 2, 3x `n_predict 320`, greedy.

`n-cpu-moe` (threads 8, poll 50):

| 0 | 2 | 4 | 6 | 8 | 10 | 12 | 16 |
|---|---|---|---|---|---|---|---|
| 31.0 | 26.8 | 26.1 | 27.4 | 23.9 | 25.5 | 24.6 | 25.5 |

`threads` (n-cpu-moe 0): 4 = 30.6, 6 = 31.4, 8 = 31.0, 10 = 31.1, 12 = 31.1.

`poll` (n-cpu-moe 0, threads 6): 0 = 31.0, 25 = 30.3, 50 = 31.4, 75 = 30.7, 100 = 28.8.

Batch sizes (llama-bench pp t/s; tg unchanged):

| batch/ubatch | 1k | 2k | 4k |
|---|---|---|---|
| 2048/512 | 572 | 591 | 545 |
| 2048/1024 | 646 | 613* | 542 |
| 2048/1536 | 622 | 603 | 565 |
| 4096/1024 | 695 | 648 | 609 |

\* one 235 outlier; others 618-641. End-to-end 1561-token prompt: 2048/512 = 550 pp, 4096/1024 = 604 pp; +0.4 GiB RAM.

## Benchmarks

Run-to-run drift is +/-10-20%; compare with interleaved (ABBA) runs.
pp on 37-43 token prompts is fixed-overhead dominated; see Speed.

### 2026-12-05

| run | pp | tg | acceptance | mean draft |
|---|---|---|---|---|
| preset, essay 37 | 105.5 | 27.30 | 53.1% | 2.06 |
| preset, code 43 | 115.8 | 33.31 | 75.4% | 2.50 |
| live (none), essay 2951 | 532-572 | 21.5-34.7 | 77-78% | 2.55 |
| live (none), nix 1876 | 556-584 | 30.1-30.5 | 54.7% | 1.86 |
| IQ4_XS, essay | 535-591 | 30.8-35.1 | 75.4% | 2.50 |
| IQ4_XS, code | 545-587 | 28.7-31.1 | 58.9% | 2.18 |

IQ4_XS vs ggml Q4_K_M: pp and tg same within drift.

### Engram Q8 vs IQ4_NL (rejected)

64K, medians, MTP draft acceptance:

| engram | load | essay pp | essay tg | essay acc | code pp | code tg | code acc | swap |
|---|---|---|---|---|---|---|---|---|
| IQ4_NL | none | 521 | 31.0 | 75.4% | 557 | 29.3 | 59.0% | 0.5 |
| IQ4_NL | mmap | 492 | 28.1 | 75.4% | 494 | 25.0 | 59.0% | 3.3 |
| Q8_0 | none | 459 | 28.8 | 79.6% | 500 | 21.0 | 40.1% | 1.2 |
| Q8_0 | mmap | 515 | 32.4 | 79.6% | 510 | 22.7 | 40.1% | 2.1 |

Q8_0: no quality gain, only acceptance moved. Delete:
`sudo rm /var/cache/llama-cpp/models--unsloth--Qwen4-35B-A3B-GGUF/engram-Q8_0.gguf_file`.

## Prompt cache and Vulkan heap (2026-12-09)

- `prompt_save` -> `llama_state_seq_get_data_ext` allocates one Vulkan `sync_staging` buffer equal to the slot state: ≈15 KB/token, 0.70-0.775 GiB at 49-52k tokens, ≈0.97 GiB at 64K.
- Uncaught `vkAllocateMemory` (`ErrorOutOfDeviceMemory`) -> worker `terminate`.
- Heap = 3/4 of RAM = 23.16 GiB (24,872,687,616 B), budget 20.85 GiB. This is a Mesa ANV policy (`anv_restrict_sys_heap_size`: 50% if <=4 GiB, else 75%); kernel `xe` reports 100%.
- `ANV_SYS_MEM_LIMIT=10..100` overrides it. Heap: 80% = 24.71 GiB, 90% = 27.80 GiB, 100% = 30.89 GiB. Budget rises 20.85 -> ≈22.2 GiB at 80%, then plateaus (available-RAM capped).
- `maxMemoryAllocationSize` = whole heap; the 256 MiB `resource2` BAR is unrelated.
- Fix: `cache-ram = 512` MiB. `server_prompt_cache::alloc()` skips states over the limit before allocating; covers ≈35k tokens.
- `load-mode none`: 11.05 GiB anon host table + 20.98 GiB Vulkan > 30.89 GiB RAM; 256 MiB prefill allocation fails at ≈4k tokens. Raising `ANV_SYS_MEM_LIMIT` removes the 142 MB heap shortfall but not the physical deficit.

## Speed (2026-12-09)

Context (greedy, 192 gen):

| ctx | pp | tg |
|---|---|---|
| 512 | 476 | 40.7 |
| 4096 | 563 | 37.1 |

Prompt length (n_predict 1):

| tokens | avg pp | ms/token |
|---|---|---|
| 8 | 35.6 | 28.1 |
| 32 | 123.0 | 8.1 |
| 64 | 195.5 | 5.1 |
| 128 | 306.5 | 3.3 |
| 521 | ≈490 | 2.0 |
| 1665 | 495 | 2.0 |
| 3329 | 478 | 2.1 |
| 4993 | 438 | 2.3 |

Fit: `t ≈ 0.21 s + 1.6 ms/token` at short context; per-token cost rises with context (attention O(n^2)).

Real tasks (300 gen):

| task | tg temp1 | tg greedy | acc temp1 | acc greedy |
|---|---|---|---|---|
| prose | 29.3-30.1 | 27.5-27.7 | 0.588 | 0.616 |
| code (LRU) | 35.7-36.5 | 31.3-31.8 | 0.795 | 0.815 |
| code review | 31.9-32.0 | 28.3-28.6 | 0.644 | 0.699 |

Filler, greedy, ≈100% acceptance: pp ≈480-520, tg ≈41.5.

Remaining levers:

- Fewer context tokens: `reasoning-preserve = false`, lower reasoning effort, shorter sessions.
- `cache-type-v = q4_0` (V before K): ≈0.2-0.3 GiB, a few % tg.
- `UD-Q3_K_XL` (≈30.9 GB): ≈+8-10% tg, ≈1 GiB, quality cost.
- `vm.swappiness = 10` (default 60; ≈4 GiB swapped).

Not tg levers: ubatch/batch (pp only), ctx-size alone, deeper MTP, CPU/GPU expert split, power/thermal (`performance`, no throttling).

## Backend

- Vulkan 624.5 pp / 32.75 tg vs SYCL 609.4 / 30.62. Vulkan stays.
- NPU (OpenVINO) whole-model only; not viable.
- Tested optimum: n-cpu-moe 0, n-max 2, poll 50, threads 8, cache-ram 512.

## OpenCode

- Provider `llama.cpp (local)`, `http://127.0.0.1:8080/v1`.
- `qwen4-35b-a3b`: tools + text, 65536 ctx, 8192 output.
- `compatibility.maxTokensField = "max_tokens"`.
