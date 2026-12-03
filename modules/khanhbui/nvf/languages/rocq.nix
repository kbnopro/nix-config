{
  nvf.modules.full =
    nvfArgs@{ pkgs, ... }:
    {
      vim.lazy.plugins."coq-lsp.nvim" = {
        enabled = true;
        setupModule = "coq-lsp";
        package = pkgs.vimPlugins.coq-lsp-nvim;
        ft = [ "coq" ];
      };

      vim.lazy.plugins."Coqtail" = {
        enabled = true;
        package = pkgs.vimPlugins.Coqtail;
        ft = [ "coq" ];
        before = ''
          vim.g.loaded_coqtail = 1
          vim.g.coqtail_supported = 0
        '';
      };
    };
}
