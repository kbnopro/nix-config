# fw13p llama.cpp tuning notes

Extracted from `fw13p.nix` on 2026-12-05 so the Nix file stays configuration-only.
Keep this file in sync when changing presets.

## Hardware and service shape

- Framework 13: 32 GiB shared LPDDR5X, no discrete VRAM.
- Backend: `pkgs.llama-cpp-vulkan` (llama.cpp 1.1.1). nixpkgs ships 1.1.0,
  which predates Qwen4; the flake pins the first master commit shipping 1.1.1
  (see `flake.nix`).
- Router mode: the service starts immediately, lists the models, and loads
  weights on the first request. After 5 minutes idle the model sleeps and its
  RAM is released; the next request reloads it.
- Models are downloaded on demand into `/var/cache/llama-cpp` (the module sets
  `LLAMA_CACHE`). Qwen4 is published as split GGUFs, so the preset points at
  the first shard and the loader fetches the rest.
- The service only reads the GGUF, so root ownership of the cache is fine.

## Preset plumbing

- The router reads its model presets from an INI file. `pkgs.formats.ini`
  builds that file from Nix values; each attribute becomes `key=value`, which
  llama.cpp's parser accepts.
- Presets with `hf-repo`/`hf-file` are downloaded automatically on first use.

## Global preset (`*`)

- `threads = 8`, `jinja = true`.
- `parallel = 1`: OpenCode sends a main request and a title/summary request
  together. With one slot they run back-to-back at full speed (~20 tok/s)
  instead of sharing the iGPU at ~10 tok/s each.

## Qwen4-35B-A3B preset

Model: `unsloth/Qwen4-35B-A3B-GGUF`, dynamic `UD-IQ4_XS` (2 shards), 64K
context. Previously `ggml-org/Qwen4-35B-A3B-GGUF` Q4_K_M. The module ships a
single preset, `qwen4-35b-a3b-fast` (see the engram bullet below).

- Qwen's own HF org does not publish a GGUF repo (the name returns 401).
- Quant choice: Unsloth's `UD-Q4_K_M` is ~35.2 GB (~5.0 bpw), which does not
  fit: with the previous Q4_K_M the machine already had only ~3.9 GiB
  available after load and ~4 GiB of swap in use. `UD-IQ4_XS` is ~32.0 GB
  (+1.4 GB vs ggml Q4_K_M), the closest Unsloth quant that still fits.
  `UD-Q3_K_XL` (~30.9 GB) was the other option.
- Sidecars: Unsloth puts the GGUFs in per-quant subdirectories, so llama.cpp's
  sibling discovery does not find the root-level `MTP/` or `mmproj` files.
  The preset therefore pins the MTP head explicitly with
  `spec-draft-hf` + `spec-draft-model`.
- MTP head: back to ggml-org's `mtp-Qwen4-35B-A3B-Q4_0.gguf` (1.09 GB) with the
  Unsloth UD-IQ4_XS weights. Unsloth only publishes a Q8_0 head (2.01 GB);
  it was benchmarked and rejected: acceptance rose slightly (essay 76.6% vs
  75.4%, code 60.9% vs 58.9%) but generation dropped (essay ~27.9 vs ~32.4
  tok/s, code ~26.5 vs ~29.0) and free RAM fell to ~2.6-2.8 GiB vs ~4.3-4.6.
  The bigger draft head costs more per speculative step than the extra
  accepted tokens repay.
- Engram (per-layer n-gram table): UD-IQ4_XS bundles an IQ4_NL table in shard 2
  (11.52 GB). Unsloth also publishes BF16 (40.96 GB), Q8_0 (21.76 GB) and Q5_1
  (15.36 GB) tables. The Q8_0 table was benchmarked via `ple = <path>` (which
  makes llama.cpp skip the bundled IQ4_NL shard 2) and then **rejected**: at
  +10.24 GB it cannot fit in RAM, so it must stay file-backed and be paged
  from the SSD; that paging cost throughput, and no quality gain was measured
  (only MTP acceptance moved, which is a speed metric). The preset now uses
  only the bundled IQ4_NL table.
- `qwen4-35b-a3b-fast` — bundled IQ4_NL table, `load-mode = "none"`: the table
  is read eagerly into RAM (11.5 GB). Best throughput and best MTP acceptance
  on code. `lazy-mode = "on"` and `override-tensor = "per_layer_token_embd=CPU"`
  are kept for parity with the mmap experiments.
- `mmproj-auto = false`: vision is intentionally disabled here and handled by
  another model. The OpenCode provider advertises text input only.
- MoE: all experts on the iGPU (`n-cpu-moe = 0`) beat any CPU split in the
  benchmark below (31 vs 24 tok/s at 8). `n-cpu-moe` is a speed knob only, not
  a RAM knob: on UMA the experts occupy the same physical RAM whether computed
  on the iGPU or the CPU (see "n-cpu-moe does not save RAM" below).
- KV cache is q8_0: it halves the cache bytes and relieves pressure on the
  32 GiB of shared LPDDR5X. Quantized V requires flash attention, so pin
  `flash-attn = true`.

### Speculative decoding

Baseline was ~24 tok/s generation.

- MTP sweep (3x, `n_predict 384`, `cache_prompt false`): n-max 2 -> ~25.9,
  3 -> ~23.5, 4 -> ~20.1. The MTP head is only reliable ~2 tokens ahead, so
  longer drafts waste verification time. With `n-cpu-moe 0` acceptance is
  ~0.55 (mean draft len ~2.0).
- n-max 1 was retested later with an ABBA/interleaved run to cancel
  memory/thermal drift: it ties on prose (~27.4 vs ~27.3 tok/s) and is clearly
  slower on predictable code (30.5 vs 33.4), so n-max 2 stays.
- ngram-mod was also tried standalone: no gain over no speculative decoding
  (~21 vs ~20 tok/s), and well below MTP. MTP stays.
- The MTP draft file is already Q4_0; a smaller draft quant is not available.

## Tuning sweeps (2026-12-04/05)

Setup: standalone llama-server, Q4_K_M, ctx 32768, spec n-max 2,
3x `n_predict=320`, greedy.

n-cpu-moe sweep (threads 8, poll 50) — lower is better:

| n-cpu-moe | tok/s |
|---|---|
| 0 | 31.0 |
| 2 | 26.8 |
| 4 | 26.1 |
| 6 | 27.4 |
| 8 | 23.9 |
| 10 | 25.5 |
| 12 | 24.6 |
| 16 | 25.5 |

All experts on the iGPU is the clear winner (+~30% gen, +~80% prompt
processing: 116 vs 65 tok/s). Generation was CPU-bound, not
memory-bandwidth-bound. The ~1 GiB delta measured here (24.1 vs 23.0 GiB
used, 7.5 GiB still available) is GPU-side buffer/alignment overhead, not
expert storage, and sits inside the ±10–20% run-to-run drift; it is not RAM
that CPU offload can reclaim (see "n-cpu-moe does not save RAM" below).
Draft acceptance also improves: 0.55 vs 0.44.

threads sweep at n-cpu-moe 0: 4 -> 30.6, 6 -> 31.4, 8 -> 31.0, 10 -> 31.1,
12 -> 31.1. Flat within noise, so the global 8 stays.

poll sweep at n-cpu-moe 0 / threads 6: 0 -> 31.0, 25 -> 30.3, 50 -> 31.4
(default, best), 75 -> 30.7, 100 -> 28.8. Keep 50.

### Prompt-processing batch sizes (2026-12-05)

Prompt processing is the only thing these knobs affect; token generation is
unchanged. `llama-bench`, interleaved parameter lists to cancel load drift,
`-p 1024,2048,4096`, `-r 3`, no generation:

| n_batch / n_ubatch | 1k tok | 2k tok | 4k tok |
|---|---|---|---|
| 2048 / 512 (default) | 572 | 591 | 545 |
| 2048 / 1024 | 646 | 613* | 542 |
| 2048 / 1536 | 622 | 603 | 565 |
| 4096 / 1024 | 695 | 648 | 609 |

\* one 235 t/s outlier in that cell; the other runs were 618-641.

End-to-end check on the real server config (same flags as the preset, with
MTP, `-c 32768`, 1561-token prompt, `cache_prompt false`, 3 reps per load,
ABBA):

| config | warm pp (tok/s) | median |
|---|---|---|
| 2048 / 512 | 561, 574, 550, 533 | 550 |
| 4096 / 1024 | 584, 608, 625, 623 | 604 |

So ~+10% prompt processing, ~+20% on 1k-token prompts, no tg change.

Cost measured from the load logs: the main compute buffer grows 148 -> 294 MiB
(+28 MiB host), the draft context 109 -> 217 MiB (+28 MiB host), and the MTP
`h_nextn` buffer 64 -> 128 MiB: roughly **+0.4 GiB RAM**. On this box that is
acceptable (the model loads with ~6.4 GiB still available and the router keeps
a 2048 MiB margin), but it is the reason not to go to `n_batch 8192` /
`n_ubatch 2048` (ubatch 2048 previously collapsed pp to ~310 t/s).

Preset keys are `batch-size` and `ubatch-size` (verified: the router logged
`n_batch = 4096`, `n_ubatch = 1024`). The benefit only applies to cache-miss
prefill; with llama.cpp prompt caching, most turns process only the new
tokens. It is a small latency win, not a throughput change.

Ruled out:

- Q2_K: the real HF files are ~26 GB vs ~31 GB for Q4_K_M (only ~5 GB
  smaller), which is not worth the quality loss.
- smaller-quant draft (MTP draft is already Q4_0).
- CPU governor/EPP (boosts to 4.4 GHz under load).
- Q8_0 main model (won't fit).

## Current config benchmark (2026-12-05)

Current preset, standalone server with identical flags; 3 reps,
`n_predict 384`, greedy, `cache_prompt false`:

| prompt (tokens) | gen tok/s | pp tok/s | acceptance | mean draft len |
|---|---|---|---|---|
| essay (37) | 27.30 | 105.5 | 53.1% (197/371) | 2.06 |
| code (43) | 33.31 | 115.8 | 75.4% (230/305) | 2.50 |

- pp at 37-43 tokens is dominated by per-request overhead; real 800-2800
  token prompts in the journal run ~200-450 tok/s.
- Code generation is ~22% faster than prose because draft acceptance is much
  higher, which is why n-max 2 pays off there.
- Load-to-load variance on this box is about +-10-20%, so config comparisons
  need interleaved (ABBA) runs; single runs mislead.
- Mesa 26.3.1 / kernel 7.3.7 at the time of testing.

### Live router after rebuild (2026-12-05)

Measured against `llama-cpp.service` on :8080 (router, `batch-size 4096`,
`ubatch-size 1024`, `load-mode none`), long prompts, 256 generated tokens,
greedy, `cache_prompt false`:

| prompt | pp tokens | pp tok/s | tg tok/s | acceptance | mean draft len |
|---|---|---|---|---|---|
| notes/essay | 2951 | 532.5 / 564.6 / 572.1 | 21.46 / 34.73 / 30.09 | 78.3 / 77.0 / 77.0% | 2.57 / 2.54 / 2.54 |
| nix/code | 1876 | 563.5 / 555.6 / 584.1 | 30.05 / 30.21 / 30.52 | 54.7% (133/243) | 1.86 |

- pp is stable (~556-568 tok/s); tg median 30.1 tok/s on both prompts, but
  the essay runs swung 21-35 tok/s, so single-run tg numbers are unreliable.
- RAM after load: 26-27 GiB used, ~3.9-4.8 GiB available, ~4.6 GiB swap.
  Unloaded baseline was 8.8 GiB used / 22 GiB available, i.e. the model costs
  ~18 GiB of non-reclaimable memory on this UMA box.
- The old `bench-spec.sh` was removed with `scripts/`, so the earlier 37/43
  token prompt numbers above are not directly comparable to these.

### Unsloth UD-IQ4_XS + no mmproj (2026-12-05)

Same live-router setup and prompts, after switching the model. First request
downloaded ~33 GB in 24 min; the actual load then took ~11 s (page cache was
warm). A later reload from `sleeping` took 21 s.

| prompt | pp tok/s | tg tok/s | acceptance | mean draft |
|---|---|---|---|---|
| notes/essay | 591.1 / 543.2 / 581.5 / 555.1 / 534.7 | 35.06 / 30.77 / 31.02 / 32.32 / 32.76 | 75.4% (153/203) | 2.50 |
| nix/code | 586.6 / 573.9 / 565.7 / 544.7 / 556.3 | 30.99 / 28.67 / 31.09 / 29.38 / 29.28 | 58.9% (138/234) | 2.18 |

Comparison with the previous ggml Q4_K_M set (same prompts):

| metric | ggml Q4_K_M | Unsloth UD-IQ4_XS |
|---|---|---|
| pp (essay / code) | ~556 / ~568 | ~555 / ~566 |
| tg (essay / code) | 30.1 / 30.2 | 32.3 / 29.4 |
| acceptance (essay / code) | 77-78% / 54.7% | 75.4% / 58.9% |
| model + sidecars | 30.6 + 1.0 + 0.57 GB | 32.0 + 1.0 GB |

Performance is the same within this box's drift; the essay tg gain and code
tg loss are both inside the +/-10-20% run-to-run spread seen earlier. The
essay acceptance is slightly lower (Q4_0 MTP head reused across vendors),
code slightly higher.

RAM after load: 26 GiB used, 4.3-4.5 GiB available, ~4.2 GiB swap in use;
service `MemoryPeak` 24.6 GB, `MemorySwapPeak` 98 MB. This is the same or
slightly better than the Q4_K_M setup even with the bigger quant, because the
0.57 GB mmproj is no longer loaded. Download-phase RAM stayed at ~25 GiB
available with zero pressure stalls.

### Engram Q8 vs IQ4_NL — rejected (2026-12-05)

64K context, ggml Q4_0 MTP head, live router, 3 interleaved reps each, medians.
The `acc` columns are MTP **draft acceptance** (a speed/agreement metric), not
answer quality:

| engram | load-mode | essay pp | essay tg | essay acc | code pp | code tg | code acc | swap |
|---|---|---|---|---|---|---|---|---|
| IQ4_NL (bundled) | none | 521 | 31.0 | 75.4% | 557 | 29.3 | 59.0% | 0.5 GB |
| IQ4_NL (bundled) | mmap | 492 | 28.1 | 75.4% | 494 | 25.0 | 59.0% | 3.3 GB |
| Q8_0 (`--ple`) | none | 459 | 28.8 | 79.6% | 500 | 21.0 | 40.1% | 1.2 GB |
| Q8_0 (`--ple`) | mmap | 515 | 32.4 | 79.6% | 510 | 22.7 | 40.1% | 2.1 GB |

- The Q8 table is genuinely SSD-backed: despite +10.24 GB of file it kept
  `MemAvailable` at 3.5-4.8 GiB, and per-run NVMe reads (21-326 MB) fell as
  touched rows entered page cache.
- `mmap` only helps when the table cannot be resident. It recovers Q8 essay to
  ~32.4 tok/s, but for the resident IQ4_NL table it triggers whole-file
  prefetch (~41 GB read on load, 83 s) and makes throughput and swap worse.
- The Q8 code acceptance drop (59.0% -> 40.1%) is a property of the table, not
  the load mode; it reproduced under both `none` and `mmap`.
- **Verdict: rejected.** Q8 was never shown to improve answer quality; its only
  measured effect was moving draft acceptance, and it cost speed and disk. The
  preset keeps IQ4_NL + `none`. The 21.76 GB download can be deleted:
  `sudo rm /var/cache/llama-cpp/models--unsloth--Qwen4-35B-A3B-GGUF/engram-Q8_0.gguf_file`.

### n-cpu-moe does not save RAM — corrected (2026-12-06)

Earlier notes claimed `n-cpu-moe = 0` costs ~1 GiB extra RAM and offered
`n-cpu-moe = 2` as a fallback when memory pressure bites. That is wrong.

Live checks, 2026-12-06: with `--n-cpu-moe 2` on the running worker the
footprint did not drop — ~27 GiB used, ~3 GiB available, ~2 GiB swap in use.
After restarting the service on `--n-cpu-moe 0` (the source config) the state
is the same or worse: ~28 GiB used, ~2.7 GiB available, ~3.1 GiB swap in use,
with a 30K-token context resident and generation running (~23 tok/s, draft
acceptance 0.65).

Reason: this box is UMA — CPU and iGPU draw from the same 32 GiB LPDDR5X
pool, there is no discrete VRAM. Expert weights are resident in RAM whether
computed by the iGPU or the CPU; placement changes where they are computed,
not how much they occupy. The ~1 GiB seen in the 2026-12-04/05 sweep is
GPU-side buffer/alignment overhead at `n-cpu-moe 0`, not expert storage, and
is inside the ±10–20% run-to-run drift.

So `n-cpu-moe` trades speed only (0 fastest at ~31 tok/s, 2 at ~27); raising
it does not relieve memory pressure.

## Backend and offload conclusions

- SYCL would not improve CPU offload: offloaded tensors are computed by
  `ggml-cpu` regardless of the GPU backend, and UMA means there is no VRAM
  copy to eliminate. On the same hardware (Core Ultra X7 358H, Arc B390,
  32 GiB LPDDR5), Vulkan measured 624.5 pp / 32.75 tg vs SYCL 609.4 pp /
  30.62 tg (30.90 with Level Zero). Vulkan stays.
- NPU offload is whole-model-only via the OpenVINO backend, which is not
  viable for this model.
- The current config is at the tested optimum (n-cpu-moe 0, MTP n-max 2,
  poll 50, threads 8). Remaining levers are quality tradeoffs (e.g. q4 KV) or
  workload changes, not free speed.

## OpenCode provider notes

- Provider: `llama.cpp (local)`, OpenAI-compatible at
  `http://127.0.0.1:8080/v1`.
- `qwen4-35b-a3b-fast`: tools + text input, 65536 context, 8192 output. This is
  the only exposed model; the Q8-engram variant was removed (see above).
- llama.cpp reads `max_tokens`, not `max_completion_tokens`, hence
  `compatibility.maxTokensField = "max_tokens"`.

## Removed

- The `qwen3-8b` dense fallback preset and its OpenCode provider entry were
  removed on 2026-12-05 (not used). Historical notes: it fit comfortably in
  the shared iGPU and needed no MoE/offload tuning; generation was
  memory-bandwidth bound, so it used q8_0 KV (144 KiB/token -> 72 KiB/token)
  like the Qwen4 preset.
