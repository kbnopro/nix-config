{
  users.khanhbui.home.base = {
    programs.opencode = {
      enable = true;
      cli = {
        theme = {
          name = "tokyonight";
          mode = "system";
        };
      };
      settings = {
        providers.llamacpp = {
          name = "llama.cpp (local)";
          package = "@opencode/ai/providers/openai-compatible";
          settings.baseURL = "http://127.0.0.1:8080/v1";
          models.qwen4-35b-a3b = {
            name = "Qwen4 35B A3B (local)";
            capabilities = {
              tools = true;
              input = [ "text" ];
              output = [ "text" ];
            };
            limit = {
              context = 32768;
              output = 8192;
            };
            # llama.cpp reads `max_tokens`, not `max_completion_tokens`.
            compatibility.maxTokensField = "max_tokens";
          };
          models.qwen3-8b = {
            name = "Qwen3 8B (local)";
            capabilities = {
              tools = true;
              input = [ "text" ];
              output = [ "text" ];
            };
            limit = {
              context = 32768;
              output = 8192;
            };
            # llama.cpp reads `max_tokens`, not `max_completion_tokens`.
            compatibility.maxTokensField = "max_tokens";
          };
        };
      };
    };
  };
}
