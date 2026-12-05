{
  # fw13p-specific values: 32 GiB shared LPDDR5X, no discrete VRAM.
  #
  # Runs in router mode: the service starts immediately, lists the models, and
  # loads weights on the first request. After 5 minutes without requests the
  # model sleeps and its RAM is released; the next request reloads it.
  #
  # Models are downloaded on demand into /var/cache/llama-cpp (set via the
  # module's LLAMA_CACHE environment). Qwen4 is published as split GGUFs, so
  # the preset points at the first shard and the rest are fetched with it.
  #
  # The service only reads the GGUF, so root ownership is fine.
  nixos.configurations.fw13p.module =
    { pkgs, ... }:
    let
      # llama.cpp 1.1.1 with Vulkan: nixpkgs ships 1.1.0, which predates
      # Qwen4. See the override file for details.
      llama-cpp = pkgs.llama-cpp-vulkan;

      # The router reads its model presets from an INI file. Build that file
      # from Nix values instead of a raw string; `pkgs.formats.ini` renders
      # each attribute to `key=value`, which llama.cpp's parser accepts.
      # Presets with `hf-repo`/`hf-file` are downloaded automatically on
      # first use.
      modelsPreset = (pkgs.formats.ini { }).generate "llama-cpp-models.ini" {
        # Applies to every model in the router.
        "*" = {
          threads = 8;
          jinja = true;
          # One slot: OpenCode sends a main request and a title/summary request
          # together. With one slot they run back-to-back at full speed
          # (~20 tok/s) instead of sharing the iGPU at ~10 tok/s each.
          parallel = 1;
        };

        # ------------------------------------------------------------------
        # Tuning results for qwen4 (standalone llama-server, Q4_K_M, ctx
        # 32768, spec n-max 2, 3x n_predict=320 greedy). Baseline was
        # ~24 tok/s generation.
        #
        # n-cpu-moe sweep (threads 8, poll 50) — lower is better:
        #   0 -> 31.0 tok/s   2 -> 26.8   4 -> 26.1   6 -> 27.4
        #   8 -> 23.9        10 -> 25.5   12 -> 24.6  16 -> 25.5
        # So all experts on the iGPU is the clear winner (+~30% gen,
        # +~80% prompt processing: 116 vs 65 tok/s). Generation was
        # CPU-bound, not memory-bandwidth-bound. Costs ~1 GiB extra RAM
        # (24.1 vs 23.0 GiB used, 7.5 GiB still available). Draft
        # acceptance also improves: 0.55 vs 0.44.
        # Fallback if memory pressure bites: n-cpu-moe = 2 (~27 tok/s).
        #
        # threads sweep at n-cpu-moe 0: 4 -> 30.6, 6 -> 31.4, 8 -> 31.0,
        # 10 -> 31.1, 12 -> 31.1. Flat within noise, so the global 8 stays.
        #
        # poll sweep at n-cpu-moe 0 / threads 6: 0 -> 31.0, 25 -> 30.3,
        # 50 -> 31.4 (default, best), 75 -> 30.7, 100 -> 28.8. Keep 50.
        #
        # Q2_K skipped: the real HF files are ~26 GB vs ~31 GB for Q4_K_M
        # (only ~5 GB smaller, not the ~8 GiB previously assumed), which is
        # not worth the quality loss.
        #
        # Ruled out: smaller-quant draft (MTP draft is already Q4_0);
        # CPU governor/EPP (boosts to 4.4 GHz under load); Q8_0 main model
        # (won't fit); batch/ubatch size (prompt processing only).
        # ------------------------------------------------------------------

        # Section name is the model id exposed by the OpenAI-compatible API.
        "qwen4-35b-a3b" = {
          # Qwen's own HF org does not publish a GGUF repo (the name returns
          # 401), so use the official ggml-org conversion. Point hf-file at
          # the *first shard*: the loader discovers and downloads the rest.
          hf-repo = "ggml-org/Qwen4-35B-A3B-GGUF";
          hf-file = "Qwen4-35B-A3B-Q4_K_M-00001-of-00003.gguf";
          c = 32768;
          n-gpu-layers = 99;
          # MoE-specific: all experts on the iGPU beat any CPU split in the
          # benchmark above (31 vs 24 tok/s at 8). Costs ~1 GiB more RAM.
          n-cpu-moe = 0;
          load-mode = "mmap";
          lazy-mode = "on";
          override-tensor = "per_layer_token_embd=CPU";
          spec-type = "draft-mtp";
          # Benchmarked 3x (n_predict 384, cache_prompt false): n-max 2 ->
          # ~25.9 tok/s, 3 (default) -> ~23.5, 4 -> ~20.1. The MTP head is
          # only reliable ~2 tokens ahead, so longer drafts waste
          # verification time. With n-cpu-moe 0 the acceptance is ~0.55
          # (mean draft len ~2.0).
          spec-draft-n-max = 2;
          # Same RAM/bandwidth rationale as qwen3-8b below: q8 KV cache
          # halves the cache bytes, which relieves pressure on 32 GiB of
          # shared LPDDR5X. Quantized V requires FA, so pin it on.
          flash-attn = true;
          cache-type-k = "q8_0";
          cache-type-v = "q8_0";
          sleep-idle-seconds = 300;
          load-on-startup = false;
        };

        # Dense 8B fallback: fits comfortably in the shared iGPU memory, so
        # no MoE/offload tuning needed.
        "qwen3-8b" = {
          hf-repo = "Qwen/Qwen3-8B-GGUF";
          hf-file = "Qwen3-8B-Q4_K_M.gguf";
          c = 32768;
          n-gpu-layers = 99;
          load-mode = "mmap";
          lazy-mode = "on";
          # Generation is memory-bandwidth bound: every token re-reads the
          # 5 GB of weights plus the KV cache. q8 KV halves the cache bytes
          # (144 KiB/token -> 72 KiB/token), which matters a lot at the long
          # contexts OpenCode builds up. Quantized V requires FA, so pin it on.
          flash-attn = true;
          cache-type-k = "q8_0";
          cache-type-v = "q8_0";
          sleep-idle-seconds = 300;
          load-on-startup = false;
        };
      };
    in
    {
      # Keep `llama-cli`, `llama-server`, etc. on PATH for manual use.
      environment.systemPackages = [ llama-cpp ];

      services.llama-cpp = {
        enable = true;
        package = llama-cpp;

        # Flags for the router process itself; host/port default to
        # 127.0.0.1:8080. Model-specific flags live in the preset above.
        settings = {
          models-preset = modelsPreset;
          models-max = 1;
          models-memory-margin = 2048;
        };
      };

      systemd.services.llama-cpp = {
        # Keep the Vulkan shader cache writable (see the llama-cpp wiki).
        environment = {
          XDG_CACHE_HOME = "/var/cache/llama-cpp";
          MESA_SHADER_CACHE_DIR = "/var/cache/llama-cpp";
        };

        serviceConfig = {
          # Protect the desktop: if RAM runs out, kill llama.cpp first.
          OOMScoreAdjust = 500;
          Nice = 5;
        };
      };
    };
}
