# Tuning notes: modules/llama-cpp/fw13p-tuning.md
{
  nixos.configurations.fw13p.module =
    { pkgs, ... }:
    let
      llama-cpp = pkgs.llama-cpp-vulkan;

      qwen4 = {
        hf-repo = "unsloth/Qwen4-35B-A3B-GGUF";
        hf-file = "UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf";
        mmproj-auto = false;
        c = 65536;
        batch-size = 4096;
        ubatch-size = 1024;
        n-gpu-layers = 99;
        n-cpu-moe = 0;
        override-tensor = "per_layer_token_embd=CPU";
        spec-type = "draft-mtp";
        spec-draft-hf = "ggml-org/Qwen4-35B-A3B-GGUF";
        spec-draft-model = "mtp-Qwen4-35B-A3B-Q4_0.gguf";
        spec-draft-n-max = 2;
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

        "qwen4-35b-a3b-fast" = qwen4 // {
          load-mode = "none";
          lazy-mode = "on";
        };
      };

      opencodeModel = name: {
        inherit name;
        capabilities = {
          tools = true;
          input = [ "text" ];
          output = [ "text" ];
        };
        limit = {
          context = 65536;
          output = 8192;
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
          MESA_SHADER_CACHE_DIR = "/var/cache/llama-cpp";
        };

        serviceConfig = {
          OOMScoreAdjust = 500;
          Nice = 5;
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
                qwen4-35b-a3b-fast = opencodeModel "Qwen4-35B-A3B";
              };
            };
          };
        }
      ];
    };
}
