{
  lib,
  inputs,
  config,
  ...
}:
{
  options = {
    nvf.modules = {
      minimal = lib.mkOption {
        type = lib.types.deferredModule;
        apply = module: {
          key = "minimal";
          imports = [ module ];
        };
        default = { };
      };

      full = lib.mkOption {
        type = lib.types.deferredModuleWith {
          staticModules = [ config.nvf.modules.minimal ];
        };
        apply = module: {
          key = "full";
          imports = [ module ];
        };
        default = { };
      };
    };
  };

  config = {
    homeManager.modules.base =
      homeArgs@{ pkgs, ... }:
      {
        options.nvf = lib.mkOption {
          type = lib.types.deferredModule;
          apply = module: {
            key = "nvf";
            imports = [ module ];
          };
          default = { };
        };

        config =
          let
            colors = homeArgs.config.colors;

            nvf = inputs.nvf.lib.neovimConfiguration {
              inherit pkgs;
              modules = [
                homeArgs.config.nvf
              ];
              extraSpecialArgs = {
                inherit colors inputs;
              };
            };

            nvimWrapper = pkgs.writeShellScriptBin "nvim-new" ''
              exec ${lib.getExe' nvf.neovim "nvim"} "$@"
            '';
          in
          {
            home.packages = [
              nvimWrapper
            ];
          };
      };

    users.khanhbui = {
      home.base.nvf.imports = [ config.nvf.modules.minimal ];
      home.gui.nvf.imports = [ config.nvf.modules.full ];
    };
  };
}
