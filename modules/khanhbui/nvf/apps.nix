{
  inputs,
  config,
  lib,
  ...
}:
{
  perSystem = { pkgs, ... }: {
    apps = {
      nvim =
        let
          nvf = inputs.nvf.lib.neovimConfiguration {
            inherit pkgs;
            modules = [
              config.nvf.modules.base
            ];
            extraSpecialArgs = {
              inherit inputs;
            };
          };
        in
        {
          type = "app";
          program = lib.getExe' nvf.neovim "nvim";
        };
    };
  };
}
