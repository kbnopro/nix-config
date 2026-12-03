{
  nvf.modules.full = {
    vim.languages.nix = {
      enable = true;
      format = {
        enable = true;
        type = [ "nixfmt" ];
      };
      lsp.enable = true;
      treesitter.enable = true;
    };
  };
}
