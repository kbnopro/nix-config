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
        cache-ram = 512;
        override-tensor = "per_layer_token_embd=CPU";
        spec-type = "draft-mtp";
        spec-draft-hf = "unsloth/Qwen4-35B-A3B-GGUF";
        spec-draft-model = "MTP/mtp-Qwen4-35B-A3B-Q4_K.gguf";
        spec-draft-n-max = 2;
        flash-attn = true;
        cache-type-k = "q8_0";
        cache-type-v = "q8_0";
        sleep-idle-seconds = 300;
        load-on-startup = false;
        load-mode = "mmap";
        lazy-mode = "on";

        reasoning = "on";
        temperature = 1.0;
        top-p = 0.95;
        top-k = 20;
        min-p = 0.0;
        presence-penalty = 0.0;
        repeat-penalty = 1.0;
      };

      modelsPreset = (pkgs.formats.ini { }).generate "llama-cpp-models.ini" {
        "*" = {
          threads = 8;
          jinja = true;
          parallel = 1;
        };

        "qwen4-35b-a3b" = qwen4;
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
                qwen4-35b-a3b = {
                  name = "Qwen4-35B-A3B";
                  capabilities = {
                    tools = true;
                    input = [ "text" ];
                    output = [ "text" ];
                    reasoning = {
                      supported = true;
                    };
                  };
                  limit = {
                    context = 65536;
                    output = 8192;
                  };
                  compatibility.maxTokensField = "max_tokens";
                  settings.reasoningEffort = "high";
                  body.chat_template_kwargs.enable_thinking = true;
                  variants = [
                    {
                      id = "off";
                      settings.reasoningEffort = "none";
                      body.chat_template_kwargs = {
                        reasoning_effort = "off";
                        enable_thinking = false;
                      };
                    }
                    {
                      id = "low";
                      settings.reasoningEffort = "low";
                      body.chat_template_kwargs = {
                        reasoning_effort = "low";
                        enable_thinking = true;
                      };
                    }
                    {
                      id = "high";
                      settings.reasoningEffort = "high";
                      body.chat_template_kwargs = {
                        reasoning_effort = "high";
                        enable_thinking = true;
                      };
                    }
                    {
                      id = "xhigh";
                      settings.reasoningEffort = "xhigh";
                      body.chat_template_kwargs = {
                        reasoning_effort = "xhigh";
                        enable_thinking = true;
                      };
                    }
                  ];
                };
              };
            };
          };
        }
      ];
    };
}
