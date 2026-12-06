# Tuning notes: modules/llama-cpp/xps15.md
{
  perSystem =
    { lib, ... }:
    {
      # llama-cpp-cuda needs CUDA toolkit packages under the CUDA EULA. Allow
      # only those, without opening up unfree globally.
      nixpkgs.config.allowUnfreePredicate =
        pkg:
        let
          licenses = lib.toList (pkg.meta.license or [ ]);
        in
        lib.any (license: (license.shortName or "") == "CUDA EULA") licenses;
    };

  nixos.configurations.xps15.module =
    { pkgs, ... }:
    let
      llama-cpp = pkgs.llama-cpp-cuda;

      qwen3-4b = {
        # Qwen's own org returns 401 for this GGUF name; Unsloth publishes it.
        hf-repo = "unsloth/Qwen3-4B-Instruct-2507-GGUF";
        hf-file = "Qwen3-4B-Instruct-2507-Q4_K_M.gguf";
        c = 16384;
        # Full offload fits at 16k with q8 KV (measured ~3.7/4 GiB, ~47 tok/s).
        # See the VRAM math in ./xps15.md.
        n-gpu-layers = 36;
        load-mode = "mmap";
        lazy-mode = "on";
        flash-attn = true;
        cache-type-k = "q8_0";
        cache-type-v = "q8_0";
        sleep-idle-seconds = 300;
        load-on-startup = false;
      };

      modelsPreset = (pkgs.formats.ini { }).generate "llama-cpp-models.ini" {
        "*" = {
          threads = 8;
          jinja = true;
          parallel = 1;
        };

        "qwen3-4b" = qwen3-4b;
      };

      opencodeModel = name: {
        inherit name;
        capabilities = {
          tools = true;
          input = [ "text" ];
          output = [ "text" ];
        };
        limit = {
          context = 16384;
          output = 4096;
        };
        compatibility.maxTokensField = "max_tokens";
      };
    in
    {
      environment.systemPackages = [ llama-cpp ];

      services.llama-cpp = {
        enable = true;
        package = llama-cpp;

        settings = {
          models-preset = modelsPreset;
          models-max = 1;
          models-memory-margin = 2048;
        };
      };

      systemd.services.llama-cpp = {
        environment = {
          XDG_CACHE_HOME = "/var/cache/llama-cpp";
          CUDA_CACHE_PATH = "/var/cache/llama-cpp/cuda";
        };

        serviceConfig = {
          OOMScoreAdjust = 500;
          Nice = 5;
        };
      };
      services.tailscale.serve = {
        enable = true;
        services = {
          llama-cpp-xps15 = {
            endpoints = {
              "tcp:8080" = "http://127.0.0.1:8080";
            };
          };
        };
      };

      home-manager.sharedModules = [
        {
          programs.opencode.settings = {
            providers.llamacpp = {
              name = "llama.cpp (local)";
              package = "@opencode/ai/providers/openai-compatible";
              settings.baseURL = "http://127.0.0.1:8080/v1";
              models = {
                qwen3-4b = opencodeModel "Qwen3 4B";
              };
            };
          };
        }
      ];

    };
}
