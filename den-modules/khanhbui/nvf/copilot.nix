{
  nvf.modules.full =
    _nvfArgs@{ pkgs, ... }:
    {
      config.vim.assistant.copilot = {
        enable = true;
        cmp.enable = true;
        setupOpts = {
          filetypes = {
            markdown = true;
          };
          suggestion = {
            enabled = true;
            auto_trigger = true;
          };
          server = {
            custom_server_filepath = "${pkgs.copilot-language-server}/bin/copilot-language-server";
          };
        };
        mappings.suggestion = {
          accept = "<A-l>";
          acceptWord = "<A-w>";
        };
      };
    };
}
